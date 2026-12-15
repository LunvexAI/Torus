import XCTest
import Foundation
@testable import TorusCore

final class StageTwoFeaturesTests: XCTestCase {

    // MARK: - 1. ⌘K 快捷命令目录构建、多词检索与自然语言兜底解析

    func testCommandPaletteBuildCatalogRespectsAIAvailabilityAndDevices() {
        var scene = OmniSceneState()
        scene.outputDevices = [
            OmniAudioOutputDevice(id: 10, uid: "uid-speaker", name: "MacBook Pro Speakers", isCurrent: false),
            OmniAudioOutputDevice(id: 11, uid: "uid-airpods", name: "AirPods Pro", isCurrent: true, isBluetooth: true)
        ]
        scene.ddcDisplays = [
            OmniDDCDisplayInfo(id: 77, name: "Studio Display", brightness: 0.7, isControlSupported: true)
        ]
        let snippet = OmniClipboardSnippet(title: "SSH 登录", keyword: "/ssh", content: "ssh lab@10.0.0.1")

        let withoutAI = OmniCommandPaletteEngine.buildCatalog(scene: scene, snippets: [snippet], aiAvailable: false)
        XCTAssertFalse(withoutAI.contains { $0.action == .runHardwareAIDiagnosis })
        XCTAssertTrue(withoutAI.contains { $0.action == .selectOutputDevice(10) })
        XCTAssertTrue(withoutAI.contains { $0.action == .setDisplayBrightness(displayID: 77, brightness: 0.5) })
        XCTAssertTrue(withoutAI.contains { $0.action == .pasteSnippet(id: snippet.id) })

        let withAI = OmniCommandPaletteEngine.buildCatalog(scene: scene, snippets: [snippet], aiAvailable: true)
        XCTAssertTrue(withAI.contains { $0.action == .runHardwareAIDiagnosis })
    }

    func testCommandPaletteSearchMultiTokenScoringAndLimit() {
        let items = [
            OmniCommandItem(
                id: "1",
                title: "演示会议模式",
                subtitle: "保持屏幕常亮并闭麦",
                category: .profile,
                keywords: ["meeting", "presentation"],
                symbolName: "sparkles",
                action: .applySceneProfile(.presentation)
            ),
            OmniCommandItem(
                id: "2",
                title: "切换静音麦克风",
                subtitle: "快速闭麦",
                category: .audio,
                keywords: ["mic", "mute"],
                symbolName: "mic.slash",
                action: .toggleInputMute
            ),
            OmniCommandItem(
                id: "3",
                title: "工作台插电模式",
                subtitle: "桌面模式",
                category: .profile,
                keywords: ["desk"],
                symbolName: "desktopcomputer",
                action: .applySceneProfile(.desk)
            )
        ]

        let emptyResults = OmniCommandPaletteEngine.search(query: "   ", in: items, limit: 2)
        XCTAssertEqual(emptyResults.count, 2)

        let matched = OmniCommandPaletteEngine.search(query: "meeting presentation", in: items, limit: 8)
        XCTAssertEqual(matched.first?.id, "1")

        let chineseMatch = OmniCommandPaletteEngine.search(query: "麦克风 闭麦", in: items, limit: 8)
        XCTAssertEqual(chineseMatch.first?.id, "2")
    }

    func testCommandPaletteNaturalLanguageFallback() {
        var scene = OmniSceneState()
        scene.isInputMuted = false
        scene.isAwakeEngaged = false

        let meetingActions = OmniCommandPaletteEngine.parseNaturalLanguageFallback(
            query: "准备开会闭麦并且屏幕常亮2小时",
            scene: scene
        )
        XCTAssertTrue(meetingActions.contains(.applySceneProfile(.presentation)))
        XCTAssertTrue(meetingActions.contains(.toggleInputMute))
        XCTAssertTrue(meetingActions.contains(.engageAwake(mode: .displayAlwaysOn, durationSeconds: 7200)))

        scene.isAwakeEngaged = true
        let stopActions = OmniCommandPaletteEngine.parseNaturalLanguageFallback(
            query: "取消防休眠并切到省电模式",
            scene: scene
        )
        XCTAssertTrue(stopActions.contains(.disengageAwake))
        XCTAssertTrue(stopActions.contains(.applySceneProfile(.batterySaver)))
    }

