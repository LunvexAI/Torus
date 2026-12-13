import XCTest
import Foundation
@testable import TorusCore

final class SettingsNavigationRedesignTests: XCTestCase {
    func testFourGroupsPartitionAllEightChannelsCompletely() {
        let grouped = OmniSettingsSidebarGroup.allCases.flatMap { $0.channels }
        XCTAssertEqual(grouped.count, 8, "重构后应由 4 个侧栏分组完整承接全部 8 大设置频道")
        XCTAssertEqual(Set(grouped), Set(OmniSettingsChannel.allCases), "4 个分组频道的并集应严格等于全部频道集合")
        XCTAssertEqual(OmniSettingsSidebarGroup.allCases.count, 4)
        XCTAssertEqual(OmniSettingsChannel.automationAndAI.showsAIBadge, true)
        XCTAssertEqual(OmniSettingsChannel.generalAndAbout.showsAIBadge, false)
    }

    func testGlobalSearchReturnsExpectedChannelAndSegment() {
        let dictionary: [String: String] = [
            "settings.section.primaryIconStyle": "菜单栏与程序坞主图标样式",
            "settings.hint.primaryIconStyle": "切换双豁口方环与经典微环",
            "settings.section.localPlugin": "本地 JSON 图标插件（只读沙箱）",
            "settings.hint.localPlugin": "自定义菜单栏 JSON 胶囊",
            "settings.ai.sectionTitle": "Apple Intelligence 设备端智能",
            "settings.ai.hint": "本地模型与快捷指令",
            "settings.panel.section.scroll": "菜单栏图标滚轮音量控制",
            "settings.hint.panelScroll": "默认关闭防误触",
            "settings.battery.section.chargeLimit": "硬件电池充电保护（Apple Silicon）",
            "settings.hint.chargeLimit": "80% 充电上限",
            "settings.section.displays": "外接显示器 DDC/CI",
            "settings.hint.displays": "亮度调节与 BetterDisplay",
            "settings.general.section.hotKeys": "全局快捷键",
            "settings.hint.hotKeys": "唤起面板与剪贴板",
            "settings.channel.menuBarAndIcons": "菜单栏与图标",
            "settings.channel.themeAndConsole": "主题与控制台",
            "settings.channel.powerAndAwake": "电源与防休眠",
            "settings.channel.hardwareAndNetwork": "外设、显示与网络",
            "settings.channel.performanceAndSensors": "性能与传感器",
            "settings.channel.clipboard": "剪贴板",
            "settings.channel.automationAndAI": "场景、自动化与 AI",
            "settings.channel.generalAndAbout": "通用、快捷键与关于",
            "settings.seg.primaryIcon": "主图标",
            "settings.seg.console": "弹窗与面板",
            "settings.seg.displays": "外接显示器",
            "settings.seg.aiAndPlugins": "Apple 智能与插件",
            "settings.seg.sysHotKeys": "快捷键中心"
        ]
        let loc: (String) -> String = { dictionary[$0] ?? $0 }

        XCTAssertTrue(OmniSettingsSearchEngine.search("   ", localize: loc).isEmpty)

        let jsonHits = OmniSettingsSearchEngine.search("JSON", localize: loc)
        XCTAssertEqual(jsonHits.first?.channel, .automationAndAI)
        XCTAssertEqual(jsonHits.first?.segmentID, OmniSettingsAutomationAISegment.aiAndPlugins.rawValue)

        let aiHits = OmniSettingsSearchEngine.search("AI", localize: loc)
        XCTAssertTrue(aiHits.contains(where: { $0.channel == .automationAndAI && $0.segmentID == OmniSettingsAutomationAISegment.aiAndPlugins.rawValue }))

        let scrollHits = OmniSettingsSearchEngine.search("滚轮 音量", localize: loc)
        XCTAssertEqual(scrollHits.first?.channel, .themeAndConsole)
        XCTAssertEqual(scrollHits.first?.segmentID, OmniSettingsThemeConsoleSegment.console.rawValue)

        let ddcHits = OmniSettingsSearchEngine.search("DDC", localize: loc)
        XCTAssertEqual(ddcHits.first?.channel, .hardwareAndNetwork)
        XCTAssertEqual(ddcHits.first?.segmentID, OmniSettingsHardwareNetworkSegment.displays.rawValue)

        let limitHits = OmniSettingsSearchEngine.search("充电上限", localize: loc)
        XCTAssertEqual(limitHits.first?.channel, .powerAndAwake)

        let hotKeyHits = OmniSettingsSearchEngine.search("快捷键", localize: loc)
        XCTAssertTrue(hotKeyHits.contains(where: { $0.channel == .generalAndAbout && $0.segmentID == OmniSettingsGeneralAboutSegment.hotKeys.rawValue }))
    }

    func testAllSearchCatalogSegmentIDsAreValid() {
        for item in OmniSettingsSearchEngine.catalog {
            guard let segID = item.segmentID else { continue }
            switch item.channel {
            case .menuBarAndIcons:
                XCTAssertNotNil(OmniSettingsMenuBarSegment(rawValue: segID), "Invalid segment \(segID) for menuBarAndIcons")
            case .themeAndConsole:
                XCTAssertNotNil(OmniSettingsThemeConsoleSegment(rawValue: segID), "Invalid segment \(segID) for themeAndConsole")
            case .hardwareAndNetwork:
                XCTAssertNotNil(OmniSettingsHardwareNetworkSegment(rawValue: segID), "Invalid segment \(segID) for hardwareAndNetwork")
            case .clipboard:
                XCTAssertNotNil(OmniSettingsClipboardSegment(rawValue: segID), "Invalid segment \(segID) for clipboard")
            case .automationAndAI:
                XCTAssertNotNil(OmniSettingsAutomationAISegment(rawValue: segID), "Invalid segment \(segID) for automationAndAI")
            case .generalAndAbout:
                XCTAssertNotNil(OmniSettingsGeneralAboutSegment(rawValue: segID), "Invalid segment \(segID) for generalAndAbout")
            case .powerAndAwake, .performanceAndSensors:
                XCTFail("Single-pane channel \(item.channel.rawValue) should not declare segmentID \(segID)")
            }
        }
    }

    func testLocalizationFilesContainNoStaleSettingsNavigationPaths() throws {
        let fileStr = #filePath as NSString
        let testsDir = (fileStr.deletingLastPathComponent as NSString).deletingLastPathComponent
        let packageRoot = (testsDir as NSString).deletingLastPathComponent
        let locDir = (packageRoot as NSString).appendingPathComponent("Sources/Torus/Localization")

        let staleByLanguage: [String: [String]] = [
            "zh-Hans": [
                "设置 → 图标与胶囊",
                "设置 → 面板与监控",
                "设置 → 硬件与控制",
                "设置 → 电池与功耗",
                "面板与监控 ->",
                "4 栏设置"
            ],
            "en": [
                "Settings → Panel & Monitors",
                "Settings → Battery & Power",
                "Settings → Icons & Capsules",
                "Settings -> Hardware & Controls",
                "Settings > Icons & Capsules",
                "Panels & Monitoring ->",
                "4-tab settings"
            ]
        ]

        for (lang, forbiddenStrings) in staleByLanguage {
            let path = (locDir as NSString).appendingPathComponent("\(lang).lproj/Localizable.strings")
            let content = try String(contentsOfFile: path, encoding: .utf8)
            for forbidden in forbiddenStrings {
                XCTAssertFalse(
                    content.contains(forbidden),
                    "\(lang).lproj/Localizable.strings 仍残留已废弃的旧设置路径文案：\(forbidden)"
                )
            }
        }
    }
}
