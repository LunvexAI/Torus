import Foundation
import XCTest
import TorusPowerHelperProtocol
@testable import TorusCore

final class VitalsAndPolishTests: XCTestCase {
    func testDemandCoordinatorZeroPollingDuringSleepAndRecovery() async {
        let coordinator = OmniDemandCoordinator()
        let actorRecorder = DemandLevelRecorder()
        await coordinator.onDemandChanged { level in
            await actorRecorder.record(level)
        }

        let token = await coordinator.acquire(source: "TestPanel", level: .panelActive)
        let activeLevel = await coordinator.effectiveLevel
        XCTAssertEqual(activeLevel, .panelActive)

        await coordinator.setDisplayAsleep(true)
        let asleepLevel = await coordinator.effectiveLevel
        XCTAssertEqual(asleepLevel, .idle)

        await coordinator.setDisplayAsleep(false)
        let restoredLevel = await coordinator.effectiveLevel
        XCTAssertEqual(restoredLevel, .panelActive)

        await coordinator.release(token)
        let releasedLevel = await coordinator.effectiveLevel
        XCTAssertEqual(releasedLevel, .idle)

        let history = await actorRecorder.levels
        XCTAssertEqual(history, [.panelActive, .idle, .panelActive, .idle])
    }

    func testSystemVitalsProviderSleepGatingAndFiveMinuteCache() async {
        let provider = OmniSystemVitalsProvider()
        await provider.setRefreshSchedule(OmniHardwareRefreshSchedule(fastMetricsIntervalSeconds: 2, slowMetricsIntervalSeconds: 6))

        let emptyCache = await provider.cachedRecentSnapshot(maxAge: 300.0)
        XCTAssertNil(emptyCache)

        let snap = await provider.sampleOnce(force: true, forceProcesses: false)
        XCTAssertTrue(snap.isSupported)
        let sampledAt = snap.lastSampledAt ?? Date()

        let freshCache = await provider.cachedRecentSnapshot(maxAge: 300.0, now: sampledAt.addingTimeInterval(120.0))
        XCTAssertNotNil(freshCache)
        XCTAssertEqual(freshCache?.cpuCoreCount, snap.cpuCoreCount)

        let expiredCache = await provider.cachedRecentSnapshot(maxAge: 300.0, now: sampledAt.addingTimeInterval(360.0))
        XCTAssertNil(expiredCache)

        await provider.setContinuousSamplingRequired(true)
        await provider.setDisplayAsleep(true)
        await provider.setDisplayAsleep(false)
        await provider.deactivate()
    }

    func testApplicationEnergyWindowRollingAggregationAndTop10Limit() {
        var window = OmniApplicationEnergyWindow(windowSeconds: 60.0)
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)

        // 过期样本（早于 60s 窗口）不应干扰最近 1 分钟结果
        window.record(
            cpuProcesses: [
                OmniTopProcessItem(id: "old", name: "OldHeavyApp", cpuPercent: 99.0, memoryBytes: 1024, pids: [10])
            ],
            gpuProcesses: [],
            at: t0.addingTimeInterval(-90)
        )

        var cpuProcs: [OmniTopProcessItem] = []
        var gpuProcs: [OmniTopProcessItem] = []
        for idx in 1...12 {
            cpuProcs.append(
                OmniTopProcessItem(
                    id: "app-\(idx)",
                    name: "App\(idx)",
                    cpuPercent: Double(idx * 2),
                    memoryBytes: 1_000_000,
                    pids: [Int32(100 + idx)]
                )
            )
            if idx == 5 {
                gpuProcs.append(
                    OmniTopProcessItem(
                        id: "app-5-gpu",
                        name: "App5",
                        cpuPercent: 0,
                        memoryBytes: 0,
                        pids: [105],
                        gpuScore: 80.0 // combined = 10 + 0.6 * 80 = 58 -> 超越 App12(24)
                    )
                )
            }
        }
        window.record(cpuProcesses: cpuProcs, gpuProcesses: gpuProcs, at: t0)

