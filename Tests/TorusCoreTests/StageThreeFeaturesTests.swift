import XCTest
import Foundation
@testable import TorusCore

final class StageThreeFeaturesTests: XCTestCase {

    // MARK: - 1. 5 套内置 JSON 图标插件模板库与多插件精准切换

    func testBuiltInPluginTemplatesAndSafeInstallationAndPreferredSelection() throws {
        let templates = OmniLocalIconPluginTemplate.builtInTemplates
        XCTAssertEqual(templates.count, 5)
        XCTAssertEqual(Set(templates.map(\.id)).count, 5)
        XCTAssertEqual(Set(templates.map(\.folderName)).count, 5)

        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("torus-plugin-templates-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        for template in templates {
            XCTAssertTrue(OmniLocalIconPluginLoader.installTemplate(template, in: tempRoot, overwrite: false))
        }

        let defaultInspection = OmniLocalIconPluginLoader.inspectPlugins(in: tempRoot, preferredPluginID: nil)
        XCTAssertEqual(defaultInspection.availableSnapshots.count, 5)
        XCTAssertNotNil(defaultInspection.snapshot)
        if case .loaded(_, let total) = defaultInspection.diagnostic {
            XCTAssertEqual(total, 5)
        } else {
            XCTFail("Expected .loaded diagnostic, got \(defaultInspection.diagnostic)")
        }

        // 指定首选插件 ID 时应精确命中该模板
        let targetTemplate = templates[2] // pomodoro-focus
        let preferredInspection = OmniLocalIconPluginLoader.inspectPlugins(
            in: tempRoot,
            preferredPluginID: targetTemplate.manifest.id
        )
        XCTAssertEqual(preferredInspection.snapshot?.pluginID, targetTemplate.manifest.id)
        XCTAssertEqual(preferredInspection.snapshot?.topLabel, targetTemplate.manifest.label)
        XCTAssertEqual(preferredInspection.snapshot?.bottomValue, targetTemplate.initialData.value)

        // 首选 ID 不存在时回退至首个有效插件
        let fallbackInspection = OmniLocalIconPluginLoader.inspectPlugins(
            in: tempRoot,
            preferredPluginID: "non-existent-plugin-id"
        )
        XCTAssertEqual(fallbackInspection.snapshot?.pluginID, preferredInspection.availableSnapshots.first?.pluginID)
        XCTAssertEqual(fallbackInspection.snapshot?.bottomValue, preferredInspection.availableSnapshots.first?.bottomValue)

        // 现场写入更新 data.json 的 value 应立刻回读生效且保留原标题与配色
        XCTAssertTrue(OmniLocalIconPluginLoader.updatePluginValue(
            pluginID: targetTemplate.manifest.id,
            newValue: "14:20",
            in: tempRoot
        ))
        let updatedInspection = OmniLocalIconPluginLoader.inspectPlugins(
            in: tempRoot,
            preferredPluginID: targetTemplate.manifest.id
        )
        XCTAssertEqual(updatedInspection.snapshot?.bottomValue, "14:20")
        XCTAssertEqual(updatedInspection.snapshot?.topLabel, targetTemplate.manifest.label)
        XCTAssertEqual(updatedInspection.snapshot?.folderName, targetTemplate.folderName)

        // 插件详情弹窗路由尺寸应为紧凑防留白尺寸
        let pluginSize = OmniPanelSizeResolver.designSize(for: .pluginDetails, preset: .panoramic)
        XCTAssertEqual(pluginSize.width, 420.0, accuracy: 0.001)
        XCTAssertEqual(pluginSize.height, 480.0, accuracy: 0.001)

        // 非法目录名包含路径逃逸字符时应拦截拒绝写入
        let unsafeTemplate = OmniLocalIconPluginTemplate(
            folderName: "../escape",
            symbolName: "exclamationmark.triangle",
            titleKey: "t",
            descriptionKey: "d",
            manifest: OmniLocalIconPluginManifest(id: "bad", name: "Bad", label: "BAD"),
            initialData: OmniLocalIconPluginData(value: "ERR"),
            shellUpdateExample: ""
        )
        XCTAssertFalse(OmniLocalIconPluginLoader.installTemplate(unsafeTemplate, in: tempRoot))
    }

    // MARK: - 2. 多外接屏与音频工作台快照（OmniDeskProfile）

