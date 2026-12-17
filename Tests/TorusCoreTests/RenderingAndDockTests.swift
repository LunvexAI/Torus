import XCTest
import Foundation
@testable import TorusCore
import TorusHardwareBridge
#if canImport(AppKit)
import AppKit
#endif


final class RenderingAndDockTests: XCTestCase {

    // MARK: - OB-M3-01 & OB-M3-03 & OB-M4-01: 双图层渲染、Dock 缓存剥离与无箭头面板边缘钳制
    func testDualLayerTemplateSeparationAndDockDebounce() async {
        var scene = OmniSceneState(batteryLevel: 0.82, isCharging: false, isPluggedIn: true)
        let normalPlan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertTrue(normalPlan.templateLayerIsTemplate)
        XCTAssertFalse(normalPlan.requiresChromaticOverlay)

        // 开启防休眠后，自动激活顶层琥珀金 Chromatic 图层，同时底层保持 Template
        scene.isAwakeEngaged = true
        let awakePlan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertTrue(awakePlan.templateLayerIsTemplate)
        XCTAssertTrue(awakePlan.requiresChromaticOverlay)
        XCTAssertEqual(awakePlan.chromaticAccent, .awakeAmber)

        // 验证高频网速变动绝不触发 Dock Tile 重绘
        let dockDecider = OmniDockTileUpdateDecider()
        let firstRedraw = await dockDecider.shouldRedrawDock(for: scene)
        XCTAssertTrue(firstRedraw)

        for i in 1...100 {
            scene.bytesInPerSec = UInt64(i * 150_000)
            scene.awakeRemainingSeconds = 3600 - i
            let triggered = await dockDecider.shouldRedrawDock(for: scene)
            XCTAssertFalse(triggered)
        }
        let totalRedraws = await dockDecider.redrawCount
        XCTAssertEqual(totalRedraws, 1)
    }

    func testScreenBoundaryClamping() {
        let screenFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let rightmostButton = CGRect(x: 1410, y: 876, width: 26, height: 22)
        let panelSize = CGSize(width: 360, height: 500)

        let origin = OmniPanelGeometryCalculator.anchoredOrigin(
            buttonFrameOnScreen: rightmostButton,
            panelSize: panelSize,
            screenVisibleFrame: screenFrame,
            edgeMargin: 8.0,
            topGap: 4.0
        )
        // 最大 X 坐标不得超过 1440 - 360 - 8 = 1072
        XCTAssertEqual(origin.x, 1072)
        XCTAssertEqual(origin.y, 372)
    }
    // MARK: - OB-DOCK-01: 程序坞背景样式必须真实决定渲染参数

    /// 4 case × 系统深/浅 = 8 组合穷举。此前 renderDockIcon 完全忽略该字段，
    /// 导致「程序坞背景」Picker 切了却看不到任何变化；这里把解析规则锁死。
    func testDockBackdropResolvesAllStyleAndAppearanceCombinations() {
        let cases: [(OmniDockBackgroundStyle, Bool, Bool, Bool)] = [
            // style, systemIsDark, expectedDarkBase, expectedBrandBlue
            (.brand, true, true, true),
            (.brand, false, true, true),
            (.system, true, true, false),
            (.system, false, false, false),
            (.dark, true, true, false),
            (.dark, false, true, false),
            (.light, true, false, false),
            (.light, false, false, false)
        ]
        for (style, systemIsDark, expectedDark, expectedBrandBlue) in cases {
            let resolved = style.backdrop(systemIsDark: systemIsDark)
            XCTAssertEqual(resolved.usesDarkBase, expectedDark,
                "\(style.rawValue) / systemDark=\(systemIsDark) 的底座深浅不对")
            XCTAssertEqual(resolved.isBrandBlue, expectedBrandBlue,
                "\(style.rawValue) / systemDark=\(systemIsDark) 的品牌蓝标记不对")
        }
    }

    func testDockBackdropExplicitStylesOverrideSystemAppearance() {
        XCTAssertEqual(
            OmniDockBackgroundStyle.brand.backdrop(systemIsDark: false),
            OmniDockBackdrop(usesDarkBase: true, isBrandBlue: true),
            "品牌蓝底必须保持深色前景逻辑且带品牌蓝底座标记"
        )
        XCTAssertEqual(
            OmniDockBackgroundStyle.dark.backdrop(systemIsDark: false),
            OmniDockBackdrop(usesDarkBase: true, isBrandBlue: false),
            "显式深色必须覆盖浅色系统外观"
        )
        XCTAssertEqual(
            OmniDockBackgroundStyle.light.backdrop(systemIsDark: true),
            OmniDockBackdrop(usesDarkBase: false, isBrandBlue: false),
            "显式浅色必须覆盖深色系统外观"
        )
        XCTAssertEqual(OmniDockBackgroundStyle.allCases.count, 4)
    }

    func testShouldUseNativeStaticAppIconPolicy() {
        XCTAssertFalse(OmniWidgetRenderer.shouldUseNativeStaticAppIcon(
            for: OmniSceneState(iconPlacement: .both, dockBackgroundStyle: .brand)
        ))
        XCTAssertFalse(OmniWidgetRenderer.shouldUseNativeStaticAppIcon(
            for: OmniSceneState(iconPlacement: .dock, dockBackgroundStyle: .dark)
        ))
        XCTAssertTrue(OmniWidgetRenderer.shouldUseNativeStaticAppIcon(
            for: OmniSceneState(iconPlacement: .menuBar, dockBackgroundStyle: .brand)
        ))
        XCTAssertTrue(OmniWidgetRenderer.shouldUseNativeStaticAppIcon(
            for: OmniSceneState(iconPlacement: .menuBar, dockBackgroundStyle: .dark)
        ))
    }
    /// 6 个被 renderAppKitLayers 真实消费、但此前未纳入 Dock 判重的外观字段，
    /// 任一变化都必须让 OmniDockRenderKey 改变，否则改设置时 Dock 瓷砖不重绘。
    func testDockRenderKeyIncludesAllAppearanceFields() {
        let baseScene = OmniSceneState()
        let baseKey = OmniDockRenderKey(from: baseScene)

        var variants: [OmniSceneState] = []

        var v1 = baseScene
        v1.fullRingThresholdPercent = 80
        variants.append(v1)

        var v2 = baseScene
        v2.lowBatteryRedThresholdPercent = 35
        variants.append(v2)

        var v3 = baseScene
        v3.showsChargingBoltInTopGap = !baseScene.showsChargingBoltInTopGap
        variants.append(v3)

        var v4 = baseScene
        v4.showsBatteryPercentageInTopGap = !baseScene.showsBatteryPercentageInTopGap
        variants.append(v4)

        var v5 = baseScene
        v5.usesBluetoothAudioIconTakeover = true
        variants.append(v5)

        var v6 = baseScene
        v6.usesBluetoothVolumeBlueTint = false
        variants.append(v6)

        var v7 = baseScene
        v7.iconPlacement = .menuBar
        variants.append(v7)

        for (index, variant) in variants.enumerated() {
            XCTAssertNotEqual(OmniDockRenderKey(from: variant), baseKey,
                "变体 #\(index) 只改了一个外观字段，Dock 渲染 Key 必须随之变化")
        }
    }

    func testAppearancePreferencesRoundTripFromScene() {
        let scene = OmniSceneState(
            iconSizePt: 30,
            dockBackgroundStyle: .dark,
            volumeIndicatorStyle: .arc,
            fullRingThresholdPercent: 80,
            usesBluetoothVolumeBlueTint: false
        )
        let snapshot = OmniPreferencesStore.AppearancePreferences(scene: scene)

        var restored = OmniSceneState()
        snapshot.apply(to: &restored)
        let snapshot2 = OmniPreferencesStore.AppearancePreferences(scene: restored)

        XCTAssertEqual(snapshot, snapshot2,
            "外观快照写回场景再抓取必须逐字段相等")
    }

    /// 直接证明用户反馈的「程序坞背景切换没有任何反应」已修复：
    /// 不同背景样式必须真的画出不同的 Dock 瓷砖，而不只是改了 scene 字段。
    func testRenderDockIconDiffersAcrossBackgroundStyles() throws {
        #if canImport(AppKit)
        let styles: [OmniDockBackgroundStyle] = [.brand, .system, .dark, .light]
        var images: [Data] = []
        for style in styles {
            let image = OmniWidgetRenderer.renderDockIcon(
                scene: OmniSceneState(dockBackgroundStyle: style),
                pixelSize: 48
            )
            guard let data = image.tiffRepresentation else {
                throw XCTSkip("当前测试进程无法合成 NSImage 位图，跳过像素级比较")
            }
            XCTAssertFalse(data.isEmpty, "\(style.rawValue) 必须产出非空 Dock 位图")
            images.append(data)
        }
        XCTAssertEqual(images.count, styles.count)
        // .brand(0) vs .dark(2) / .light(3)
        XCTAssertNotEqual(images[0], images[2],
            "品牌蓝底必须与深色瓷砖明显区分")
        XCTAssertNotEqual(images[0], images[3],
            "品牌蓝底必须与浅色瓷砖明显区分")
        XCTAssertNotEqual(images[2], images[3],
            "显式深色与显式浅色必须画出不同的 Dock 瓷砖")
        #endif
    }
    // MARK: - OB-AUDIO-DOTS-01: 四段音量圆点分阶映射与 Dock 跨分阶即时重绘