    func testAICommandIntentPlanMappingToDeterministicActions() {
        var scene = OmniSceneState()
        scene.isMuted = false
        scene.isInputMuted = false
        scene.outputDevices = [
            OmniAudioOutputDevice(id: 42, uid: "uid-edifier", name: "EDIFIER M230", isCurrent: false)
        ]
        scene.ddcDisplays = [
            OmniDDCDisplayInfo(id: 88, name: "U27U2D", brightness: 0.5, isControlSupported: true)
        ]

        let plan = OmniAICommandIntentPlan(
            profile: .desk,
            awakeHours: 3,
            disengageAwake: false,
            muteOutput: false,
            muteMicrophone: true,
            targetAudioKeyword: "edifier",
            brightnessPercent: 80,
            summary: "已为你切换工作台模式并调整亮度和音箱"
        )
        let actions = plan.toCommandActions(scene: scene)

        XCTAssertTrue(actions.contains(.applySceneProfile(.desk)))
        XCTAssertTrue(actions.contains(.engageAwake(mode: .lockScreenAllowed, durationSeconds: 10800)))
        XCTAssertFalse(actions.contains(.toggleOutputMute))
        XCTAssertTrue(actions.contains(.toggleInputMute))
        XCTAssertTrue(actions.contains(.selectOutputDevice(42)))
        XCTAssertTrue(actions.contains(.setDisplayBrightness(displayID: 88, brightness: 0.8)))
    }

    // MARK: - 2. 自动化规则模板与边沿触发引擎

    func testAutomationDefaultTemplatesDisabledByDefault() {
        let templates = OmniAutomationRule.defaultTemplates
        XCTAssertEqual(templates.count, 3)
        XCTAssertTrue(templates.allSatisfy { !$0.isEnabled })
    }