    func testDeskProfileSignatureCaptureMatchingAndCommandCatalog() {
        let builtin = OmniDDCDisplayInfo(id: 1, name: "Built-in Liquid Retina XDR", brightness: 0.6, isControlSupported: false)
        let extA = OmniDDCDisplayInfo(id: 202, name: "Studio Display", brightness: 0.75, isControlSupported: true)
        let extB = OmniDDCDisplayInfo(id: 101, name: "Dell U2723QE", brightness: 0.45, isControlSupported: true)
        let extUnsupported = OmniDDCDisplayInfo(id: 303, name: "HDMI TV", brightness: 0.8, isControlSupported: false)

        // 仅内置屏时签名为 nil
        XCTAssertNil(OmniDeskProfileMatcher.displaySignature(for: [builtin], builtinDisplayID: 1))

        // 多外接屏排序稳定，不依赖输入数组顺序且排除内置屏
        let sigOrder1 = OmniDeskProfileMatcher.displaySignature(for: [builtin, extA, extB], builtinDisplayID: 1)
        let sigOrder2 = OmniDeskProfileMatcher.displaySignature(for: [extB, extA, builtin], builtinDisplayID: 1)
        XCTAssertNotNil(sigOrder1)
        XCTAssertEqual(sigOrder1, sigOrder2)
        XCTAssertFalse(sigOrder1?.contains("Liquid Retina") ?? true)

        var scene = OmniSceneState()
        scene.builtinDisplayID = 1
        scene.ddcDisplays = [builtin, extA, extB, extUnsupported]
        scene.outputDevices = [
            OmniAudioOutputDevice(id: 50, uid: "uid-studio", name: "Studio Speakers", isCurrent: true)
        ]
        scene.isInputMuted = true
        scene.isAwakeEngaged = true
        scene.awakeMode = .lockScreenAllowed

        let captured = OmniDeskProfileMatcher.captureCurrentDeskProfile(
            name: "  工作室双屏  ",
            scene: scene,
            bindCurrentDisplays: true
        )
        XCTAssertEqual(captured.name, "工作室双屏")
        XCTAssertEqual(captured.audioOutputUID, "uid-studio")
        XCTAssertEqual(captured.audioOutputName, "Studio Speakers")
        XCTAssertEqual(captured.muteMicrophone, true)
        XCTAssertEqual(captured.awakeMode, .lockScreenAllowed)
        XCTAssertEqual(captured.displayBrightnesses.count, 2)
        let fullExternalSig = OmniDeskProfileMatcher.displaySignature(for: scene.ddcDisplays, builtinDisplayID: 1)
        XCTAssertEqual(captured.autoApplyDisplaySignature, fullExternalSig)

        // 热插拔拓扑匹配测试（外接屏列表乱序仍应精确匹配）
        let matched = OmniDeskProfileMatcher.matchedProfile(
            for: [extUnsupported, extB, builtin, extA],
            builtinDisplayID: 1,
            profiles: [captured]
        )
        XCTAssertEqual(matched?.id, captured.id)
        XCTAssertNil(OmniDeskProfileMatcher.matchedProfile(for: [builtin, extA], builtinDisplayID: 1, profiles: [captured]))

        // ⌘K 目录应收录该工作台快照
        scene.deskProfiles = [captured]
        let catalog = OmniCommandPaletteEngine.buildCatalog(scene: scene)
        XCTAssertTrue(catalog.contains { $0.action == .applyDeskProfile(id: captured.id) })
    }

    // MARK: - 3. 阶段 3 持久化往返与向后兼容

    func testPreferredPluginIDAndDeskProfilesPersistenceRoundTripAndLegacyFallback() throws {
        let profile = OmniDeskProfile(
            name: "Home Desk",
            audioOutputUID: "uid-m230",
            audioOutputName: "EDIFIER M230",
            muteMicrophone: false,
            awakeMode: .displayAlwaysOn,
            displayBrightnesses: [
                OmniDeskDisplayBrightnessPreset(displayID: 77, displayName: "U27U2D", brightness: 0.65)
            ],
            autoApplyDisplaySignature: "U27U2D#77"
        )

        var appearance = OmniPreferencesStore.AppearancePreferences()
        appearance.preferredLocalPluginID = "git-branch"
        appearance.deskProfiles = [profile]

        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        XCTAssertEqual(decoded.preferredLocalPluginID, "git-branch")
        XCTAssertEqual(decoded.deskProfiles, [profile])

        let legacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: Data("{}".utf8))
        XCTAssertNil(legacy.preferredLocalPluginID)
        XCTAssertTrue(legacy.deskProfiles.isEmpty)
    }

    // MARK: - 4. 设置窗 GPU 优化：高频遥测差分过滤验证

    func testNonTelemetryDiffIgnoresHighFrequencyVitalsButPreservesConfigAndDeviceChanges() {
        let base = OmniSceneState()
        var telemetryTick = base
        telemetryTick.wattage = 24.5
        telemetryTick.remainingMinutesEstimate = 140
        telemetryTick.batteryTemperatureCelsius = 39.2
        telemetryTick.bytesInPerSec = 512_000
        telemetryTick.bytesOutPerSec = 64_000
        telemetryTick.peakBytesInPerSec = 1_024_000
        telemetryTick.downloadHistory = [100, 200, 300]
        telemetryTick.awakeRemainingSeconds = 1234
        telemetryTick.chargingAnimationPhase = 0.7
        telemetryTick.nowPlaying.positionSeconds = 42.5
        telemetryTick.nowPlaying.durationSeconds = 210.0
        telemetryTick.nowPlaying.sampleDate = Date().addingTimeInterval(5)
        telemetryTick.systemVitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 72,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 12_000_000_000,
            memoryPressure: .warning,
            gpuUsagePercent: 44,
            displayFPS: 60,
            isDisplayFPSSupported: true,
            cpuTemperatureCelsius: 70,
            isSupported: true
        )

        // 高频遥测与进度跳动不应触发背景设置页的 SwiftUI viewModel.scene 重绘
        XCTAssertFalse(telemetryTick.differsBeyondHighFrequencyTelemetry(from: base))

        // 但只要改变配置、图标风格、设备列表、曲目名或防休眠状态就必须立刻同步
        var styleChanged = telemetryTick
        styleChanged.primaryIconStyle = .splitTorus
        XCTAssertTrue(styleChanged.differsBeyondHighFrequencyTelemetry(from: base))

        var trackChanged = telemetryTick
        trackChanged.nowPlaying.title = "New Song"
        XCTAssertTrue(trackChanged.differsBeyondHighFrequencyTelemetry(from: base))

        var awakeChanged = telemetryTick
        awakeChanged.isAwakeEngaged = true
        XCTAssertTrue(awakeChanged.differsBeyondHighFrequencyTelemetry(from: base))
    }
}