    func testVolumeDotCountFourStepMapping() {
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.0, isMuted: false), 0)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.85, isMuted: true), 0)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.01, isMuted: false), 1, "1% 极小音量非静音时必须点亮第 1 颗点")
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.25, isMuted: false), 1)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.26, isMuted: false), 2)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.50, isMuted: false), 2)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.51, isMuted: false), 3)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.75, isMuted: false), 3)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 0.76, isMuted: false), 4)
        XCTAssertEqual(OmniWidgetRenderer.volumeDotCount(fraction: 1.0, isMuted: false), 4)
    }

    func testDockRenderKeyDetectsVolumeDotStepCrossing() {
        let s1 = OmniSceneState(masterVolume: 0.24, isMuted: false)
        let s2 = OmniSceneState(masterVolume: 0.26, isMuted: false)
        let k1 = OmniDockRenderKey(from: s1)
        let k2 = OmniDockRenderKey(from: s2)
        XCTAssertEqual(k1.volumeDotSteps, 1)
        XCTAssertEqual(k2.volumeDotSteps, 2)
        XCTAssertNotEqual(k1, k2, "音量跨过 25% 分阶边界（1 颗点 -> 2 颗点）时 Dock 渲染 Key 必须变化以触发重绘")
    }

    // MARK: - OB-PANEL-HEIGHT-01: 紧凑屏幕下拉面板高度钳制与输入法大小写感知

    func testEffectivePanelHeightClampsOnCompactScreen() {
        let compactVisible = CGRect(x: 0, y: 70, width: 1440, height: 740)
        let clamped = OmniPanelGeometryCalculator.effectivePanelHeight(
            screenVisibleFrame: compactVisible,
            designHeight: 800,
            minHeight: 480,
            verticalMargin: 16
        )
        XCTAssertEqual(clamped, 724, "紧凑屏幕（可见高度 740pt）上面板高度必须钳制到 724pt，防止底部工具栏越界失灵")

        let largeVisible = CGRect(x: 0, y: 70, width: 2560, height: 1320)
        let full = OmniPanelGeometryCalculator.effectivePanelHeight(
            screenVisibleFrame: largeVisible,
            designHeight: 800,
            minHeight: 480,
            verticalMargin: 16
        )
        XCTAssertEqual(full, 800, "大屏幕（可见高度充足）上保持 800pt 标准设计高度")
    }
    func testFullRingThresholdAppliesOnlyWhilePluggedIn() {
        var battery = OmniSceneState(batteryLevel: 0.80, isPluggedIn: false, fullRingThresholdPercent: 80)
        let onBattery = OmniWidgetRenderer.makeRenderPlan(scene: battery).outerRingProgress
        battery.isPluggedIn = true
        let plugged = OmniWidgetRenderer.makeRenderPlan(scene: battery).outerRingProgress
        XCTAssertLessThan(onBattery, 0.90)
        XCTAssertGreaterThan(plugged, 0.98)
    }

    func testAirPodsOuterRingSplitsBudsAndNeverUsesCase() {
        let airPods = OmniPeripheralInfo(
            id: "airpods",
            name: "AirPods Pro",
            kind: .airPods,
            leftBudPercent: 80,
            rightBudPercent: 40,
            casePercent: 100
        )
        var scene = OmniSceneState(
            batteryLevel: 0.10,
            isInternalBatteryPresent: true,
            outerRingSource: .airPods,
            connectedPeripherals: [airPods]
        )
        let split = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertEqual(split.splitOuterRingProgress?.left ?? -1, 0.80, accuracy: 0.0001)
        XCTAssertEqual(split.splitOuterRingProgress?.right ?? -1, 0.40, accuracy: 0.0001)

        scene.connectedPeripherals[0].rightBudPercent = nil
        let partial = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertEqual(partial.splitOuterRingProgress?.left ?? -1, 0.80, accuracy: 0.0001)
        XCTAssertNil(partial.splitOuterRingProgress?.right)

        scene.connectedPeripherals[0].leftBudPercent = nil
        scene.connectedPeripherals[0].batteryPercent = nil
        let caseOnly = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertNil(caseOnly.splitOuterRingProgress)
        XCTAssertEqual(caseOnly.outerRingProgress, 0.10, accuracy: 0.0001)
    }

    func testSlotFallbackUsesOnlyAvailableRealSource() throws {
        var scene = OmniSceneState(
            batteryLevel: 0.40,
            wattage: 30,
            isInternalBatteryPresent: false,
            slotMapping: OmniSlotMapping(
                outerRing: .batteryOnly,
                centerFocal: .liveSystemWatts,
                baseIndicator: .externalDisplayBrightness,
                fallbackOuterRing: .systemLoad,
                fallbackCenterFocal: .batteryPercentage,
                fallbackBaseIndicator: .masterVolume
            )
        )
        let plan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertEqual(plan.outerRingProgress, 0.50, accuracy: 0.0001)
        XCTAssertEqual(plan.centerText, "30W")
        XCTAssertEqual(plan.baseIndicatorFraction, 0.50, accuracy: 0.0001)

        scene.wattage = nil
        scene.slotMapping.fallbackCenterFocal = nil
        let unavailable = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertEqual(unavailable.centerText, "--")

        let legacy = #"{"outerRing":"batteryOnly","centerFocal":"inputSource","baseIndicator":"masterVolume"}"#
            .data(using: .utf8)!
        let decoded = try JSONDecoder().decode(OmniSlotMapping.self, from: legacy)
        XCTAssertNil(decoded.fallbackOuterRing)
        XCTAssertNil(decoded.fallbackCenterFocal)
        XCTAssertNil(decoded.fallbackBaseIndicator)
    }
    // MARK: - OB-SETTINGS-01: 设置面板扩展字段真实消费链回归
    // 这里的每一条都对应一个新增设置项，断言它确实改变了渲染计划 / 像素 / 持久化，
    // 防止出现「开关能点、字段会存、但没人读」的假设置。

    func testCenterGlyphScaleFollowsWiFiAndBluetoothPreferences() {
        var wifi = OmniSceneState()
        wifi.rssi = -55
        wifi.wifiIconScalePercent = 180
        wifi.bluetoothIconScalePercent = 140
        let wifiPlan = OmniWidgetRenderer.makeRenderPlan(scene: wifi)
        XCTAssertEqual(wifiPlan.centerSymbolName, "wifi")
        XCTAssertEqual(wifiPlan.centerGlyphScale, 1.8, accuracy: 0.0001)

        var bt = wifi
        bt.isBluetoothAudioOutputActive = true
        bt.usesBluetoothAudioIconTakeover = true
        bt.currentOutputDeviceName = "AirPods Pro"
        let btPlan = OmniWidgetRenderer.makeRenderPlan(scene: bt)
        XCTAssertEqual(btPlan.centerSymbolName, "airpodspro")
        XCTAssertEqual(btPlan.centerGlyphScale, 1.4, accuracy: 0.0001,
            "蓝牙接管时必须用蓝牙图标倍率，不能误用 Wi-Fi 倍率")
    }

    func testNetworkIssuePrioritySuppressesBluetoothTakeover() {
        var scene = OmniSceneState()
        scene.activeInterfaceType = .disconnected
        scene.isBluetoothAudioOutputActive = true
        scene.usesBluetoothAudioIconTakeover = true
        scene.currentOutputDeviceName = "AirPods Pro"
        scene.wifiIconScalePercent = 120
        scene.bluetoothIconScalePercent = 160

        let priorityPlan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertEqual(priorityPlan.centerSymbolName, "wifi.slash",
            "断网时开启「网络异常优先」必须保留网络状态图标")
        XCTAssertEqual(priorityPlan.centerGlyphScale, 1.2, accuracy: 0.0001)

        scene.prefersNetworkIssueOverBluetoothIcon = false
        let takeoverPlan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertEqual(takeoverPlan.centerSymbolName, "airpodspro")
        XCTAssertEqual(takeoverPlan.centerGlyphScale, 1.6, accuracy: 0.0001)
    }

    func testStatusBasedArcColorToggleDisablesChromaticAccent() {
        var scene = OmniSceneState()
        scene.isCharging = true
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: scene).chromaticAccent, .chargingGreen)
        scene.usesStatusBasedArcColor = false
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: scene).chromaticAccent, .none,
            "关闭「根据状态改变圆弧颜色」后必须回到单色模板弧")
    }

    func testWiFiIconScaleChangesRenderedPixels() {
        #if canImport(AppKit)
        var base = OmniSceneState(primaryIconStyle: .classicRing)
        base.rssi = -55
        var larger = base
        larger.wifiIconScalePercent = 180
        let size = CGSize(width: 22, height: 22)
        let normal = OmniWidgetRenderer.renderAppKitLayers(size: size, scale: 2, scene: base).templateImage
        let scaled = OmniWidgetRenderer.renderAppKitLayers(size: size, scale: 2, scene: larger).templateImage
        XCTAssertNotEqual(normal.tiffRepresentation, scaled.tiffRepresentation,
            "Wi-Fi 图标大小必须真实改变绘制像素，而不只是写入 scene 字段")
        #endif
    }
    func testDockRenderKeyIncludesNewSettingsFields() {
        let base = OmniSceneState()
        let baseKey = OmniDockRenderKey(from: base)
        var variants: [OmniSceneState] = []

        var v1 = base
        v1.usesStatusBasedArcColor = false
        variants.append(v1)
        var v2 = base
        v2.wifiIconScalePercent = 140
        variants.append(v2)
        var v3 = base
        v3.bluetoothIconScalePercent = 160
        variants.append(v3)
        var v4 = base
        v4.prefersNetworkIssueOverBluetoothIcon = false
        variants.append(v4)

        for (index, variant) in variants.enumerated() {
            XCTAssertNotEqual(OmniDockRenderKey(from: variant), baseKey,
                "变体 #\(index) 只改了一个新增外观字段，Dock 渲染 Key 必须变化以触发重绘")
        }
    }

    // MARK: - 回归新增：无网/未知 RSSI 中心符号可见性与 Dock 判重扩展字段

    func testWiFiSlashAndUnknownRSSIRenderVisiblePixels() throws {
        #if canImport(AppKit)
        let disconnected = OmniSceneState(
            activeInterfaceType: .disconnected,
            wifiPowerOn: false,
            ssid: nil,
            rssi: nil,
            primaryIconStyle: .classicRing
        )
        let slash = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 22, height: 22),
            scale: 2.0,
            scene: disconnected
        )
        XCTAssertEqual(slash.plan.centerSymbolName, "wifi.slash")

        let unknownRSSI = OmniSceneState(
            activeInterfaceType: .wifi,
            wifiPowerOn: true,
            ssid: "OfficeWiFi",
            rssi: nil,
            primaryIconStyle: .classicRing
        )
        let weak = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 22, height: 22),
            scale: 2.0,
            scene: unknownRSSI
        )
        XCTAssertEqual(weak.plan.centerSymbolName, "wifi")

        func centerNonTransparentPixelCount(_ image: NSImage) -> Int? {
            guard let data = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: data) else {
                return nil
            }
            let minX = rep.pixelsWide / 4
            let maxX = (rep.pixelsWide * 3) / 4
            let minY = rep.pixelsHigh / 4
            let maxY = (rep.pixelsHigh * 3) / 4
            var count = 0
            for y in minY..<maxY {
                for x in minX..<maxX {
                    if let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.05 {
                        count += 1
                    }
                }
            }
            return count
        }

        guard let slashPixels = centerNonTransparentPixelCount(slash.templateImage),
              let weakPixels = centerNonTransparentPixelCount(weak.templateImage) else {
            throw XCTSkip("当前测试进程无法生成位图表示，跳过像素检查")
        }
        XCTAssertGreaterThan(slashPixels, 0, "wifi.slash 必须在中心区域绘出可见像素，不能留白")
        XCTAssertGreaterThan(weakPixels, 0, "未知 RSSI 下的弱信号扇形必须绘出可见像素")
        XCTAssertNotEqual(slash.templateImage.tiffRepresentation, weak.templateImage.tiffRepresentation)
        #endif
    }

    func testDockRenderKeyCoversExpandedAppearanceAndHardwareStates() {
        let base = OmniSceneState(
            batteryLevel: 0.75,
            isCharging: false,
            isPluggedIn: true,
            isLowPowerModeEnabled: false,
            isInternalBatteryPresent: true,
            activeInterfaceType: .wifi,
            wifiPowerOn: true,
            ssid: "Studio",
            rssi: -55,
            masterVolume: 0.5,
            ddcDisplays: [
                OmniDDCDisplayInfo(
                    id: 101,
                    name: "Studio Display",
                    brightness: 0.5,
                    volume: 0.4,
                    isMuted: false,
                    isControlSupported: true
                )
            ]
        )
        let baseKey = OmniDockRenderKey(from: base)

        var variants: [OmniSceneState] = []
        var v1 = base; v1.isPluggedIn = false; variants.append(v1)
        var v2 = base; v2.isLowPowerModeEnabled = true; variants.append(v2)
        var v3 = base; v3.isInternalBatteryPresent = false; variants.append(v3)
        var v4 = base; v4.outerRingSource = .airPods; variants.append(v4)
        var v5 = base; v5.slotMapping.outerRing = .systemLoad; variants.append(v5)
        var v6 = base; v6.slotMapping.baseIndicator = .externalDisplayBrightness; variants.append(v6)
        var v7 = base; v7.slotMapping.fallbackCenterFocal = .batteryPercentage; variants.append(v7)
        var v8 = base; v8.wifiPowerOn = false; variants.append(v8)
        var v9 = base; v9.rssi = -82; variants.append(v9)
        var v10 = base
        v10.ddcDisplays = [
            OmniDDCDisplayInfo(
                id: 101,
                name: "Studio Display",
                brightness: 0.85,
                volume: 0.4,
                isMuted: false,
                isControlSupported: true
            )
        ]
        variants.append(v10)
        var v11 = base
        v11.connectedPeripherals = [
            OmniPeripheralInfo(
                id: "pods-1",
                name: "AirPods Pro",
                kind: .airPods,
                isConnected: true,
                leftBudPercent: 80,
                rightBudPercent: 40
            )
        ]
        variants.append(v11)
        var v12 = base
        v12.slotMapping.outerRing = .cpuLoad
        v12.systemVitals.cpuUsagePercent = 72
        variants.append(v12)

        for (index, variant) in variants.enumerated() {
            XCTAssertNotEqual(
                OmniDockRenderKey(from: variant),
                baseKey,
                "变体 #\(index) 修改的硬件或布局字段必须使 DockRenderKey 失效"
            )
        }

        // 当外环选为 .cpuLoad 时，CPU 负载跨 5% 桶变动必须使 DockRenderKey 失效
        var cpuLow = base
        cpuLow.slotMapping.outerRing = .cpuLoad
        cpuLow.systemVitals.cpuUsagePercent = 12
        var cpuHigh = cpuLow
        cpuHigh.systemVitals.cpuUsagePercent = 78
        XCTAssertNotEqual(OmniDockRenderKey(from: cpuLow), OmniDockRenderKey(from: cpuHigh))

        // 高频易变字段绝不能触发 Dock Tile 重绘
        var volatile = base
        volatile.bytesInPerSec = 9_876_543
        volatile.awakeRemainingSeconds = 1234
        volatile.chargingAnimationPhase = 0.72
        XCTAssertEqual(OmniDockRenderKey(from: volatile), baseKey)
    }

    func testVitalsAndFocusMicCapsulesRenderVisiblePixels() throws {
        #if canImport(AppKit)
        func nonTransparentPixelCount(_ image: NSImage, redDominantOnly: Bool = false) -> Int? {
            guard let data = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: data) else {
                return nil
            }
            var count = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.08 else { continue }
                    if redDominantOnly {
                        if color.redComponent > 0.5 && color.greenComponent < 0.45 {
                            count += 1
                        }
                    } else {
                        count += 1
                    }
                }
            }
            return count
        }

        var vitalsScene = OmniSceneState()
        vitalsScene.systemVitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 86,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 11_000_000_000,
            cpuTemperatureCelsius: 68,
            diskTotalBytes: 512_000_000_000,
            diskAvailableBytes: 200_000_000_000,
            isSupported: true
        )
        let vitalsLayers = OmniWidgetRenderer.renderVitalsCapsuleLayers(
            size: CGSize(width: 22, height: 22),
            scene: vitalsScene
        )
        guard let vitalsPixels = nonTransparentPixelCount(vitalsLayers.templateImage) else {
            throw XCTSkip("当前测试进程无法生成位图表示，跳过胶囊像素检查")
        }
        XCTAssertGreaterThan(vitalsPixels, 0, "性能胶囊底层必须绘制可见像素")
        XCTAssertNotNil(vitalsLayers.chromaticImage, "高 CPU 负载应叠加彩色状态环")

        var mutedScene = OmniSceneState()
        mutedScene.isInputMuted = true
        mutedScene.isAwakeEngaged = true
        mutedScene.awakeRemainingSeconds = 900
        mutedScene.awakeTotalSeconds = 1800

        let focusLayers = OmniWidgetRenderer.renderFocusMicCapsuleLayers(
            size: CGSize(width: 22, height: 22),
            scene: mutedScene
        )
        guard let focusTemplatePixels = nonTransparentPixelCount(focusLayers.templateImage),
              let focusChrom = focusLayers.chromaticImage,
              let redPixels = nonTransparentPixelCount(focusChrom, redDominantOnly: true) else {
            throw XCTSkip("当前测试进程无法生成位图表示，跳过专注麦克风胶囊检查")
        }
        XCTAssertGreaterThan(focusTemplatePixels, 0)
        XCTAssertGreaterThan(redPixels, 0, "麦克风静音时必须在彩色叠层绘制红色 mic.slash 像素")
        #endif
    }

    func testStatusIconGeometryIsMirrorSymmetric() {
        let startDeg = OmniStatusIconGeometry.batteryStartAngle * 180.0 / .pi
        let sweepDeg = OmniStatusIconGeometry.batterySweepAngle * 180.0 / .pi
        let endDeg = (startDeg + sweepDeg) - 360.0
        XCTAssertEqual(startDeg + endDeg, 180.0, accuracy: 0.001, "OmniRing 连续上弧必须严格左右对称")

        let dotAngles = OmniStatusIconGeometry.volumeDotAnglesDegrees
        XCTAssertEqual(dotAngles.count, 4)
        for i in 0..<4 {
            XCTAssertEqual(dotAngles[i] + dotAngles[3 - i], 180.0, accuracy: 0.001)
            let leftDot = OmniStatusIconGeometry.volumeDots[i]
            let rightDot = OmniStatusIconGeometry.volumeDots[3 - i]
            XCTAssertEqual(leftDot.x + rightDot.x, OmniStatusIconGeometry.canvasWidth, accuracy: 0.01)
            XCTAssertEqual(leftDot.y, rightDot.y, accuracy: 0.01)
        }

        let arcStart = OmniStatusIconGeometry.volumeArcStartAngle
        let arcEnd = OmniStatusIconGeometry.volumeArcEndAngle
        XCTAssertEqual(arcStart + arcEnd, .pi, accuracy: 0.001, "底部指示弧必须严格以 90° 为镜像对称轴")
    }

    func testBentoRowPackerPairsHalfWidthAndExpandsLonelyTile() {
        let packed = OmniBentoRowPacker.pack([
            .awake, .battery, .volume, .network, .bluetooth, .vpn, .clipboard
        ])
        XCTAssertEqual(packed, [
            .pair(.awake, .battery),
            .full(.volume),
            .full(.network),
            .full(.bluetooth),
            .pair(.vpn, .clipboard)
        ])

        let lonelyTail = OmniBentoRowPacker.pack([.awake, .battery, .inputSource])
        XCTAssertEqual(lonelyTail, [
            .pair(.awake, .battery),
            .full(.inputSource)
        ])
    }

    func testAudioDetailsRouteIsDistinctFromInputSourceList() {
        XCTAssertNotEqual(OmniPanelRoute.audioDetails, OmniPanelRoute.inputSourceList)
        XCTAssertNotEqual(OmniPanelRoute.audioDetails.rawValue, OmniPanelRoute.inputSourceList.rawValue)
    }

    func testWideColumnSplitterSeparatesControlsAndTelemetryPreservingOrder() {
        let sections: [OmniPopupSection] = [
            .awake, .battery, .clipboard, .systemVitals, .volume, .network, .vpn, .bluetooth
        ]
        let split = OmniWideColumnSplitter.split(sections)
        XCTAssertEqual(split.left, [.awake, .clipboard, .volume, .bluetooth])
        XCTAssertEqual(split.right, [.battery, .systemVitals, .network, .vpn])
    }

    func testPanelSizePresetDimensionsAreOrdered() {
        XCTAssertLessThan(OmniPanelSizePreset.compact.designWidth, OmniPanelSizePreset.panoramic.designWidth)
        XCTAssertLessThan(OmniPanelSizePreset.panoramic.designWidth, OmniPanelSizePreset.wide.designWidth)
        XCTAssertEqual(OmniSceneState().panelSizePreset, .panoramic)
    }

    func testTopGapDefaultsAndPriorityMatrix() {
        // 默认开启顶部豁口状态显示，绝不在默认情况下留白
        let defaultScene = OmniSceneState()
        XCTAssertTrue(defaultScene.showsBatteryPercentageInTopGap)
        XCTAssertTrue(defaultScene.showsChargingBoltInTopGap)

        let defaultPrefs = OmniPreferencesStore.AppearancePreferences()
        XCTAssertTrue(defaultPrefs.showsBatteryPercentageInTopGap)
        XCTAssertTrue(defaultPrefs.showsChargingBoltInTopGap)

        // 1. 笔记本未插电源 -> 显示电池电量百分比
        let laptopOnBattery = OmniSceneState(
            batteryLevel: 0.76,
            isCharging: false,
            isPluggedIn: false,
            isInternalBatteryPresent: true
        )
        let onBatteryPlan = OmniWidgetRenderer.makeRenderPlan(scene: laptopOnBattery)
        XCTAssertEqual(onBatteryPlan.topGapPercentageText, "76")
        XCTAssertFalse(onBatteryPlan.showsTopChargingBolt)
        XCTAssertFalse(onBatteryPlan.showsTopPowerPlug)

        // 2. 插电充电中 -> 优先显示充电闪电，不显示百分比数字
        let charging = OmniSceneState(
            batteryLevel: 0.64,
            isCharging: true,
            isPluggedIn: true,
            isInternalBatteryPresent: true
        )
        let chargingPlan = OmniWidgetRenderer.makeRenderPlan(scene: charging)
        XCTAssertTrue(chargingPlan.showsTopChargingBolt)
        XCTAssertFalse(chargingPlan.showsTopPowerPlug)
        XCTAssertNil(chargingPlan.topGapPercentageText)

        // 3. 笔记本插电源未充电（如满电或限充暂停）-> 优先显示电源插头，不显示百分比数字
        let pluggedLaptopFull = OmniSceneState(
            batteryLevel: 1.0,
            isCharging: false,
            isPluggedIn: true,
            isInternalBatteryPresent: true
        )
        let pluggedLaptopPlan = OmniWidgetRenderer.makeRenderPlan(scene: pluggedLaptopFull)
        XCTAssertFalse(pluggedLaptopPlan.showsTopChargingBolt)
        XCTAssertTrue(pluggedLaptopPlan.showsTopPowerPlug)
        XCTAssertNil(pluggedLaptopPlan.topGapPercentageText)

        // 4. 台式 Mac（无内置电池，接电源）-> 显示电源插头，绝不伪造百分比
        let desktopMac = OmniSceneState(
            batteryLevel: 1.0,
            isCharging: false,
            isPluggedIn: true,
            isInternalBatteryPresent: false
        )
        let desktopPlan = OmniWidgetRenderer.makeRenderPlan(scene: desktopMac)
        XCTAssertFalse(desktopPlan.showsTopChargingBolt)
        XCTAssertTrue(desktopPlan.showsTopPowerPlug)
        XCTAssertNil(desktopPlan.topGapPercentageText)

        // 5. 关闭闪电/插头开关但保留电量百分比时，笔记本回退展示电量，台式 Mac 保持空槽
        var laptopNoBolt = pluggedLaptopFull
        laptopNoBolt.showsChargingBoltInTopGap = false
        let laptopFallbackPlan = OmniWidgetRenderer.makeRenderPlan(scene: laptopNoBolt)
        XCTAssertEqual(laptopFallbackPlan.topGapPercentageText, "100")
        XCTAssertFalse(laptopFallbackPlan.showsTopChargingBolt)
        XCTAssertFalse(laptopFallbackPlan.showsTopPowerPlug)

        var desktopNoBolt = desktopMac
        desktopNoBolt.showsChargingBoltInTopGap = false
        let desktopFallbackPlan = OmniWidgetRenderer.makeRenderPlan(scene: desktopNoBolt)
        XCTAssertNil(desktopFallbackPlan.topGapPercentageText)
        XCTAssertFalse(desktopFallbackPlan.showsTopChargingBolt)
        XCTAssertFalse(desktopFallbackPlan.showsTopPowerPlug)

        // 6. 双开关全关 -> 顶部豁口全清空
        var allOff = laptopOnBattery
        allOff.showsBatteryPercentageInTopGap = false
        allOff.showsChargingBoltInTopGap = false
        let offPlan = OmniWidgetRenderer.makeRenderPlan(scene: allOff)
        XCTAssertNil(offPlan.topGapPercentageText)
        XCTAssertFalse(offPlan.showsTopChargingBolt)
        XCTAssertFalse(offPlan.showsTopPowerPlug)
    }

    func testTopGapBoltAndPowerPlugGeometryAndRenderedPixels() throws {
        let boltBox = OmniStatusIconGeometry.batteryChargingBoltPath().boundingBoxOfPath
        XCTAssertGreaterThanOrEqual(boltBox.width, 22.0, "放大后的充电闪电宽度必须饱满清晰")
        XCTAssertGreaterThanOrEqual(boltBox.height, 27.0, "放大后的充电闪电高度必须饱满清晰")
        XCTAssertEqual(boltBox.midX, OmniStatusIconGeometry.artworkCenterX, accuracy: 1.0)
        XCTAssertGreaterThanOrEqual(boltBox.minX, 41.0)
        XCTAssertLessThanOrEqual(boltBox.maxX, 79.0)
        XCTAssertGreaterThanOrEqual(boltBox.minY, 1.0)
        XCTAssertLessThanOrEqual(boltBox.maxY, 33.0, "闪电不得向下碰撞中心 Wi-Fi 外弧")

        let plugBox = OmniStatusIconGeometry.batteryPowerPlugPath().boundingBoxOfPath
        XCTAssertGreaterThanOrEqual(plugBox.width, 32.0, "电源插头矢量路径应比旧 18×18 图标显著放大")
        XCTAssertGreaterThanOrEqual(plugBox.height, 20.0)
        XCTAssertEqual(plugBox.midX, OmniStatusIconGeometry.artworkCenterX, accuracy: 1.0)
        XCTAssertGreaterThanOrEqual(plugBox.minX, 41.0, "插头左侧线尾不得碰撞左外环圆帽")
        XCTAssertLessThanOrEqual(plugBox.maxX, 79.0, "插头右侧插脚不得碰撞右外环圆帽")
        XCTAssertGreaterThanOrEqual(plugBox.minY, 1.0)
        XCTAssertLessThanOrEqual(plugBox.maxY, 33.0, "插头不得向下碰撞中心 Wi-Fi 外弧")

        #if canImport(AppKit)
        // 用 120×120（与逻辑画布 1:1 对齐，至少 120px 宽）验证真实顶部豁口像素覆盖与双插脚间隙分明
        let size = CGSize(width: 120, height: 120)
        let boltScene = OmniSceneState(batteryLevel: 0.65, isCharging: true, isPluggedIn: true, primaryIconStyle: .classicRing)
        let plugScene = OmniSceneState(batteryLevel: 1.0, isCharging: false, isPluggedIn: true, primaryIconStyle: .classicRing)
        let unpluggedScene = OmniSceneState(batteryLevel: 0.72, isCharging: false, isPluggedIn: false, primaryIconStyle: .classicRing)
        var emptyScene = unpluggedScene
        emptyScene.showsBatteryPercentageInTopGap = false
        emptyScene.showsChargingBoltInTopGap = false

        let boltImage = OmniWidgetRenderer.renderAppKitLayers(size: size, scale: 2.0, scene: boltScene).templateImage
        let plugImage = OmniWidgetRenderer.renderAppKitLayers(size: size, scale: 2.0, scene: plugScene).templateImage
        let numberImage = OmniWidgetRenderer.renderAppKitLayers(size: size, scale: 2.0, scene: unpluggedScene).templateImage
        let emptyImage = OmniWidgetRenderer.renderAppKitLayers(size: size, scale: 2.0, scene: emptyScene).templateImage

        func bitmap(_ image: NSImage) -> NSBitmapImageRep? {
            guard let data = image.tiffRepresentation else { return nil }
            return NSBitmapImageRep(data: data)
        }

        func topGapOpaquePixelCount(_ rep: NSBitmapImageRep) -> Int {
            let minX = (rep.pixelsWide * 35) / 100
            let maxX = (rep.pixelsWide * 65) / 100
            let topRow = 0
            let bottomRow = max(1, (rep.pixelsHigh * 28) / 100)
            var count = 0
            for y in topRow..<bottomRow {
                for x in minX..<maxX {
                    if let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.1 {
                        count += 1
                    }
                }
            }
            return count
        }

        guard let boltRep = bitmap(boltImage),
              let plugRep = bitmap(plugImage),
              let numberRep = bitmap(numberImage),
              let emptyRep = bitmap(emptyImage) else {
            throw XCTSkip("当前测试进程无法生成位图表示，跳过顶部豁口像素检查")
        }

        let areaScale = (Double(plugRep.pixelsWide) / 120.0) * (Double(plugRep.pixelsHigh) / 120.0)
        let boltArea120 = Double(topGapOpaquePixelCount(boltRep)) / areaScale
        let plugArea120 = Double(topGapOpaquePixelCount(plugRep)) / areaScale
        let numberArea120 = Double(topGapOpaquePixelCount(numberRep)) / areaScale

        XCTAssertGreaterThan(boltArea120, 140, "放大后的充电闪电必须在顶部豁口渲染饱满像素")
        XCTAssertGreaterThan(plugArea120, 280, "放大后的电源插头必须在顶部豁口渲染饱满像素")
        XCTAssertGreaterThan(numberArea120, 140, "未插电电量百分比必须在顶部豁口渲染清晰像素")

        // 验证关闭双开关后顶部外环闭合连续，豁口下方区域留空
        let esx = Double(emptyRep.pixelsWide) / 120.0
        let esy = Double(emptyRep.pixelsHigh) / 120.0
        let closedRingApexAlpha = emptyRep.colorAt(x: Int(60.0 * esx), y: Int(9.5 * esy))?.alphaComponent ?? 0
        let belowClosedRingAlpha = emptyRep.colorAt(x: Int(60.0 * esx), y: Int(18.0 * esy))?.alphaComponent ?? 1
        XCTAssertGreaterThan(closedRingApexAlpha, 0.85, "关闭顶部豁口后顶部连续外弧必须闭合")
        XCTAssertLessThan(belowClosedRingAlpha, 0.05, "关闭顶部豁口后弧内上方应保持留白")

        // 验证插头各重叠拼合处绝不发生非零环绕抵消空洞，且右侧双插脚之间留白清晰
        let sx = Double(plugRep.pixelsWide) / 120.0
        let sy = Double(plugRep.pixelsHigh) / 120.0
        let cordOverlapAlpha = plugRep.colorAt(x: Int(50.0 * sx), y: Int(16.0 * sy))?.alphaComponent ?? 0
        let topProngOverlapAlpha = plugRep.colorAt(x: Int(66.8 * sx), y: Int(10.7 * sy))?.alphaComponent ?? 0
        let prongAirGapAlpha = plugRep.colorAt(x: Int(72.5 * sx), y: Int(16.0 * sy))?.alphaComponent ?? 1
        XCTAssertGreaterThan(cordOverlapAlpha, 0.9, "插头线尾与本体接缝处必须实心填充无空洞")
        XCTAssertGreaterThan(topProngOverlapAlpha, 0.9, "插头插脚与本体接缝处必须实心填充无空洞")
        XCTAssertLessThan(prongAirGapAlpha, 0.05, "插头上下双插脚之间必须保持清晰留白缝隙")

        XCTAssertNotEqual(boltImage.tiffRepresentation, plugImage.tiffRepresentation)
        XCTAssertNotEqual(plugImage.tiffRepresentation, numberImage.tiffRepresentation)
        #endif
    }

    func testSettingsWindowGeometryResolvesAndClamps() {
        let large = CGRect(x: 0, y: 40, width: 2560, height: 1360)
        XCTAssertEqual(
            OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: large),
            CGSize(width: 860, height: 720)
        )

        let compact = CGRect(x: 0, y: 40, width: 1280, height: 700)
        XCTAssertEqual(
            OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: compact),
            CGSize(width: 860, height: 652)
        )

        let shortLaptop = CGRect(x: 0, y: 60, width: 1280, height: 590)
        let shortResolved = OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: shortLaptop)
        XCTAssertEqual(shortResolved, CGSize(width: 860, height: 542))
        XCTAssertLessThanOrEqual(shortResolved.height, shortLaptop.height)

        let tiny = CGRect(x: 0, y: 0, width: 640, height: 500)
        let tinyResolved = OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: tiny)
        XCTAssertEqual(tinyResolved, CGSize(width: 592, height: 452))
        XCTAssertLessThanOrEqual(tinyResolved.width, tiny.width)
        XCTAssertLessThanOrEqual(tinyResolved.height, tiny.height)

        let tinyMin = OmniSettingsWindowGeometry.resolvedMinimumSize(screenVisibleFrame: tiny)
        XCTAssertLessThanOrEqual(tinyMin.width, tiny.width)
        XCTAssertLessThanOrEqual(tinyMin.height, tiny.height)

        XCTAssertEqual(
            OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: .zero),
            OmniSettingsWindowGeometry.defaultDesignSize
        )
        XCTAssertEqual(OmniSettingsWindowGeometry.titlebarSafeInset, 44.0)
    }

    func testDockEdgeDetectionAndAnchoredOrigin() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let bottomVisible = CGRect(x: 0, y: 74, width: 1512, height: 874)
        let leftVisible = CGRect(x: 72, y: 0, width: 1440, height: 948)
        let rightVisible = CGRect(x: 0, y: 0, width: 1440, height: 948)

        XCTAssertEqual(OmniPanelGeometryCalculator.detectDockEdge(screenFrame: screen, visibleFrame: bottomVisible), .bottom)
        XCTAssertEqual(OmniPanelGeometryCalculator.detectDockEdge(screenFrame: screen, visibleFrame: leftVisible), .left)
        XCTAssertEqual(OmniPanelGeometryCalculator.detectDockEdge(screenFrame: screen, visibleFrame: rightVisible), .right)

        let panelSize = CGSize(width: 500, height: 840)
        let bottomRightPointer = OmniPanelGeometryCalculator.dockAnchoredOrigin(
            panelSize: panelSize,
            screenFrame: screen,
            screenVisibleFrame: bottomVisible,
            pointerLocation: CGPoint(x: 1500, y: 30)
        )
        XCTAssertGreaterThanOrEqual(bottomRightPointer.x, bottomVisible.minX + 12)
        XCTAssertLessThanOrEqual(bottomRightPointer.x + panelSize.width, bottomVisible.maxX - 12)
        XCTAssertEqual(bottomRightPointer.y, bottomVisible.minY + 12)

        let leftOrigin = OmniPanelGeometryCalculator.dockAnchoredOrigin(
            panelSize: panelSize,
            screenFrame: screen,
            screenVisibleFrame: leftVisible,
            pointerLocation: CGPoint(x: 30, y: 500)
        )
        XCTAssertEqual(leftOrigin.x, leftVisible.minX + 12)
        XCTAssertGreaterThanOrEqual(leftOrigin.y, leftVisible.minY + 12)
        XCTAssertLessThanOrEqual(leftOrigin.y + panelSize.height, leftVisible.maxY - 12)

        let rightOrigin = OmniPanelGeometryCalculator.dockAnchoredOrigin(
            panelSize: panelSize,
            screenFrame: screen,
            screenVisibleFrame: rightVisible,
            pointerLocation: CGPoint(x: 1490, y: 40)
        )
        XCTAssertEqual(rightOrigin.x + panelSize.width, rightVisible.maxX - 12)
        XCTAssertGreaterThanOrEqual(rightOrigin.y, rightVisible.minY + 12)
    }

    func testSliderScrollCalculatorHorizontalSwipeAndDiscreteWheel() throws {
        // 垂直触控板滚动必须返回 nil，把滚屏事件完整交还给外层 ScrollView
        XCTAssertNil(
            OmniSliderScrollCalculator.adjustedValue(
                current: 0.5,
                range: 0.0...1.0,
                deltaX: 1.5,
                deltaY: 36.0,
                hasPreciseDeltas: true
            )
        )

        // 明确的触控板横向滑动平滑调节
        let swiped = try XCTUnwrap(
            OmniSliderScrollCalculator.adjustedValue(
                current: 0.5,
                range: 0.0...1.0,
                deltaX: 24.0,
                deltaY: 2.0,
                hasPreciseDeltas: true
            )
        )
        XCTAssertEqual(swiped, 0.6, accuracy: 0.0001)

        // 离散鼠标滚轮按百分比步长增减与反向
        let wheelUp = try XCTUnwrap(
            OmniSliderScrollCalculator.adjustedValue(
                current: 0.5,
                range: 0.0...1.0,
                deltaX: 0.0,
                deltaY: 1.0,
                hasPreciseDeltas: false,
                stepPercent: 10,
                inverted: false
            )
        )
        XCTAssertEqual(wheelUp, 0.6, accuracy: 0.0001)

        let wheelInverted = try XCTUnwrap(
            OmniSliderScrollCalculator.adjustedValue(
                current: 0.5,
                range: 0.0...1.0,
                deltaX: 0.0,
                deltaY: 1.0,
                hasPreciseDeltas: false,
                stepPercent: 10,
                inverted: true
            )
        )
        XCTAssertEqual(wheelInverted, 0.4, accuracy: 0.0001)
    }

    func testFocusMicCapsuleShowsActiveDotWhenMicInUse() throws {
        #if canImport(AppKit)
        var idleScene = OmniSceneState(isInputMuted: false, isMicrophoneInUse: false, isAwakeEngaged: false)
        let idleLayers = OmniWidgetRenderer.renderFocusMicCapsuleLayers(size: CGSize(width: 120, height: 120), scene: idleScene)
        XCTAssertNil(idleLayers.chromaticImage)

        idleScene.isMicrophoneInUse = true
        let activeLayers = OmniWidgetRenderer.renderFocusMicCapsuleLayers(size: CGSize(width: 120, height: 120), scene: idleScene)
        let chrom = try XCTUnwrap(activeLayers.chromaticImage)
        guard let data = chrom.tiffRepresentation, let rep = NSBitmapImageRep(data: data) else {
            throw XCTSkip("当前测试进程无法生成位图表示，跳过胶囊占用圆点检查")
        }
        let sx = Double(rep.pixelsWide) / 120.0
        let sy = Double(rep.pixelsHigh) / 120.0
        let dotColor = rep.colorAt(x: Int(104.0 * sx), y: Int(16.0 * sy))
        XCTAssertGreaterThan(dotColor?.alphaComponent ?? 0, 0.85, "麦克风占用时右上角必须绘制高亮圆点")
        XCTAssertGreaterThan(dotColor?.redComponent ?? 0, 0.7)
        #endif
    }

    func testSplitTopGapArcMapsLeftAndRightHalvesAcrossProgress() {
        let gapWidth = OmniStatusIconGeometry.batteryValueTopGapWidth
        let quarter = OmniStatusIconGeometry.splitTopGapProgressPath(progress: 0.25, topGapWidth: gapWidth)
        let half = OmniStatusIconGeometry.splitTopGapProgressPath(progress: 0.50, topGapWidth: gapWidth)
        let threeQuarters = OmniStatusIconGeometry.splitTopGapProgressPath(progress: 0.75, topGapWidth: gapWidth)
        let full = OmniStatusIconGeometry.splitTopGapProgressPath(progress: 1.00, topGapWidth: gapWidth)

        let quarterBox = quarter.boundingBoxOfPath
        let halfBox = half.boundingBoxOfPath
        let threeQBox = threeQuarters.boundingBoxOfPath
        let fullBox = full.boundingBoxOfPath

        // 任意电量下左右两侧从顶部豁口对称向下延伸，边界框中心严格居中于 artworkCenterX (60.0)
        XCTAssertEqual(quarterBox.midX, OmniStatusIconGeometry.artworkCenterX, accuracy: 0.25, "25% 分段弧必须左右镜像居中")
        XCTAssertEqual(halfBox.midX, OmniStatusIconGeometry.artworkCenterX, accuracy: 0.25, "50% 分段弧必须左右镜像居中")
        XCTAssertEqual(threeQBox.midX, OmniStatusIconGeometry.artworkCenterX, accuracy: 0.25, "75% 分段弧必须左右镜像居中")
        XCTAssertEqual(fullBox.midX, OmniStatusIconGeometry.artworkCenterX, accuracy: 0.25, "100% 分段弧必须左右镜像居中")

        // 随电量增加，左右弧从弧段中点向顶底两端同步对称扩展（height 单调递增）
        XCTAssertLessThan(quarterBox.height, halfBox.height)
        XCTAssertLessThan(halfBox.height, threeQBox.height)
        XCTAssertLessThan(threeQBox.height, fullBox.height)

        // 顶部中心豁口 (x=60, y=9.5) 上严禁出现连线穿过
        let centerApexProbe = CGPoint(x: OmniStatusIconGeometry.artworkCenterX, y: OmniStatusIconGeometry.batteryCenter.y - OmniStatusIconGeometry.batteryRadius)
        let stroked = full.copy(strokingWithWidth: 4.0, lineCap: .round, lineJoin: .round, miterLimit: 2.0)
        XCTAssertFalse(stroked.contains(centerApexProbe), "分段顶部豁口进度绝不能跨豁口连线")
    }

    func testClassicRingIsStrictlyHorizontallySymmetricAtPartialBattery() throws {
        #if canImport(AppKit)
        let canvasSize = CGSize(width: 120, height: 120)

        // 1. 带顶部电源插头豁口 + 75% 非满电 + 蓝牙蓝圆点
        var pluggedScene = OmniSceneState(
            batteryLevel: 0.75,
            isCharging: false,
            isPluggedIn: true,
            masterVolume: 0.50,
            isBluetoothAudioOutputActive: true,
            usesStatusBasedArcColor: false,
            primaryIconStyle: .classicRing
        )
        pluggedScene.volumeIndicatorStyle = .dots
        let pluggedLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: pluggedScene)
        let pluggedTiff = try XCTUnwrap(pluggedLayers.templateImage.tiffRepresentation)
        let pluggedRep = try XCTUnwrap(NSBitmapImageRep(data: pluggedTiff))
        let sx = CGFloat(pluggedRep.pixelsWide) / 120.0
        let sy = CGFloat(pluggedRep.pixelsHigh) / 120.0

        // 外环顶翼与左右侧中点 (50.5 radius around 60,60): y=23.0 时 x=25.6 / 94.4；y=60 时 x=9.5 / 110.5；y=88.9 (145°/35°) 时 x=18.6 / 101.4
        let topLeftWing = pluggedRep.colorAt(x: Int(25.6 * sx), y: Int(23.0 * sy))?.alphaComponent ?? 0
        let topRightWing = pluggedRep.colorAt(x: Int(94.4 * sx), y: Int(23.0 * sy))?.alphaComponent ?? 0
        let midLeftSide = pluggedRep.colorAt(x: Int(9.5 * sx), y: Int(60.0 * sy))?.alphaComponent ?? 0
        let midRightSide = pluggedRep.colorAt(x: Int(110.5 * sx), y: Int(60.0 * sy))?.alphaComponent ?? 0
        let tailLeftAlpha = pluggedRep.colorAt(x: Int(18.6 * sx), y: Int(88.9 * sy))?.alphaComponent ?? 0
        let tailRightAlpha = pluggedRep.colorAt(x: Int(101.4 * sx), y: Int(88.9 * sy))?.alphaComponent ?? 0

        XCTAssertEqual(topLeftWing, topRightWing, accuracy: 0.02, "经典微环 75% 电量时左右顶翼必须严格对称")
        XCTAssertGreaterThan(midLeftSide, 0.8, "经典微环 75% 电量时左弧中段应高亮")
        XCTAssertGreaterThan(midRightSide, 0.8, "经典微环 75% 电量时右弧中段应高亮")
        XCTAssertEqual(midLeftSide, midRightSide, accuracy: 0.02, "经典微环 75% 电量时左右弧中段必须严格对称")
        XCTAssertEqual(tailLeftAlpha, tailRightAlpha, accuracy: 0.02, "经典微环 75% 电量时左右弧尾底槽透明度必须严格镜像对称")

        // 围绕左弧中点 (192°) 上下等距对称点（228° 与 156°）透明度严格相等，验证单弧从中心向两端同步扩张
        let upperRad: CGFloat = 228.0 * .pi / 180.0
        let lowerRad: CGFloat = 156.0 * .pi / 180.0
        let leftArcUpperAlpha = pluggedRep.colorAt(
            x: Int((60.0 + 50.5 * cos(upperRad)) * sx),
            y: Int((60.0 + 50.5 * sin(upperRad)) * sy)
        )?.alphaComponent ?? 0
        let leftArcLowerAlpha = pluggedRep.colorAt(
            x: Int((60.0 + 50.5 * cos(lowerRad)) * sx),
            y: Int((60.0 + 50.5 * sin(lowerRad)) * sy)
        )?.alphaComponent ?? 0
        XCTAssertEqual(leftArcUpperAlpha, leftArcLowerAlpha, accuracy: 0.02, "经典微环单侧弧上下等距对称点透明度必须严格一致")

        // 蓝牙蓝圆点激活时，Template 层已点亮圆点（左侧 2 颗）不应再叠画灰底，而应在 Chromatic 层纯粹上色
        let dot0Pos = OmniStatusIconGeometry.volumeDots[0]
        let dot0TemplateAlpha = pluggedRep.colorAt(x: Int(dot0Pos.x * sx), y: Int(dot0Pos.y * sy))?.alphaComponent ?? 1
        XCTAssertEqual(dot0TemplateAlpha, 0.0, accuracy: 0.01, "蓝牙蓝激活圆点在 Template 层不得叠加灰底重影")
        let chromTiff = try XCTUnwrap(pluggedLayers.chromaticImage?.tiffRepresentation)
        let chromRep = try XCTUnwrap(NSBitmapImageRep(data: chromTiff))
        let dot0ChromAlpha = chromRep.colorAt(x: Int(dot0Pos.x * sx), y: Int(dot0Pos.y * sy))?.alphaComponent ?? 0
        XCTAssertGreaterThan(dot0ChromAlpha, 0.8, "蓝牙蓝激活圆点必须在 Chromatic 层清晰点亮")

        // 2. 无顶部豁口 + 75% 非满电：同样严格水平镜像对称
        var openTopScene = pluggedScene
        openTopScene.isPluggedIn = false
        openTopScene.showsBatteryPercentageInTopGap = false
        openTopScene.showsChargingBoltInTopGap = false
        let openTopLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: openTopScene)
        let openTopTiff = try XCTUnwrap(openTopLayers.templateImage.tiffRepresentation)
        let openTopRep = try XCTUnwrap(NSBitmapImageRep(data: openTopTiff))
        let osx = CGFloat(openTopRep.pixelsWide) / 120.0
        let osy = CGFloat(openTopRep.pixelsHigh) / 120.0

        let apexAlpha = openTopRep.colorAt(x: Int(60.0 * osx), y: Int(9.5 * osy))?.alphaComponent ?? 0
        let openLeftMid = openTopRep.colorAt(x: Int(9.5 * osx), y: Int(60.0 * osy))?.alphaComponent ?? 0
        let openRightMid = openTopRep.colorAt(x: Int(110.5 * osx), y: Int(60.0 * osy))?.alphaComponent ?? 0
        let openLeftTail = openTopRep.colorAt(x: Int(18.6 * osx), y: Int(88.9 * osy))?.alphaComponent ?? 0
        let openRightTail = openTopRep.colorAt(x: Int(101.4 * osx), y: Int(88.9 * osy))?.alphaComponent ?? 0

        XCTAssertGreaterThan(apexAlpha, 0.8, "无顶部豁口 75% 电量时外环正顶点应保持连贯高亮")
        XCTAssertEqual(openLeftMid, openRightMid, accuracy: 0.02, "无顶部豁口时左右侧弧必须严格对称")
        XCTAssertEqual(openLeftTail, openRightTail, accuracy: 0.02, "无顶部豁口时左右弧尾底槽必须严格对称")
        #endif
    }

    func testExpandedOuterAndBaseMetricsWithDesktopAvailability() {
        var vitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 60,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 12_000_000_000,
            gpuUsagePercent: 45,
            cpuTemperatureCelsius: 65,
            isSupported: true
        )
        vitals.isSupported = true

        // 台式机无内置电池时，内存/GPU/热负载外环不应退化为固定 1.0 满环
        var memScene = OmniSceneState(
            isInternalBatteryPresent: false,
            slotMapping: OmniSlotMapping(outerRing: .memoryUsage, baseIndicator: .cpuLoad),
            systemVitals: vitals
        )
        let memPlan = OmniWidgetRenderer.makeRenderPlan(scene: memScene)
        XCTAssertEqual(memPlan.outerRingProgress, 0.75, accuracy: 0.001)
        XCTAssertTrue(memPlan.showsBaseIndicator)
        XCTAssertEqual(memPlan.baseIndicatorFraction, 0.60, accuracy: 0.001)

        memScene.slotMapping.outerRing = .gpuLoad
        memScene.slotMapping.baseIndicator = .memoryUsage
        let gpuPlan = OmniWidgetRenderer.makeRenderPlan(scene: memScene)
        XCTAssertEqual(gpuPlan.outerRingProgress, 0.45, accuracy: 0.001)
        XCTAssertEqual(gpuPlan.baseIndicatorFraction, 0.75, accuracy: 0.001)

        memScene.slotMapping.outerRing = .thermalLoad
        memScene.slotMapping.baseIndicator = .wifiSignal
        memScene.activeInterfaceType = .wifi
        memScene.wifiPowerOn = true
        memScene.rssi = -60
        let thermalWifiPlan = OmniWidgetRenderer.makeRenderPlan(scene: memScene)
        XCTAssertEqual(thermalWifiPlan.outerRingProgress, 0.50, accuracy: 0.001, "65°C 应处于 35°C~95°C 线性中点 0.5")
        XCTAssertEqual(thermalWifiPlan.baseIndicatorFraction, 0.75, accuracy: 0.001)

        // 底部 .hidden 不绘制底槽且不触发蓝牙底槽染色
        var hiddenBaseScene = OmniSceneState(
            isBluetoothAudioOutputActive: true,
            slotMapping: OmniSlotMapping(baseIndicator: .hidden),
            bluetoothVolumeTintMode: .accentTheme
        )
        hiddenBaseScene.isMuted = false
        let hiddenPlan = OmniWidgetRenderer.makeRenderPlan(scene: hiddenBaseScene)
        XCTAssertFalse(hiddenPlan.showsBaseIndicator)
        XCTAssertFalse(hiddenPlan.usesBluetoothVolumeBlueTint)
    }

    private func centerAlphaBounds(in image: NSImage) -> (pixelCount: Int, widthSpan: Int) {
        let width = 64
        let height = 64
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return (0, 0)
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var count = 0
        var minX = width
        var maxX = -1
        for y in 20..<44 {
            for x in 20..<44 {
                let alpha = buffer[(y * width + x) * 4 + 3]
                if alpha > 24 {
                    count += 1
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                }
            }
        }
        let span = maxX >= minX ? (maxX - minX + 1) : 0
        return (count, span)
    }

    func testIconPreviewScenariosAndVectorGlyphParity() {
        let desktopBase = OmniSceneState(isPluggedIn: true, isInternalBatteryPresent: false, primaryIconStyle: .classicRing)

        let btScene = OmniIconPreviewScenario.bluetoothAudio.simulatedScene(base: desktopBase)
        let btPlan = OmniWidgetRenderer.makeRenderPlan(scene: btScene)
        XCTAssertEqual(btScene.bluetoothTakeoverGlyph, .bluetooth)
        XCTAssertEqual(btPlan.centerSymbolName, "omni.bluetooth")
        let btLayers = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 24, height: 24),
            scale: 2,
            scene: btScene
        )
        XCTAssertGreaterThan(centerAlphaBounds(in: btLayers.templateImage).pixelCount, 12)

        let normalScene = OmniIconPreviewScenario.normal.simulatedScene(base: desktopBase)
        let disconnectedScene = OmniIconPreviewScenario.wifiDisconnected.simulatedScene(base: desktopBase)
        let normalLayers = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 24, height: 24),
            scale: 2,
            scene: normalScene
        )
        let disconnectedLayers = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 24, height: 24),
            scale: 2,
            scene: disconnectedScene
        )
        let normalBounds = centerAlphaBounds(in: normalLayers.templateImage)
        let disconnectedBounds = centerAlphaBounds(in: disconnectedLayers.templateImage)
        XCTAssertGreaterThan(normalBounds.widthSpan, 0)
        XCTAssertLessThanOrEqual(abs(disconnectedBounds.widthSpan - normalBounds.widthSpan), 4)

        let splitScene = OmniIconPreviewScenario.airPodsSplit.simulatedScene(base: desktopBase)
        let splitPlan = OmniWidgetRenderer.makeRenderPlan(scene: splitScene)
        XCTAssertFalse(splitPlan.showsTopPowerPlug)
        XCTAssertFalse(splitPlan.showsTopChargingBolt)
        XCTAssertTrue(splitPlan.usesSplitBudChromaticColors)
        XCTAssertTrue(splitPlan.requiresChromaticOverlay)

        let highLoadScene = OmniIconPreviewScenario.highLoad.simulatedScene(base: desktopBase)
        let highLoadPlan = OmniWidgetRenderer.makeRenderPlan(scene: highLoadScene)
        XCTAssertEqual(highLoadScene.slotMapping.outerRing, .cpuLoad)
        XCTAssertFalse(highLoadPlan.showsTopPowerPlug)
        XCTAssertEqual(highLoadPlan.chromaticAccent, .lowBatteryRed)
        XCTAssertEqual(highLoadPlan.topGapPercentageText, "86")
    }

    func testBluetoothTakeoverGlyphAndVolumeTintModes() {
        var scene = OmniSceneState(
            currentOutputDeviceName: "Custom Headphone",
            isBluetoothAudioOutputActive: true,
            usesBluetoothAudioIconTakeover: true,
            bluetoothTakeoverGlyph: .speaker,
            primaryIconStyle: .classicRing
        )
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: scene).centerSymbolName, "hifispeaker.fill")

        scene.bluetoothTakeoverGlyph = .inEar
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: scene).centerSymbolName, "airpodspro")

        scene.bluetoothTakeoverGlyph = .overEar
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: scene).centerSymbolName, "headphones")

        scene.bluetoothTakeoverGlyph = .bluetooth
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: scene).centerSymbolName, "omni.bluetooth")
        let bluetoothLayers = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 24, height: 24),
            scale: 2,
            scene: scene
        )
        XCTAssertGreaterThan(centerAlphaBounds(in: bluetoothLayers.templateImage).pixelCount, 12)

        scene.bluetoothVolumeTintMode = .accentTheme
        scene.accentTheme = .pine
        let accentPlan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertTrue(accentPlan.usesBluetoothVolumeBlueTint)
        XCTAssertEqual(accentPlan.bluetoothVolumeTintMode, .accentTheme)
        XCTAssertEqual(accentPlan.accentTheme, .pine)

        scene.bluetoothVolumeTintMode = .monochrome
        let monoPlan = OmniWidgetRenderer.makeRenderPlan(scene: scene)
        XCTAssertFalse(monoPlan.usesBluetoothVolumeBlueTint)
    }

    func testDockRenderKeyTracksTierTwoFields() {
        let vitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 20,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 4_000_000_000,
            gpuUsagePercent: 10,
            cpuTemperatureCelsius: 40,
            isSupported: true
        )
        let base = OmniSceneState(
            slotMapping: OmniSlotMapping(outerRing: .memoryUsage),
            usesSplitArcForTopGap: false,
            systemVitals: vitals,
            bluetoothVolumeTintMode: .systemBlue,
            bluetoothTakeoverGlyph: .auto
        )
        let baseKey = OmniDockRenderKey(from: base)

        var highMem = base
        highMem.systemVitals.memoryUsedBytes = 14_000_000_000
        XCTAssertNotEqual(OmniDockRenderKey(from: highMem), baseKey)

        var splitTop = base
        splitTop.usesSplitArcForTopGap = true
        XCTAssertNotEqual(OmniDockRenderKey(from: splitTop), baseKey)

        var tintMode = base
        tintMode.bluetoothVolumeTintMode = .accentTheme
        XCTAssertNotEqual(OmniDockRenderKey(from: tintMode), baseKey)

        var glyph = base
        glyph.bluetoothTakeoverGlyph = .speaker
        XCTAssertNotEqual(OmniDockRenderKey(from: glyph), baseKey)
    }

    func testStatusBarStripLayoutTightSpacingAndHitTesting() {
        XCTAssertEqual(OmniCapsuleSpacingPreset.ultraCompact.gapPt, 0.5)
        XCTAssertEqual(OmniCapsuleSpacingPreset.compact.gapPt, 1.0)
        XCTAssertEqual(OmniCapsuleSpacingPreset.comfortable.gapPt, 3.0)
        XCTAssertEqual(OmniCapsuleSpacingPreset.ultraCompact.horizontalInsetPt, 0.0)
        XCTAssertEqual(OmniCapsuleSpacingPreset.compact.horizontalInsetPt, 0.0)
        XCTAssertEqual(OmniCapsuleSpacingPreset.comfortable.horizontalInsetPt, 1.0)

        let defaultScene = OmniSceneState()
        XCTAssertFalse(defaultScene.showsClipboardCapsule)
        XCTAssertEqual(defaultScene.capsuleSpacingPreset, .compact)

        let singlePrimaryLayout = OmniStatusBarStripLayout.compute(
            activeCapsules: [.primary],
            iconSizePt: 24,
            barHeight: 24,
            spacing: defaultScene.capsuleSpacingPreset
        )
        XCTAssertEqual(singlePrimaryLayout.totalWidth, 22.0, accuracy: 0.001)

        let defaultLayout = OmniStatusBarStripLayout.compute(
            activeCapsules: [.clipboard, .primary],
            iconSizePt: 22,
            barHeight: 22,
            spacing: defaultScene.capsuleSpacingPreset
        )
        XCTAssertEqual(defaultLayout.slots.map(\.kind), [.clipboard, .primary])
        XCTAssertEqual(defaultLayout.totalWidth, 39.0, accuracy: 0.001)
        XCTAssertEqual(defaultLayout.hitTest(pointX: 9), .clipboard)
        XCTAssertEqual(defaultLayout.hitTest(pointX: 18), .clipboard)
        XCTAssertEqual(defaultLayout.hitTest(pointX: 28), .primary)

        let allFourLayout = OmniStatusBarStripLayout.compute(
            activeCapsules: [.clipboard, .focusMic, .vitals, .primary],
            iconSizePt: 22,
            barHeight: 22,
            spacing: .ultraCompact
        )
        XCTAssertEqual(allFourLayout.slots.map(\.kind), [.clipboard, .focusMic, .vitals, .primary])
        XCTAssertEqual(allFourLayout.totalWidth, 79.5, accuracy: 0.001)
        XCTAssertEqual(allFourLayout.hitTest(pointX: 2), .clipboard)
        XCTAssertEqual(allFourLayout.hitTest(pointX: 24), .focusMic)
        XCTAssertEqual(allFourLayout.hitTest(pointX: 46), .vitals)
        XCTAssertEqual(allFourLayout.hitTest(pointX: 70), .primary)

        // 剪贴板胶囊槽宽应裁除左右多余白边、比 24pt 更紧凑且垂直与主体外框完整无裁切
        let clipboardSlotW = OmniStatusBarStripLayout.slotWidth(for: .clipboard, iconSizePt: 24.0)
        let primarySlotW = OmniStatusBarStripLayout.slotWidth(for: .primary, iconSizePt: 24.0)
        XCTAssertEqual(clipboardSlotW, 19.0, accuracy: 0.001)
        XCTAssertEqual(primarySlotW, 22.0, accuracy: 0.001)

        #if canImport(AppKit)
        let activeLayers = OmniWidgetRenderer.renderClipboardCapsuleLayers(
            size: CGSize(width: clipboardSlotW, height: 24),
            scene: defaultScene,
            isPaused: false
        )
        XCTAssertTrue(activeLayers.templateImage.isTemplate)
        XCTAssertNil(activeLayers.chromaticImage)
        if let clipTiff = activeLayers.templateImage.tiffRepresentation,
           let clipRep = NSBitmapImageRep(data: clipTiff) {
            var topHit = false
            var bottomHit = false
            for x in 0..<clipRep.pixelsWide {
                if (clipRep.colorAt(x: x, y: max(0, Int(Double(clipRep.pixelsHigh) * 0.14)))?.alphaComponent ?? 0) > 0.4 {
                    topHit = true
                }
                if (clipRep.colorAt(x: x, y: min(clipRep.pixelsHigh - 1, Int(Double(clipRep.pixelsHigh) * 0.90)))?.alphaComponent ?? 0) > 0.4 {
                    bottomHit = true
                }
            }
            XCTAssertTrue(topHit && bottomHit, "紧凑横向宽度下的剪贴板图标顶部板夹与底部外框应饱满完整且无上下裁切")
        }

        let pausedLayers = OmniWidgetRenderer.renderClipboardCapsuleLayers(
            size: CGSize(width: 18, height: 22),
            scene: defaultScene,
            isPaused: true
        )
        XCTAssertNotNil(pausedLayers.chromaticImage)

        let composed = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
            layout: allFourLayout,
            iconPt: 22,
            scale: 2.0,
            scene: defaultScene,
            isClipboardPaused: true
        )
        XCTAssertTrue(composed.templateImage.isTemplate)
        XCTAssertEqual(composed.templateImage.size.width, allFourLayout.totalWidth, accuracy: 0.5)
        XCTAssertNotNil(composed.chromaticImage)
        #endif
    }

    // MARK: - Dock 主题色联动、多胶囊扩充与 FPS/偏好持久化验证

    func testDockAccentPaletteAndThemeSyncRendersDistinctTiles() {
        let darkColors = [OmniAccentTheme.pine, .teal, .cobalt, .amber, .mono].map {
            OmniDockAccentPalette.rgba(for: $0, darkBase: true)
        }
        let lightColors = [OmniAccentTheme.pine, .teal, .cobalt, .amber, .mono].map {
            OmniDockAccentPalette.rgba(for: $0, darkBase: false)
        }
        for i in 0..<darkColors.count {
            for j in (i + 1)..<darkColors.count {
                let dA = darkColors[i], dB = darkColors[j]
                XCTAssertTrue(
                    abs(dA.red - dB.red) > 0.01 || abs(dA.green - dB.green) > 0.01 || abs(dA.blue - dB.blue) > 0.01,
                    "深色底座主题调色盘第 \(i) 与 \(j) 项必须可区分"
                )
                let lA = lightColors[i], lB = lightColors[j]
                XCTAssertTrue(
                    abs(lA.red - lB.red) > 0.01 || abs(lA.green - lB.green) > 0.01 || abs(lA.blue - lB.blue) > 0.01,
                    "浅色底座主题调色盘第 \(i) 与 \(j) 项必须可区分"
                )
            }
        }

        var pineScene = OmniSceneState(
            batteryLevel: 0.78,
            isCharging: false,
            isPluggedIn: false,
            isAwakeEngaged: false
        )
        pineScene.lowBatteryRedThresholdPercent = 20
        pineScene.dockBackgroundStyle = .dark
        pineScene.accentTheme = .pine
        var cobaltScene = pineScene
        cobaltScene.accentTheme = .cobalt

        XCTAssertNotEqual(
            OmniDockRenderKey(from: pineScene),
            OmniDockRenderKey(from: cobaltScene),
            "切换 accentTheme 必须失效 Dock 缓存键"
        )

        #if canImport(AppKit)
        pineScene.dockBackgroundStyle = .dark
        cobaltScene.dockBackgroundStyle = .dark
        let pineDock = OmniWidgetRenderer.renderDockIcon(scene: pineScene, pixelSize: 128)
        let cobaltDock = OmniWidgetRenderer.renderDockIcon(scene: cobaltScene, pixelSize: 128)
        guard let pineTiff = pineDock.tiffRepresentation,
              let cobaltTiff = cobaltDock.tiffRepresentation else {
            XCTFail("Dock 主题色瓷贴应能生成有效 TIFF 位图")
            return
        }
        XCTAssertFalse(pineTiff.isEmpty)
        XCTAssertNotEqual(pineTiff, cobaltTiff, "正常非告警态下不同强调主题必须渲染出可区分的 Dock 图标")
        #endif
    }

    func testMultiCapsuleVariableWidthStripLayoutAndHitTest() {
        var scene = OmniSceneState()
        XCTAssertEqual(scene.activeMenuBarCapsules, [.primary])
        XCTAssertFalse(scene.requiresContinuousVitalsCapsules)

        scene.setCapsuleEnabled(.cpu, true)
        scene.setCapsuleEnabled(.network, true)
        scene.setCapsuleEnabled(.fps, true)
        scene.setCapsuleEnabled(.power, true)

        XCTAssertTrue(scene.requiresContinuousVitalsCapsules)
        XCTAssertEqual(scene.activeMenuBarCapsules, [.cpu, .network, .fps, .power, .primary])

        let layout = OmniStatusBarStripLayout.compute(
            activeCapsules: scene.activeMenuBarCapsules,
            iconSizePt: 22.0,
            spacing: .compact
        )
        guard let netSlot = layout.slot(for: .network),
              let cpuSlot = layout.slot(for: .cpu),
              let primarySlot = layout.slot(for: .primary) else {
            XCTFail("应包含 network / cpu / primary 三个槽位")
            return
        }
        XCTAssertGreaterThanOrEqual(netSlot.frame.width, 30.0)
        XCTAssertGreaterThanOrEqual(cpuSlot.frame.width, 23.0)
        XCTAssertGreaterThan(netSlot.frame.width, cpuSlot.frame.width)
        XCTAssertGreaterThan(cpuSlot.frame.width, primarySlot.frame.width)
        XCTAssertEqual(primarySlot.frame.width, 20.0, accuracy: 0.1)

        for slot in layout.slots {
            XCTAssertEqual(layout.hitTest(pointX: slot.frame.midX), slot.kind)
        }

        #if canImport(AppKit)
        scene.systemVitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 42.0,
            displayFPS: nil,
            isDisplayFPSSupported: false,
            isSupported: true
        )
        let composed = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
            layout: layout,
            iconPt: 22.0,
            scale: 2.0,
            scene: scene
        )
        XCTAssertTrue(composed.templateImage.isTemplate)
        XCTAssertEqual(composed.templateImage.size.width, layout.totalWidth, accuracy: 0.5)

        for kind in [OmniMenuBarCapsuleKind.cpu, .network, .fps, .power] {
            let slotWidth = OmniStatusBarStripLayout.slotWidth(for: kind, iconSizePt: 22.0)
            let layers = OmniWidgetRenderer.renderLabeledMetricCapsuleLayers(
                kind: kind,
                size: CGSize(width: slotWidth, height: 22.0),
                scene: scene
            )
            XCTAssertTrue(layers.templateImage.isTemplate)
            XCTAssertFalse(layers.templateImage.representations.isEmpty)
        }

        var fpsReadyScene = scene
        fpsReadyScene.systemVitals.displayFPS = 60.0
        fpsReadyScene.systemVitals.isDisplayFPSSupported = true
        let fpsLayers = OmniWidgetRenderer.renderLabeledMetricCapsuleLayers(
            kind: .fps,
            size: CGSize(width: OmniStatusBarStripLayout.slotWidth(for: .fps, iconSizePt: 22.0), height: 22.0),
            scene: fpsReadyScene
        )
        XCTAssertTrue(fpsLayers.templateImage.isTemplate)
        XCTAssertFalse(fpsLayers.templateImage.representations.isEmpty)
        #endif
    }

    func testCompactMenuBarThroughputFormatting() {
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(0), "0K")
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(512), "1K")
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(1024), "1K")
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(15_360), "15K")
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(2_500_000), "2.4M")
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(12_800_000), "12M")
        XCTAssertEqual(OmniWidgetRenderer.compactMenuBarThroughput(1_500_000_000), "1.4G")
    }

    func testNewMultiCapsulePreferencesDefaultOffAndRoundTrip() throws {
        let basePrefs = OmniPreferencesStore.Preferences()
        let baseData = try JSONEncoder().encode(basePrefs)
        var rawJSON = try XCTUnwrap(try JSONSerialization.jsonObject(with: baseData) as? [String: Any])
        var appearanceJSON = try XCTUnwrap(rawJSON["appearance"] as? [String: Any])
        for key in [
            "showsCPUCapsule", "showsGPUCapsule", "showsMemoryCapsule", "showsNetworkCapsule",
            "showsTemperatureCapsule", "showsFPSCapsule", "showsDiskCapsule", "showsPowerCapsule"
        ] {
            appearanceJSON.removeValue(forKey: key)
        }
        rawJSON["appearance"] = appearanceJSON
        let legacyData = try JSONSerialization.data(withJSONObject: rawJSON)
        let decodedLegacy = try JSONDecoder().decode(
            OmniPreferencesStore.Preferences.self,
            from: legacyData
        )
        let a = decodedLegacy.appearance
        XCTAssertFalse(a.showsCPUCapsule)
        XCTAssertFalse(a.showsGPUCapsule)
        XCTAssertFalse(a.showsMemoryCapsule)
        XCTAssertFalse(a.showsNetworkCapsule)
        XCTAssertFalse(a.showsTemperatureCapsule)
        XCTAssertFalse(a.showsFPSCapsule)
        XCTAssertFalse(a.showsDiskCapsule)
        XCTAssertFalse(a.showsPowerCapsule)

        let custom = OmniPreferencesStore.AppearancePreferences(
            showsCPUCapsule: true,
            showsGPUCapsule: false,
            showsMemoryCapsule: true,
            showsNetworkCapsule: true,
            showsTemperatureCapsule: false,
            showsFPSCapsule: true,
            showsDiskCapsule: false,
            showsPowerCapsule: true
        )
        let encoded = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: encoded)
        XCTAssertEqual(decoded, custom)

        var targetScene = OmniSceneState()
        custom.apply(to: &targetScene)
        XCTAssertTrue(targetScene.showsCPUCapsule)
        XCTAssertFalse(targetScene.showsGPUCapsule)
        XCTAssertTrue(targetScene.showsMemoryCapsule)
        XCTAssertTrue(targetScene.showsNetworkCapsule)
        XCTAssertFalse(targetScene.showsTemperatureCapsule)
        XCTAssertTrue(targetScene.showsFPSCapsule)
        XCTAssertFalse(targetScene.showsDiskCapsule)
        XCTAssertTrue(targetScene.showsPowerCapsule)

        let rebuilt = OmniPreferencesStore.AppearancePreferences(scene: targetScene)
        XCTAssertEqual(rebuilt.showsCPUCapsule, custom.showsCPUCapsule)
        XCTAssertEqual(rebuilt.showsGPUCapsule, custom.showsGPUCapsule)
        XCTAssertEqual(rebuilt.showsMemoryCapsule, custom.showsMemoryCapsule)
        XCTAssertEqual(rebuilt.showsNetworkCapsule, custom.showsNetworkCapsule)
        XCTAssertEqual(rebuilt.showsTemperatureCapsule, custom.showsTemperatureCapsule)
        XCTAssertEqual(rebuilt.showsFPSCapsule, custom.showsFPSCapsule)
        XCTAssertEqual(rebuilt.showsDiskCapsule, custom.showsDiskCapsule)
        XCTAssertEqual(rebuilt.showsPowerCapsule, custom.showsPowerCapsule)
    }

    func testMenuBarCapsuleOrderAndNotchOverflowGuard() {
        // 1. 归一化补齐缺失项与去重
        let normalized = OmniMenuBarCapsuleOrder.normalized([.primary, .cpu, .cpu, .nowPlaying])
        XCTAssertEqual(normalized.count, OmniMenuBarCapsuleKind.allCases.count)
        XCTAssertEqual(Array(normalized.prefix(3)), [.primary, .cpu, .nowPlaying])

        // 2. 已启用胶囊左右换位
        var scene = OmniSceneState()
        scene.setCapsuleEnabled(.cpu, true)
        scene.setCapsuleEnabled(.nowPlaying, true)
        XCTAssertEqual(scene.activeMenuBarCapsules, [.cpu, .nowPlaying, .primary])

        scene.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.movingActive(
            scene.menuBarCapsuleOrder,
            activeKinds: scene.activeMenuBarCapsules,
            kind: .primary,
            delta: -1
        )
        XCTAssertEqual(scene.activeMenuBarCapsules, [.cpu, .primary, .nowPlaying])

        scene.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.moving(
            scene.menuBarCapsuleOrder,
            from: .nowPlaying,
            to: .cpu
        )
        XCTAssertEqual(scene.activeMenuBarCapsules, [.nowPlaying, .cpu, .primary])

        // 3. 刘海屏防溢出自动从末尾收起可选胶囊，主图标永不折叠
        let activeForNotch: [OmniMenuBarCapsuleKind] = [.clipboard, .cpu, .gpu, .memory, .network, .primary]
        let noCollapse = OmniNotchOverflowGuard.resolve(
            orderedActiveCapsules: activeForNotch,
            maxAllowedWidthPt: 80,
            iconSizePt: 22,
            spacing: .compact,
            enabled: false
        )
        XCTAssertEqual(noCollapse.visible, activeForNotch)
        XCTAssertTrue(noCollapse.collapsed.isEmpty)

        let tightResolution = OmniNotchOverflowGuard.resolve(
            orderedActiveCapsules: activeForNotch,
            maxAllowedWidthPt: 110,
            iconSizePt: 22,
            spacing: .compact,
            enabled: true
        )
        XCTAssertTrue(tightResolution.visible.contains(.primary), "主图标任何情况下都不得被刘海收起")
        XCTAssertFalse(tightResolution.collapsed.isEmpty)
        XCTAssertEqual(tightResolution.visible.count + tightResolution.collapsed.count, activeForNotch.count)
    }

    func testPrimaryIconStylesWidthRenderingAndDockRenderKey() {
        let defaultScene = OmniSceneState()
        XCTAssertEqual(defaultScene.primaryIconStyle, .prismCapsule, "全新默认菜单栏主图标应为棱镜双轨胶囊")

        // 1. 宽度计算：三种主图标原型（方环仪表、双弧环枢与经典三合一微环）保持完全统一的紧致占位
        let prismW = OmniStatusBarStripLayout.slotWidth(for: .primary, iconSizePt: 24, primaryIconStyle: .prismCapsule)
        let splitW = OmniStatusBarStripLayout.slotWidth(for: .primary, iconSizePt: 24, primaryIconStyle: .splitTorus)
        let classicW = OmniStatusBarStripLayout.slotWidth(for: .primary, iconSizePt: 24, primaryIconStyle: .classicRing)
        XCTAssertEqual(prismW, 22.0, accuracy: 0.001)
        XCTAssertEqual(splitW, 22.0, accuracy: 0.001)
        XCTAssertEqual(classicW, 22.0, accuracy: 0.001)

        // 2. 三种主图标原型均应生成有效模板图像且像素显著不同，且按需输出 Chromatic 叠层
        #if canImport(AppKit)
        var prismScene = defaultScene
        prismScene.batteryLevel = 0.72
        prismScene.masterVolume = 0.55
        prismScene.isCharging = true

        var splitScene = prismScene
        splitScene.primaryIconStyle = .splitTorus

        var classicScene = prismScene
        classicScene.primaryIconStyle = .classicRing

        let prismLayers = OmniWidgetRenderer.renderAppKitLayers(size: CGSize(width: prismW, height: 24), scale: 2, scene: prismScene)
        let splitLayers = OmniWidgetRenderer.renderAppKitLayers(size: CGSize(width: splitW, height: 24), scale: 2, scene: splitScene)
        let classicLayers = OmniWidgetRenderer.renderAppKitLayers(size: CGSize(width: classicW, height: 24), scale: 2, scene: classicScene)

        XCTAssertTrue(prismLayers.templateImage.isTemplate)
        XCTAssertTrue(splitLayers.templateImage.isTemplate)
        XCTAssertTrue(classicLayers.templateImage.isTemplate)
        XCTAssertNotNil(prismLayers.chromaticImage)
        XCTAssertNotNil(splitLayers.chromaticImage)
        XCTAssertNotEqual(splitLayers.templateImage.tiffRepresentation, classicLayers.templateImage.tiffRepresentation)
        XCTAssertNotEqual(prismLayers.templateImage.tiffRepresentation, splitLayers.templateImage.tiffRepresentation)

        // 3. Dock 瓷砖图标应随主图标样式切换产生不同像素且纳入 OmniDockRenderKey 判重
        let prismDock = OmniWidgetRenderer.renderDockIcon(scene: prismScene, pixelSize: 64)
        let splitDock = OmniWidgetRenderer.renderDockIcon(scene: splitScene, pixelSize: 64)
        let classicDock = OmniWidgetRenderer.renderDockIcon(scene: classicScene, pixelSize: 64)
        XCTAssertNotEqual(prismDock.tiffRepresentation, splitDock.tiffRepresentation)
        XCTAssertNotEqual(splitDock.tiffRepresentation, classicDock.tiffRepresentation)

        XCTAssertNotEqual(OmniDockRenderKey(from: prismScene), OmniDockRenderKey(from: splitScene))
        XCTAssertNotEqual(OmniDockRenderKey(from: splitScene), OmniDockRenderKey(from: classicScene))
        #endif
    }

    func testOpenSquircleBracketsAlwaysPreserveTopAndBottomGaps() throws {
        #if canImport(AppKit)
        var scene = OmniSceneState()
        scene.primaryIconStyle = .prismCapsule
        scene.batteryLevel = 1.0
        scene.isCharging = false
        scene.isPluggedIn = false
        scene.showsChargingBoltInTopGap = false
        scene.showsBatteryPercentageInTopGap = false
        scene.slotMapping.baseIndicator = .hidden
        scene.usesStatusBasedArcColor = false

        let canvasSize = CGSize(width: 120, height: 120)
        let closedCheckLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: scene)
        let tiff = try XCTUnwrap(closedCheckLayers.templateImage.tiffRepresentation)
        let rep = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        let sx = CGFloat(rep.pixelsWide) / 120.0
        let sy = CGFloat(rep.pixelsHigh) / 120.0

        let topGapAlpha = rep.colorAt(x: Int(60.0 * sx), y: Int(12.0 * sy))?.alphaComponent ?? 1
        let bottomGapAlpha = rep.colorAt(x: Int(60.0 * sx), y: Int(108.0 * sy))?.alphaComponent ?? 1
        let leftSideAlpha = rep.colorAt(x: Int(9.0 * sx), y: Int(60.0 * sy))?.alphaComponent ?? 0
        let rightSideAlpha = rep.colorAt(x: Int(111.0 * sx), y: Int(60.0 * sy))?.alphaComponent ?? 0

        XCTAssertEqual(topGapAlpha, 0.0, accuracy: 0.01, "无顶部文字/闪电时顶部中央豁口必须保持断开留白")
        XCTAssertEqual(bottomGapAlpha, 0.0, accuracy: 0.01, "隐藏底部音量条时底部中央豁口必须保持断开留白")
        XCTAssertGreaterThan(leftSideAlpha, 0.5, "左括弧竖边应清晰渲染")
        XCTAssertGreaterThan(rightSideAlpha, 0.5, "右括弧竖边应清晰渲染")

        var withDotsScene = scene
        withDotsScene.slotMapping.baseIndicator = .masterVolume
        withDotsScene.volumeIndicatorStyle = .dots
        withDotsScene.masterVolume = 1.0
        withDotsScene.isMuted = false
        let dotsLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: withDotsScene)
        let dotsTiff = try XCTUnwrap(dotsLayers.templateImage.tiffRepresentation)
        let dotsRep = try XCTUnwrap(NSBitmapImageRep(data: dotsTiff))
        let dsx = CGFloat(dotsRep.pixelsWide) / 120.0
        let dsy = CGFloat(dotsRep.pixelsHigh) / 120.0

        XCTAssertEqual(dotsRep.colorAt(x: Int(37.5 * dsx), y: Int(108.0 * dsy))?.alphaComponent ?? 1, 0.0, accuracy: 0.01, "左底翼与最左圆点间必须留有清晰豁口间隙")
        XCTAssertEqual(dotsRep.colorAt(x: Int(82.5 * dsx), y: Int(108.0 * dsy))?.alphaComponent ?? 1, 0.0, accuracy: 0.01, "最右圆点与右底翼间必须留有清晰豁口间隙")
        for dotX in [43.2, 54.4, 65.6, 76.8] {
            XCTAssertGreaterThan(dotsRep.colorAt(x: Int(dotX * dsx), y: Int(108.0 * dsy))?.alphaComponent ?? 0, 0.8, "满音量时 4 颗圆点中心 (\(dotX)) 应清晰点亮")
        }
        for gapX in [48.8, 60.0, 71.2] {
            XCTAssertEqual(dotsRep.colorAt(x: Int(gapX * dsx), y: Int(108.0 * dsy))?.alphaComponent ?? 1, 0.0, accuracy: 0.01, "4 颗圆点之间 (\(gapX)) 必须清晰分离不粘连")
        }

        // 验证 75% 非满电场景下左右双括弧由竖边中点向顶底两端同步对称扩展：四角严格四向对称
        var partialBatteryScene = withDotsScene
        partialBatteryScene.batteryLevel = 0.75
        let partialLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: partialBatteryScene)
        let partialTiff = try XCTUnwrap(partialLayers.templateImage.tiffRepresentation)
        let partialRep = try XCTUnwrap(NSBitmapImageRep(data: partialTiff))
        let pbsx = CGFloat(partialRep.pixelsWide) / 120.0
        let pbsy = CGFloat(partialRep.pixelsHigh) / 120.0

        let partialLeftSideAlpha = partialRep.colorAt(x: Int(9.0 * pbsx), y: Int(60.0 * pbsy))?.alphaComponent ?? 0
        let partialRightSideAlpha = partialRep.colorAt(x: Int(111.0 * pbsx), y: Int(60.0 * pbsy))?.alphaComponent ?? 0
        XCTAssertGreaterThan(partialLeftSideAlpha, 0.8, "75% 电量时左竖边应高亮填充")
        XCTAssertGreaterThan(partialRightSideAlpha, 0.8, "75% 电量时右竖边应高亮填充")
        XCTAssertEqual(partialLeftSideAlpha, partialRightSideAlpha, accuracy: 0.02, "75% 电量时左右竖边透明度必须保持镜像对称")

        let topLeftCorner = partialRep.colorAt(x: Int(24.0 * pbsx), y: Int(12.0 * pbsy))?.alphaComponent ?? 0
        let topRightCorner = partialRep.colorAt(x: Int(96.0 * pbsx), y: Int(12.0 * pbsy))?.alphaComponent ?? 0
        let bottomLeftCorner = partialRep.colorAt(x: Int(24.0 * pbsx), y: Int(108.0 * pbsy))?.alphaComponent ?? 0
        let bottomRightCorner = partialRep.colorAt(x: Int(96.0 * pbsx), y: Int(108.0 * pbsy))?.alphaComponent ?? 0
        XCTAssertEqual(topLeftCorner, topRightCorner, accuracy: 0.02, "75% 电量时上左右翼角透明度必须相等")
        XCTAssertEqual(bottomLeftCorner, bottomRightCorner, accuracy: 0.02, "75% 电量时下左右翼角透明度必须相等")
        XCTAssertEqual(topLeftCorner, bottomLeftCorner, accuracy: 0.02, "75% 电量时上下翼角透明度必须四向对称")

        let topLeftTip = partialRep.colorAt(x: Int(32.0 * pbsx), y: Int(12.0 * pbsy))?.alphaComponent ?? 0
        let topRightTip = partialRep.colorAt(x: Int(88.0 * pbsx), y: Int(12.0 * pbsy))?.alphaComponent ?? 0
        let bottomLeftTip = partialRep.colorAt(x: Int(32.0 * pbsx), y: Int(108.0 * pbsy))?.alphaComponent ?? 0
        let bottomRightTip = partialRep.colorAt(x: Int(88.0 * pbsx), y: Int(108.0 * pbsy))?.alphaComponent ?? 0
        XCTAssertEqual(topLeftTip, topRightTip, accuracy: 0.02, "75% 电量时上左右翼端透明度必须相等")
        XCTAssertEqual(bottomLeftTip, bottomRightTip, accuracy: 0.02, "75% 电量时下左右翼端透明度必须相等")
        XCTAssertEqual(topLeftTip, bottomLeftTip, accuracy: 0.02, "75% 电量时上下翼端透明度必须四向对称")

        var halfDotsScene = withDotsScene
        halfDotsScene.masterVolume = 0.50
        let halfLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: halfDotsScene)
        let halfTiff = try XCTUnwrap(halfLayers.templateImage.tiffRepresentation)
        let halfRep = try XCTUnwrap(NSBitmapImageRep(data: halfTiff))
        let hsx = CGFloat(halfRep.pixelsWide) / 120.0
        let hsy = CGFloat(halfRep.pixelsHigh) / 120.0
        for activeX in [43.2, 54.4] {
            XCTAssertGreaterThan(halfRep.colorAt(x: Int(activeX * hsx), y: Int(108.0 * hsy))?.alphaComponent ?? 0, 0.8, "50% 音量时左侧前 2 颗圆点应高亮")
        }
        for inactiveX in [65.6, 76.8] {
            let alpha = halfRep.colorAt(x: Int(inactiveX * hsx), y: Int(108.0 * hsy))?.alphaComponent ?? 0
            XCTAssertGreaterThan(alpha, 0.25, "50% 音量时右侧后 2 颗圆点底槽应足够清晰")
            XCTAssertLessThan(alpha, 0.52, "50% 音量时右侧后 2 颗圆点不应全亮")
        }

        var withArcScene = scene
        withArcScene.slotMapping.baseIndicator = .masterVolume
        withArcScene.volumeIndicatorStyle = .arc
        withArcScene.masterVolume = 0.6
        withArcScene.isMuted = false
        let volumeLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: withArcScene)
        let volTiff = try XCTUnwrap(volumeLayers.templateImage.tiffRepresentation)
        let volRep = try XCTUnwrap(NSBitmapImageRep(data: volTiff))
        let vsx = CGFloat(volRep.pixelsWide) / 120.0
        let vsy = CGFloat(volRep.pixelsHigh) / 120.0

        let leftNotchGapAlpha = volRep.colorAt(x: Int(37.5 * vsx), y: Int(108.0 * vsy))?.alphaComponent ?? 1
        let rightNotchGapAlpha = volRep.colorAt(x: Int(82.5 * vsx), y: Int(108.0 * vsy))?.alphaComponent ?? 1
        let volumeBarCenterAlpha = volRep.colorAt(x: Int(55.0 * vsx), y: Int(108.0 * vsy))?.alphaComponent ?? 0

        XCTAssertEqual(leftNotchGapAlpha, 0.0, accuracy: 0.01, "底部音量条左侧与左括弧之间必须留有清晰豁口间隙")
        XCTAssertEqual(rightNotchGapAlpha, 0.0, accuracy: 0.01, "底部音量条右侧与右括弧之间必须留有清晰豁口间隙")
        XCTAssertGreaterThan(volumeBarCenterAlpha, 0.5, "底部音量微条中心应清晰渲染")

        var pluggedScene = scene
        pluggedScene.isPluggedIn = true
        pluggedScene.isCharging = false
        pluggedScene.showsChargingBoltInTopGap = true
        let plugLayers = OmniWidgetRenderer.renderAppKitLayers(size: canvasSize, scale: 1, scene: pluggedScene)
        let plugTiff = try XCTUnwrap(plugLayers.templateImage.tiffRepresentation)
        let plugRep = try XCTUnwrap(NSBitmapImageRep(data: plugTiff))
        let psx = CGFloat(plugRep.pixelsWide) / 120.0
        let psy = CGFloat(plugRep.pixelsHigh) / 120.0

        let plugLeftAirGapAlpha = plugRep.colorAt(x: Int(42.5 * psx), y: Int(12.0 * psy))?.alphaComponent ?? 1
        let plugRightAirGapAlpha = plugRep.colorAt(x: Int(77.5 * psx), y: Int(12.0 * psy))?.alphaComponent ?? 1
        XCTAssertEqual(plugLeftAirGapAlpha, 0.0, accuracy: 0.01, "顶部电源插头左侧与左顶翼之间必须保留净空隙")
        XCTAssertEqual(plugRightAirGapAlpha, 0.0, accuracy: 0.01, "顶部电源插头右侧与右顶翼之间必须保留净空隙")
        #endif
    }

    func testStatusBarHitResolverMatchesSlotsAndNearestGapWithoutDrift() {
        let slots: [(kind: OmniMenuBarCapsuleKind, rect: CGRect)] = [
            (.cpu, CGRect(x: 1000, y: 1050, width: 36, height: 22)),
            (.network, CGRect(x: 1040, y: 1050, width: 52, height: 22)),
            (.nowPlaying, CGRect(x: 1096, y: 1050, width: 72, height: 22)),
            (.primary, CGRect(x: 1172, y: 1050, width: 22, height: 22))
        ]

        // 精确命中左/中/右不同胶囊（不会夹逼错落至 nowPlaying）
        XCTAssertEqual(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1012, y: 1060), slotScreenRects: slots),
            .cpu
        )
        XCTAssertEqual(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1065, y: 1060), slotScreenRects: slots),
            .network
        )
        XCTAssertEqual(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1130, y: 1060), slotScreenRects: slots),
            .nowPlaying
        )
        XCTAssertEqual(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1184, y: 1060), slotScreenRects: slots),
            .primary
        )

        // 命中槽位之间 4pt 缝隙或上下轻微溢出菜单栏边缘时自动就近归属
        XCTAssertEqual(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1038, y: 1060), slotScreenRects: slots),
            .cpu
        )
        XCTAssertEqual(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1185, y: 1076), slotScreenRects: slots),
            .primary
        )

        // 空列表返回 nil
        XCTAssertNil(
            OmniStatusBarHitResolver.resolveCapsule(screenPoint: CGPoint(x: 1012, y: 1060), slotScreenRects: [])
        )
    }

    func testMenuBarCapsuleOrderApplyingActiveOrderPreservesInactivePositions() {
        let base: [OmniMenuBarCapsuleKind] = [
            .clipboard, .cpu, .gpu, .memory, .network, .nowPlaying, .primary
        ]
        let activeReordered: [OmniMenuBarCapsuleKind] = [.primary, .nowPlaying, .cpu]

        let merged = OmniMenuBarCapsuleOrder.applyingActiveOrder(base, activeOrder: activeReordered)
        XCTAssertEqual(merged.count, OmniMenuBarCapsuleKind.allCases.count)
        XCTAssertEqual(Set(merged).count, OmniMenuBarCapsuleKind.allCases.count)

        // 验证活跃子集相对顺序严格为 [.primary, .nowPlaying, .cpu]
        let mergedActiveSubset = merged.filter { Set(activeReordered).contains($0) }
        XCTAssertEqual(mergedActiveSubset, activeReordered)

        // 验证未启用的其余胶囊仍保留在原有插槽位置（如首位 clipboard、中段 gpu/memory/network）
        XCTAssertEqual(merged[0], .clipboard)
        XCTAssertEqual(merged[1], .primary)
        XCTAssertEqual(merged[2], .gpu)
        XCTAssertEqual(merged[3], .memory)
        XCTAssertEqual(merged[4], .network)
        XCTAssertEqual(merged[5], .nowPlaying)
        XCTAssertEqual(merged[6], .cpu)

        // 传入空或含重复的非法列表时也能安全归一化不丢失任何胶囊
        let deduped = OmniMenuBarCapsuleOrder.applyingActiveOrder(base, activeOrder: [.cpu, .cpu, .primary])
        XCTAssertEqual(deduped.count, OmniMenuBarCapsuleKind.allCases.count)
        XCTAssertEqual(deduped.filter { $0 == .cpu || $0 == .primary }, [.cpu, .primary])
    }

    func testMultiDisplayChromaticOverlayFrameAndRasterizationNeverScalesUp() throws {
        // 1. centeredOverlayFrame：无论容器宽高如何（刘海屏加高菜单栏 / 多胶囊宽条带 / 26pt 超高图标），始终精确居中且尺寸严格等于 imageSize
        XCTAssertEqual(
            OmniWidgetRenderer.centeredOverlayFrame(
                imageSize: CGSize(width: 24, height: 24),
                in: CGRect(x: 0, y: 0, width: 24, height: 24)
            ),
            CGRect(x: 0, y: 0, width: 24, height: 24)
        )
        XCTAssertEqual(
            OmniWidgetRenderer.centeredOverlayFrame(
                imageSize: CGSize(width: 24, height: 24),
                in: CGRect(x: 0, y: 0, width: 24, height: 37)
            ),
            CGRect(x: 0, y: 6.5, width: 24, height: 24)
        )
        XCTAssertEqual(
            OmniWidgetRenderer.centeredOverlayFrame(
                imageSize: CGSize(width: 118, height: 24),
                in: CGRect(x: 0, y: 0, width: 118, height: 24)
            ),
            CGRect(x: 0, y: 0, width: 118, height: 24)
        )
        XCTAssertEqual(
            OmniWidgetRenderer.centeredOverlayFrame(
                imageSize: CGSize(width: 26, height: 26),
                in: CGRect(x: 0, y: 0, width: 26, height: 24)
            ),
            CGRect(x: 0, y: -1, width: 26, height: 26)
        )
        XCTAssertEqual(
            OmniWidgetRenderer.centeredOverlayFrame(
                imageSize: .zero,
                in: CGRect(x: 0, y: 0, width: 24, height: 24)
            ),
            .zero
        )

        #if canImport(AppKit)
        // 2. 验证混屏/低分外接屏 (preferredScale = 1.0) 与 2x/3x 屏下光栅化结果严格保持点尺寸 1:1 比例
        var chargingScene = OmniSceneState()
        chargingScene.primaryIconStyle = .prismCapsule
        chargingScene.isCharging = true
        chargingScene.isPluggedIn = true
        chargingScene.usesStatusBasedArcColor = true
        chargingScene.batteryLevel = 0.85
        let stripLayout = OmniStatusBarStripLayout.compute(
            activeCapsules: [.primary],
            iconSizePt: 24.0,
            barHeight: 24.0,
            primaryIconStyle: .prismCapsule
        )
        let composed = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
            layout: stripLayout,
            iconPt: 24.0,
            scale: 2.0,
            scene: chargingScene
        )
        let chromaticImg = try XCTUnwrap(composed.chromaticImage)
        XCTAssertEqual(chromaticImg.size.width, stripLayout.totalWidth, accuracy: 0.001)
        XCTAssertEqual(chromaticImg.size.height, stripLayout.barHeight, accuracy: 0.001)

        let oneX = try XCTUnwrap(OmniWidgetRenderer.rasterizeChromaticCGImage(chromaticImg, preferredScale: 1.0))
        XCTAssertEqual(oneX.cgImage.width, Int((chromaticImg.size.width * 2.0).rounded()))
        XCTAssertEqual(oneX.cgImage.height, Int((chromaticImg.size.height * 2.0).rounded()))
        XCTAssertEqual(oneX.contentsScale, 2.0, accuracy: 0.001)
        XCTAssertEqual(CGFloat(oneX.cgImage.width) / oneX.contentsScale, chromaticImg.size.width, accuracy: 0.001)
        XCTAssertEqual(CGFloat(oneX.cgImage.height) / oneX.contentsScale, chromaticImg.size.height, accuracy: 0.001)

        let twoX = try XCTUnwrap(OmniWidgetRenderer.rasterizeChromaticCGImage(chromaticImg, preferredScale: 2.0))
        XCTAssertEqual(twoX.cgImage.width, Int((chromaticImg.size.width * 2.0).rounded()))
        XCTAssertEqual(twoX.cgImage.height, Int((chromaticImg.size.height * 2.0).rounded()))
        XCTAssertEqual(twoX.contentsScale, 2.0, accuracy: 0.001)
        XCTAssertEqual(CGFloat(twoX.cgImage.width) / twoX.contentsScale, chromaticImg.size.width, accuracy: 0.001)

        let threeX = try XCTUnwrap(OmniWidgetRenderer.rasterizeChromaticCGImage(chromaticImg, preferredScale: 3.0))
        XCTAssertEqual(threeX.cgImage.width, Int((chromaticImg.size.width * 3.0).rounded()))
        XCTAssertEqual(threeX.cgImage.height, Int((chromaticImg.size.height * 3.0).rounded()))
        XCTAssertEqual(threeX.contentsScale, 3.0, accuracy: 0.001)
        XCTAssertEqual(CGFloat(threeX.cgImage.width) / threeX.contentsScale, chromaticImg.size.width, accuracy: 0.001)

        // 3. 验证离屏光栅化 Y 轴方向未倒置：仅启用底部蓝牙蓝音量指示点且关闭外环着色时，底部有蓝色像素、顶部全透明
        var btDotsOnlyScene = OmniSceneState()
        btDotsOnlyScene.primaryIconStyle = .prismCapsule
        btDotsOnlyScene.usesStatusBasedArcColor = false
        btDotsOnlyScene.isBluetoothAudioOutputActive = true
        btDotsOnlyScene.usesBluetoothVolumeBlueTint = true
        btDotsOnlyScene.bluetoothVolumeTintMode = .systemBlue
        btDotsOnlyScene.masterVolume = 1.0
        btDotsOnlyScene.isMuted = false
        btDotsOnlyScene.slotMapping.baseIndicator = .masterVolume
        let btLayers = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 24, height: 24),
            scale: 2.0,
            scene: btDotsOnlyScene
        )
        let btChromatic = try XCTUnwrap(btLayers.chromaticImage)
        let btRaster = try XCTUnwrap(OmniWidgetRenderer.rasterizeChromaticCGImage(btChromatic, preferredScale: 2.0))
        let rep = NSBitmapImageRep(cgImage: btRaster.cgImage)

        // NSBitmapImageRep 坐标系 y=0 为顶部，底部音量点在 120 画布 y=108 -> 48px 画布约 y=43
        var topMaxAlpha: CGFloat = 0
        for y in 0..<12 {
            for x in 0..<rep.pixelsWide {
                topMaxAlpha = max(topMaxAlpha, rep.colorAt(x: x, y: y)?.alphaComponent ?? 0)
            }
        }
        var bottomMaxAlpha: CGFloat = 0
        for y in 38..<48 {
            for x in 12..<36 {
                bottomMaxAlpha = max(bottomMaxAlpha, rep.colorAt(x: x, y: y)?.alphaComponent ?? 0)
            }
        }
        XCTAssertEqual(topMaxAlpha, 0.0, accuracy: 0.01, "未开启外环着色时顶部区域应完全透明，不能发生 Y 轴倒置")
        XCTAssertGreaterThan(bottomMaxAlpha, 0.5, "底部蓝牙音量蓝点应正确绘制在下半区")
        #endif
    }
}