    func testAutomationEvaluatorEdgeTriggeredTransitionsForAllTriggers() {
        let wifiRule = OmniAutomationRule(
            name: "WiFi",
            isEnabled: true,
            trigger: .wifiSSIDConnected("Office-5G"),
            actions: [.muteOutput(true)]
        )
        let meetingRule = OmniAutomationRule(
            name: "Meeting",
            isEnabled: true,
            trigger: .meetingAppRunning(["zoom.us", "腾讯会议"]),
            actions: [.pauseClipboard(true)]
        )
        let lowBatteryRule = OmniAutomationRule(
            name: "LowBattery",
            isEnabled: true,
            trigger: .powerDisconnectedBelowBattery(25),
            actions: [.applySceneProfile(.batterySaver)]
        )
        let displayRule = OmniAutomationRule(
            name: "Display",
            isEnabled: true,
            trigger: .externalDisplayConnected,
            actions: [.applySceneProfile(.desk)]
        )
        let pluggedRule = OmniAutomationRule(
            name: "Plugged",
            isEnabled: true,
            trigger: .externalPowerPluggedIn,
            actions: [.engageAwake(.lockScreenAllowed)]
        )
        let disabledRule = OmniAutomationRule(
            name: "Disabled",
            isEnabled: false,
            trigger: .externalPowerPluggedIn,
            actions: [.disengageAwake]
        )

        let rules = [wifiRule, meetingRule, lowBatteryRule, displayRule, pluggedRule, disabledRule]

        let ctxFalse = OmniAutomationContext(
            activeWifiSSID: "Home-WiFi",
            runningAppNames: ["Finder"],
            isPluggedIn: false,
            hasInternalBattery: true,
            batteryPercent: 80,
            hasExternalDisplay: false
        )
        let ctxAllMatched = OmniAutomationContext(
            activeWifiSSID: "office-5g",
            runningAppNames: ["Finder", "zoom.us"],
            isPluggedIn: false,
            hasInternalBattery: true,
            batteryPercent: 20,
            hasExternalDisplay: true
        )

        // WiFi / Meeting / LowBattery / Display 由 false -> true，应触发且忽略 disabledRule
        let firstWave = OmniAutomationEvaluator.matchingRules(
            rules: rules,
            previousContext: ctxFalse,
            currentContext: ctxAllMatched
        )
        XCTAssertEqual(Set(firstWave.map(\.name)), ["WiFi", "Meeting", "LowBattery", "Display"])

        // 连续处于 true 状态时不应重复触发
        let steadyWave = OmniAutomationEvaluator.matchingRules(
            rules: rules,
            previousContext: ctxAllMatched,
            currentContext: ctxAllMatched
        )
        XCTAssertTrue(steadyWave.isEmpty)

        // 插入电源由 false -> true 时，pluggedRule 触发；disabledRule 仍被忽略
        let ctxPlugged = OmniAutomationContext(
            activeWifiSSID: "office-5g",
            runningAppNames: ["Finder", "zoom.us"],
            isPluggedIn: true,
            hasInternalBattery: true,
            batteryPercent: 20,
            hasExternalDisplay: true
        )
        let plugWave = OmniAutomationEvaluator.matchingRules(
            rules: rules,
            previousContext: ctxAllMatched,
            currentContext: ctxPlugged
        )
        XCTAssertEqual(plugWave.map(\.name), ["Plugged"])

        // 从断开恢复后再重连外接显示器：true -> false -> true 应再次边沿触发
        let ctxUnpluggedDisplayGone = OmniAutomationContext(
            activeWifiSSID: "office-5g",
            runningAppNames: ["Finder", "zoom.us"],
            isPluggedIn: true,
            hasInternalBattery: true,
            batteryPercent: 20,
            hasExternalDisplay: false
        )
        let displayReconnected = OmniAutomationEvaluator.matchingRules(
            rules: [displayRule],
            previousContext: ctxUnpluggedDisplayGone,
            currentContext: ctxPlugged
        )
        XCTAssertEqual(displayReconnected.map(\.name), ["Display"])
    }

    // MARK: - 3. 自动化规则持久化与向后兼容

    func testAutomationRulesPersistenceRoundTripAndLegacyFallback() throws {
        let customRule = OmniAutomationRule(
            name: "外接屏切桌面音箱",
            isEnabled: true,
            trigger: .externalDisplayConnected,
            actions: [.selectAudioOutputUID("uid-edifier"), .setRefreshCadence(.responsive)]
        )
        var appearance = OmniPreferencesStore.AppearancePreferences()
        appearance.automationRules = [customRule]

        let encoded = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: encoded)
        XCTAssertEqual(decoded.automationRules, [customRule])