        let ranked = window.rankedTopApps(limit: 10, relativeTo: t0)
        XCTAssertEqual(ranked.count, 10)
        XCTAssertFalse(ranked.contains(where: { $0.name == "OldHeavyApp" }))
        XCTAssertEqual(ranked.first?.name, "App5")
        XCTAssertEqual(ranked.first?.pid, 105)
        XCTAssertEqual(ranked.first?.combinedScore ?? 0, 58.0, accuracy: 0.01)
    }

    func testHardwareRefreshScheduleClampAndLegacyPreferencesCompatibility() throws {
        let clampedLow = OmniHardwareRefreshSchedule(fastMetricsIntervalSeconds: 0, slowMetricsIntervalSeconds: 1)
        XCTAssertEqual(clampedLow.fastMetricsIntervalSeconds, 1)
        XCTAssertEqual(clampedLow.slowMetricsIntervalSeconds, 2)

        let clampedHigh = OmniHardwareRefreshSchedule(fastMetricsIntervalSeconds: 50, slowMetricsIntervalSeconds: 99)
        XCTAssertEqual(clampedHigh.fastMetricsIntervalSeconds, 10)
        XCTAssertEqual(clampedHigh.slowMetricsIntervalSeconds, 30)

        // 旧版 AppearancePreferences JSON 缺失新字段时必须无损解码并使用默认关闭状态
        let legacyJSON = """
        {
          "iconPlacement": "both",
          "iconSizePt": 24,
          "ringStrokeStyle": "regular",
          "accentTheme": "pine"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertFalse(decoded.showsPluginCapsule)
        XCTAssertFalse(decoded.expandsHighEnergyAppsList)
        XCTAssertEqual(decoded.hardwareRefreshSchedule, .default)
        XCTAssertNil(decoded.customIconColors.pluggedInHex)
        XCTAssertNil(decoded.customIconColors.airPodsLeftHex)
        XCTAssertNil(decoded.customIconColors.airPodsRightHex)
    }

    func testCapsulePresetsAndNotchOverlapRiskThresholds() {
        var scene = OmniSceneState()
        scene.applyCapsulePreset(.developer)
        XCTAssertTrue(scene.showsCPUCapsule)
        XCTAssertTrue(scene.showsMemoryCapsule)
        XCTAssertTrue(scene.showsNetworkCapsule)
        XCTAssertTrue(scene.showsTemperatureCapsule)
        XCTAssertFalse(scene.showsPluginCapsule)

        scene.applyCapsulePreset(.allInOne)
        XCTAssertTrue(scene.showsGPUCapsule)
        XCTAssertTrue(scene.showsFPSCapsule)
        XCTAssertTrue(scene.showsDiskCapsule)
        XCTAssertTrue(scene.showsPowerCapsule)

        scene.applyCapsulePreset(.minimal)
        XCTAssertEqual(scene.activeMenuBarCapsules, [.primary])

        XCTAssertEqual(OmniStatusBarStripLayout.notchOverlapRisk(totalWidthPt: 120.0), .safe)
        XCTAssertEqual(OmniStatusBarStripLayout.notchOverlapRisk(totalWidthPt: 185.0), .caution)
        XCTAssertEqual(OmniStatusBarStripLayout.notchOverlapRisk(totalWidthPt: 260.0), .high)
    }

    func testFullScreenWindowCoveringScreenGeometry() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        XCTAssertTrue(
            OmniFullScreenActivityDetector.isWindowCoveringScreen(
                windowBounds: CGRect(x: 0, y: 0, width: 1512, height: 982),
                screenFrame: screen
            )
        )
        XCTAssertTrue(
            OmniFullScreenActivityDetector.isWindowCoveringScreen(
                windowBounds: CGRect(x: 0, y: 0, width: 1500, height: 970),
                screenFrame: screen
            )
        )
        XCTAssertFalse(
            OmniFullScreenActivityDetector.isWindowCoveringScreen(
                windowBounds: CGRect(x: 40, y: 40, width: 1200, height: 800),
                screenFrame: screen
            )
        )
        XCTAssertFalse(
            OmniFullScreenActivityDetector.isWindowCoveringScreen(
                windowBounds: CGRect.zero,
                screenFrame: screen
            )
        )
    }

    func testLocalIconPluginLoaderSecurityAndDemoInstall() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("torus-plugin-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        // 1. 示例插件安装与合法只读解析
        XCTAssertTrue(OmniLocalIconPluginLoader.installExamplePluginIfNeeded(in: tempRoot))
        let demoSnap = OmniLocalIconPluginLoader.loadFirstEnabledPlugin(in: tempRoot)
        XCTAssertNotNil(demoSnap)
        XCTAssertEqual(demoSnap?.topLabel, "PING")
        XCTAssertEqual(demoSnap?.bottomValue, "12ms")

        // 2. 路径穿越（..）必须拦截
        let traversalDir = tempRoot.appendingPathComponent("a-traversal", isDirectory: true)
        try fm.createDirectory(at: traversalDir, withIntermediateDirectories: true)
        let traversalManifest = """
        {"id":"bad1","name":"Traversal","label":"BAD","dataFile":"../secret.json"}
        """.data(using: .utf8)!
        try traversalManifest.write(to: traversalDir.appendingPathComponent("manifest.json"))
        let loadedAfterTraversal = OmniLocalIconPluginLoader.loadFirstEnabledPlugin(in: tempRoot)
        XCTAssertEqual(loadedAfterTraversal?.pluginID, "latency-demo")

        // 3. 超出 64 KB 上限与符号链接文件必须拦截
        let oversizedDir = tempRoot.appendingPathComponent("00-oversized", isDirectory: true)
        try fm.createDirectory(at: oversizedDir, withIntermediateDirectories: true)
        try "{\"id\":\"big\",\"name\":\"Big\",\"label\":\"BIG\",\"dataFile\":\"data.json\"}".data(using: .utf8)!
            .write(to: oversizedDir.appendingPathComponent("manifest.json"))
        let bigPayload = "{\"value\":\"" + String(repeating: "A", count: 70 * 1024) + "\"}"
        try bigPayload.data(using: .utf8)!.write(to: oversizedDir.appendingPathComponent("data.json"))
        let loadedOver = OmniLocalIconPluginLoader.loadFirstEnabledPlugin(in: tempRoot)
        XCTAssertEqual(loadedOver?.pluginID, "latency-demo")

        let symlinkDir = tempRoot.appendingPathComponent("01-symlink", isDirectory: true)
        try fm.createDirectory(at: symlinkDir, withIntermediateDirectories: true)
        try "{\"id\":\"sym\",\"name\":\"Sym\",\"label\":\"SYM\",\"dataFile\":\"data.json\"}".data(using: .utf8)!
            .write(to: symlinkDir.appendingPathComponent("manifest.json"))
        let outsideFile = tempRoot.appendingPathComponent("outside.json")
        try "{\"value\":\"PWN\"}".data(using: .utf8)!.write(to: outsideFile)
        try fm.createSymbolicLink(at: symlinkDir.appendingPathComponent("data.json"), withDestinationURL: outsideFile)
        let loadedSym = OmniLocalIconPluginLoader.loadFirstEnabledPlugin(in: tempRoot)
        XCTAssertEqual(loadedSym?.pluginID, "latency-demo")
    }

    func testLocalIconPluginLoaderDiagnosticsAndSystemHardwareBridge() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("torus-diag-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let missingInspect = OmniLocalIconPluginLoader.inspectPlugins(in: root)
        XCTAssertNil(missingInspect.snapshot)
        XCTAssertEqual(missingInspect.diagnostic, .directoryEmpty)

        // 1. 格式无效 -> .invalidJSON
        let badDir = root.appendingPathComponent("bad-json", isDirectory: true)
        try fm.createDirectory(at: badDir, withIntermediateDirectories: true)
        try "{\"id\":\"bad\",\"name\":\"Bad\",\"label\":\"BAD\",\"dataFile\":\"data.json\"}".data(using: .utf8)!
            .write(to: badDir.appendingPathComponent("manifest.json"))
        try "{not-valid-json".data(using: .utf8)!.write(to: badDir.appendingPathComponent("data.json"))
        let badInspect = OmniLocalIconPluginLoader.inspectPlugins(in: root)
        XCTAssertNil(badInspect.snapshot)
        XCTAssertEqual(badInspect.diagnostic, .invalidJSON(pluginFolder: "bad-json"))

        // 2. 超限文件 -> .exceededMaxSize
        try fm.removeItem(at: badDir)
        let overDir = root.appendingPathComponent("too-big", isDirectory: true)
        try fm.createDirectory(at: overDir, withIntermediateDirectories: true)
        try "{\"id\":\"over\",\"name\":\"Over\",\"label\":\"OVR\",\"dataFile\":\"data.json\"}".data(using: .utf8)!
            .write(to: overDir.appendingPathComponent("manifest.json"))
        let huge = "{\"value\":\"" + String(repeating: "X", count: 70 * 1024) + "\"}"
        try huge.data(using: .utf8)!.write(to: overDir.appendingPathComponent("data.json"))
        let overInspect = OmniLocalIconPluginLoader.inspectPlugins(in: root)
        XCTAssertNil(overInspect.snapshot)
        XCTAssertEqual(overInspect.diagnostic, .exceededMaxSize(pluginFolder: "too-big"))

        // 3. 路径穿越/符号链接 -> .blockedUnsafePath
        try fm.removeItem(at: overDir)
        let unsafeDir = root.appendingPathComponent("unsafe-path", isDirectory: true)
        try fm.createDirectory(at: unsafeDir, withIntermediateDirectories: true)
        try "{\"id\":\"sec\",\"name\":\"Sec\",\"label\":\"SEC\",\"dataFile\":\"../escape.json\"}".data(using: .utf8)!
            .write(to: unsafeDir.appendingPathComponent("manifest.json"))
        let unsafeInspect = OmniLocalIconPluginLoader.inspectPlugins(in: root)
        XCTAssertNil(unsafeInspect.snapshot)
        XCTAssertEqual(unsafeInspect.diagnostic, .blockedUnsafePath(pluginFolder: "unsafe-path"))

        // 4. 有效示例插件 -> .loaded
        try fm.removeItem(at: unsafeDir)
        XCTAssertTrue(OmniLocalIconPluginLoader.installExamplePluginIfNeeded(in: root))
        let okInspect = OmniLocalIconPluginLoader.inspectPlugins(in: root)
        XCTAssertNotNil(okInspect.snapshot)
        XCTAssertEqual(okInspect.diagnostic, .loaded(activeName: "Local Metric Demo", totalDetected: 1))

        // 5. 重命名后的 OmniSystemHardwareBridge 回归校验
        XCTAssertEqual(
            OmniSystemHardwareBridge.makeInputSourceShortLabel(
                id: "com.apple.keylayout.ABC",
                name: "ABC",
                languages: ["en"],
                capsLockEnabled: false
            ),
            "a"
        )
        XCTAssertEqual(
            OmniSystemHardwareBridge.makeInputSourceShortLabel(
                id: "com.apple.inputmethod.SCIM.ITABC",
                name: "简体拼音",
                languages: ["zh-Hans"],
                usesZhongForPinyin: true
            ),
            "中"
        )
        let ports = [OmniSystemHardwareBridge.USBPortNode(portDescription: "USB-C@1", portNumber: 1)]
        let devices = [OmniSystemHardwareBridge.USBDeviceNode(portDescription: "USB-C@1", productName: "Dock", deviceClass: 0, locationID: 1)]
        XCTAssertEqual(OmniSystemHardwareBridge.usbAccessoryName(channel: 1, ports: ports, devices: devices), "Dock")
    }

    func testPeripheralPmsetPerPartChargingMerge() {
        let baseDevice = OmniPeripheralInfo(
            id: "AA:BB:CC:11:22:33",
            name: "AirPods Pro",
            kind: .airPods,
            isConnected: true,
            batteryPercent: 80,
            leftBudPercent: 80,
            rightBudPercent: 95,
            casePercent: 50
        )
        let xmlSample = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Current Capacity</key><integer>82</integer>
            <key>Is Charging</key><true/>
            <key>Max Capacity</key><integer>100</integer>
            <key>Name</key><string>AirPods Pro</string>
            <key>Part Identifier</key><string>Left</string>
            <key>Type</key><string>Accessory Source</string>
        </dict>
        </plist>
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Current Capacity</key><integer>96</integer>
            <key>Is Charging</key><false/>
            <key>Max Capacity</key><integer>100</integer>
            <key>Name</key><string>AirPods Pro</string>
            <key>Part Identifier</key><string>Right</string>
            <key>Type</key><string>Accessory Source</string>
        </dict>
        </plist>
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Current Capacity</key><integer>55</integer>
            <key>Is Charging</key><true/>
            <key>Max Capacity</key><integer>100</integer>
            <key>Name</key><string>AirPods Pro</string>
            <key>Part Identifier</key><string>Case</string>
            <key>Type</key><string>Accessory Source</string>
        </dict>
        </plist>
        """
        let merged = OmniPeripheralParser.mergePmsetAccessoryPowerSources(into: [baseDevice], xmlOutput: xmlSample)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].leftBudPercent, 82)
        XCTAssertTrue(merged[0].leftBudCharging)
        XCTAssertEqual(merged[0].rightBudPercent, 96)
        XCTAssertFalse(merged[0].rightBudCharging)
        XCTAssertEqual(merged[0].casePercent, 55)
        XCTAssertTrue(merged[0].caseCharging)
        XCTAssertTrue(merged[0].isCharging)
    }

    func testPMSetParserHighPowerModeSupportedFlag() {
        let supportedOut = """
        Currently in use:
         lowpowermode         0
         highpowermode        1
        """
        let parsedSupported = OmniPowerHelperPMSetParser.parse(pmsetOutput: supportedOut)
        XCTAssertTrue(parsedSupported.supported)
        XCTAssertTrue(parsedSupported.highPowerModeSupported)
        XCTAssertTrue(parsedSupported.highPowerMode)

        let unsupportedOut = """
        Currently in use:
         lowpowermode         1
         standby              1
        """
        let parsedUnsupported = OmniPowerHelperPMSetParser.parse(pmsetOutput: unsupportedOut)
        XCTAssertTrue(parsedUnsupported.supported)
        XCTAssertFalse(parsedUnsupported.highPowerModeSupported)
        XCTAssertFalse(parsedUnsupported.highPowerMode)
    }

    @MainActor
    func testPluggedInColorAirPodsSplitColorsMuteGuardAndRenderLoopBaseline() {
        var custom = OmniIconCustomColors.empty
        custom.pluggedInHex = "#32ADE6"
        custom.airPodsLeftHex = "#0A84FF"
        custom.airPodsRightHex = "#FF9F0A"

        var scene = OmniSceneState(
            batteryLevel: 0.80,
            isCharging: false,
            isPluggedIn: true
        )
        scene.outerRingSource = .systemBattery
        scene.masterVolume = 0.65
        scene.isMuted = true
        scene.airPodsOuterRingDualSplit = true
        scene.customIconColors = custom
        scene.systemVitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 25,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 8_000_000_000,
            memoryPressure: .normal,
            memoryPressurePercent: 42,
            isSupported: true
        )
        scene.localPluginSnapshot = OmniLocalIconPluginSnapshot(
            pluginID: "p",
            pluginName: "P",
            topLabel: "API",
            bottomValue: "15ms"
        )
        scene.showsPluginCapsule = true

        let layers = OmniWidgetRenderer.renderAppKitLayers(size: CGSize(width: 24, height: 24), scale: 2.0, scene: scene)
        XCTAssertEqual(layers.plan.chromaticAccent, .pluggedIn)
        XCTAssertTrue(layers.plan.requiresChromaticOverlay)
        XCTAssertNotNil(layers.chromaticImage)
        // 静音双保险归零防线
        XCTAssertEqual(layers.plan.baseIndicatorFraction, 0.0, accuracy: 0.0001)
        XCTAssertTrue(layers.plan.isBaseMuted)

        // AirPods 分耳自定义色彩也应激活彩色图层
        scene.outerRingSource = .airPods
        scene.connectedPeripherals = [
            OmniPeripheralInfo(
                id: "AP-1",
                name: "AirPods Pro",
                kind: .airPods,
                isConnected: true,
                batteryPercent: 75,
                leftBudPercent: 70,
                rightBudPercent: 90
            )
        ]
        let airPodsLayers = OmniWidgetRenderer.renderAppKitLayers(size: CGSize(width: 24, height: 24), scale: 2.0, scene: scene)
        XCTAssertNotNil(airPodsLayers.chromaticImage)

        // 连续 120 次全量渲染循环（含内存压力胶囊与本地 JSON 插件胶囊）稳定性与尺寸收敛基线
        let layout = OmniStatusBarStripLayout.compute(
            activeCapsules: [.memory, .plugin, .primary],
            iconSizePt: 24,
            barHeight: 24,
            spacing: .compact
        )
        for tick in 0..<120 {
            var loopScene = scene
            loopScene.batteryLevel = 0.50 + Double(tick % 40) * 0.01
            loopScene.systemVitals.memoryPressurePercent = 30 + (tick % 50)
            let strip = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
                layout: layout,
                iconPt: 24,
                scale: 2.0,
                scene: loopScene
            )
            XCTAssertGreaterThan(strip.templateImage.size.width, 0)
            XCTAssertGreaterThan(strip.templateImage.size.height, 0)
        }
    }
}

private actor DemandLevelRecorder {
    var levels: [OmniDemandLevel] = []
    func record(_ level: OmniDemandLevel) {
        levels.append(level)
    }
}