        // 旧版配置缺失 automationRules 字段时应回退到 3 条默认模板
        let legacyDecoded = try JSONDecoder().decode(
            OmniPreferencesStore.AppearancePreferences.self,
            from: Data("{}".utf8)
        )
        XCTAssertEqual(legacyDecoded.automationRules, OmniAutomationRule.defaultTemplates)
    }

    // MARK: - 4. Apple Intelligence 运行期可用性诚实检查

    func testAppleIntelligenceAvailabilityAndEmptyInputValidation() async {
        let status = OmniAppleIntelligenceService.currentAvailability()
        switch status {
        case .available, .requiresMacOS26, .deviceNotEligible, .notEnabled, .modelNotReady, .unavailable:
            break
        }

        do {
            _ = try await OmniAppleIntelligenceService.parseCommandIntent(
                query: "   \n  ",
                availableAudioNames: [],
                availableDisplayNames: []
            )
            XCTFail("Expected emptyInput error")
        } catch let error as OmniAppleIntelligenceError {
            XCTAssertEqual(error, .emptyInput)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testSecretRedactorAndModelRefusalDetection() {
        let sample = """
        export OPENAI_API_KEY=sk-1234567890abcdefghijklmnop
        Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c
        ssh root@192.168.10.42
        password=MySecretPassword!
        admin@torus-app.dev
        phone: 13812345678
        """
        let redacted = OmniSecretRedactor.redact(sample)
        XCTAssertFalse(redacted.contains("sk-1234567890"))
        XCTAssertFalse(redacted.contains("eyJhbGciOiJIUzI1NiIs"))
        XCTAssertFalse(redacted.contains("192.168.10.42"))
        XCTAssertFalse(redacted.contains("MySecretPassword"))
        XCTAssertFalse(redacted.contains("admin@torus-app.dev"))
        XCTAssertFalse(redacted.contains("13812345678"))
        XCTAssertTrue(redacted.contains("[REDACTED]"))
        XCTAssertTrue(redacted.contains("ssh root@"))

        XCTAssertTrue(OmniAppleIntelligenceService.isModelRefusalText("抱歉，我无法按照您的要求完成这个请求。"))
        XCTAssertTrue(OmniAppleIntelligenceService.isModelRefusalText("I'm sorry, but I cannot help with credentials."))
        XCTAssertFalse(OmniAppleIntelligenceService.isModelRefusalText("摘要：\n1. 支持本地推理\n2. 保留代码结构"))
    }

    func testAICommandPlanAndChineseFallbackParsing() {
        let scene = OmniSceneState(
            masterVolume: 0.5,
            isMuted: false,
            isInputMuted: false,
            isAwakeEngaged: false,
            ddcDisplays: [
                OmniDDCDisplayInfo(
                    id: 101,
                    name: "Studio Display",
                    brightness: 0.5,
                    isControlSupported: true,
                    isSoftwareDimming: false
                )
            ]
        )

        let plan = OmniAICommandIntentPlan(
            profile: nil,
            awakeHours: 2,
            awakeMode: .displayAlwaysOn,
            disengageAwake: false,
            muteOutput: true,
            muteMicrophone: true,
            targetAudioKeyword: nil,
            brightnessPercent: 75,
            runHardwareDiagnosis: true,
            summary: "已开启屏幕常亮2小时并静音"
        )
        let planActions = plan.toCommandActions(scene: scene)
        XCTAssertTrue(planActions.contains(.engageAwake(mode: .displayAlwaysOn, durationSeconds: 7200)))
        XCTAssertTrue(planActions.contains(.toggleOutputMute))
        XCTAssertTrue(planActions.contains(.toggleInputMute))
        XCTAssertTrue(planActions.contains(.setDisplayBrightness(displayID: 101, brightness: 0.75)))
        XCTAssertTrue(planActions.contains(.runHardwareAIDiagnosis))

        let fallback = OmniCommandPaletteEngine.parseNaturalLanguageFallback(
            query: "开启屏幕常亮3小时并静音，亮度调到 60%",
            scene: scene
        )
        XCTAssertTrue(fallback.contains(.engageAwake(mode: .displayAlwaysOn, durationSeconds: 10800)))
        XCTAssertTrue(fallback.contains(.toggleOutputMute))
        XCTAssertTrue(fallback.contains(.setDisplayBrightness(displayID: 101, brightness: 0.60)))
    }

    func testAppleIntelligenceRuntimeDiagnosticsNonEmpty() {
        let diag = OmniAppleIntelligenceService.runtimeDiagnostics()
        XCTAssertFalse(diag.osVersionString.isEmpty)
        XCTAssertFalse(diag.hardwareModel.isEmpty)
        XCTAssertFalse(diag.cpuArchitecture.isEmpty)
        XCTAssertFalse(diag.localeIdentifier.isEmpty)
        XCTAssertFalse(diag.rawAvailability.isEmpty)
        XCTAssertFalse(diag.permissiveAvailability.isEmpty)
        XCTAssertTrue(diag.summaryLine.contains("macOS "))
        XCTAssertTrue(diag.summaryLine.contains("localeOK:"))
        XCTAssertTrue(diag.summaryLine.contains("raw:"))
        XCTAssertTrue(diag.summaryLine.contains("permissive:"))
        XCTAssertTrue(diag.summaryLine.contains("tagging:"))
    }

    func testAppleIntelligenceAutoProbeGateAndReset() {
        OmniAppleIntelligenceService.resetRuntimeProbeCache()
        let status = OmniAppleIntelligenceService.currentAvailability()
        if status == .available || status == .requiresMacOS26 {
            XCTAssertFalse(OmniAppleIntelligenceService.shouldRunAutoProbe(force: false))
            XCTAssertFalse(OmniAppleIntelligenceService.shouldRunAutoProbe(force: true))
        } else {
            XCTAssertTrue(OmniAppleIntelligenceService.shouldRunAutoProbe(force: false))
            XCTAssertTrue(OmniAppleIntelligenceService.shouldRunAutoProbe(force: true))
        }
    }

    func testAppleIntelligenceBilingualDirectionDetection() {
        XCTAssertTrue(OmniAppleIntelligenceService.shouldTranslateToEnglish("这是一段用来测试端侧中英互译功能的简体中文文本"))
        XCTAssertFalse(OmniAppleIntelligenceService.shouldTranslateToEnglish("Adaptive DDC/CI display control with hardware fallback."))
        XCTAssertFalse(OmniAppleIntelligenceService.shouldTranslateToEnglish("git commit -m 'fix: multi-screen status icon scaling'"))
    }

    func testAppleIntelligenceTagNormalization() {
        let raw = ["#SSH", " ssh ", "Docker Compose", "会议纪要，", "a", "Docker Compose", "   #API接口  ", "第5个超出截断标签"]
        let normalized = OmniAppleIntelligenceService.normalizeExtractedTags(raw, maxCount: 4)
        XCTAssertEqual(normalized, ["SSH", "Docker Compose", "会议纪要", "API接口"])
    }

    func testAICommandPlanExtendedHardwareActions() {
        let scene = OmniSceneState(
            masterVolume: 0.5,
            isMuted: false,
            isInputMuted: false,
            isAwakeEngaged: false,
            ddcDisplays: [
                OmniDDCDisplayInfo(
                    id: 202,
                    name: "Dell U2723QE",
                    brightness: 0.6,
                    isControlSupported: true,
                    isSoftwareDimming: false
                )
            ]
        )

        let plan = OmniAICommandIntentPlan(
            toggleNightShift: true,
            toggleDarkMode: true,
            startScreenCleaning: true,
            targetInputSource: .usbC1,
            summary: "已切换输入源与显示设置"
        )
        let actions = plan.toCommandActions(scene: scene)
        XCTAssertTrue(actions.contains(.setDisplayInputSource(displayID: 202, inputSource: .usbC1)))
        XCTAssertTrue(actions.contains(.toggleNightShift))
        XCTAssertTrue(actions.contains(.toggleSystemDarkMode))
        XCTAssertTrue(actions.contains(.startScreenCleaning))

        let fallback = OmniCommandPaletteEngine.parseNaturalLanguageFallback(
            query: "开启夜览模式并切换深色模式，输入源切到 HDMI 2，然后清洁屏幕",
            scene: scene
        )
        XCTAssertTrue(fallback.contains(.toggleNightShift))
        XCTAssertTrue(fallback.contains(.toggleSystemDarkMode))
        XCTAssertTrue(fallback.contains(.setDisplayInputSource(displayID: 202, inputSource: .hdmi2)))
        XCTAssertTrue(fallback.contains(.startScreenCleaning))

        let catalog = OmniCommandPaletteEngine.buildCatalog(scene: scene, snippets: [], aiAvailable: true)
        XCTAssertTrue(catalog.contains(where: {
            if case .setDisplayInputSource(202, .hdmi1) = $0.action { return true }
            return false
        }))
    }
}
