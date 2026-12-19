import XCTest
import Foundation
@testable import TorusCore
import TorusHardwareBridge
#if canImport(AppKit)
import AppKit
#endif


final class PreferencesAndLocalizationTests: XCTestCase {

    // MARK: - P1: 偏好设置持久化往返测试 (OB-M3-04)
    func testPreferencesStoreRoundTrip() async {
        let store = OmniPreferencesStore()
        let suite = "test.torus.prefs.roundtrip.\(UUID().uuidString)"
        var prefs = OmniPreferencesStore.Preferences()
        prefs.failsafeBatteryThresholdPercent = 25
        prefs.lowBatteryPeripheralAlertThresholdPercent = 12
        prefs.showInDock = true

        await store.save(prefs, suiteName: suite)
        let loaded = await store.load(suiteName: suite)

        XCTAssertEqual(loaded.failsafeBatteryThresholdPercent, 25)
        XCTAssertEqual(loaded.lowBatteryPeripheralAlertThresholdPercent, 12)
        XCTAssertTrue(loaded.showInDock)
        XCTAssertEqual(loaded, prefs)
    }

    // MARK: - P2: 本地化对等测试 (LocalizationParityTests)
    /// 校验全部支持语言（5 语）的 Localizable.strings 与 InfoPlist.strings 必须声明完全相同的键集合，杜绝翻译键漂移/缺失。
    func testLocalizationKeyParity() throws {
        let fileStr = #filePath as NSString
        let level1 = fileStr.deletingLastPathComponent          // .../Tests/TorusCoreTests
        let level2 = (level1 as NSString).deletingLastPathComponent // .../Tests
        let packageRoot = (level2 as NSString).deletingLastPathComponent // 仓库根
        let localizationDir = (packageRoot as NSString).appendingPathComponent("Sources/Torus/Localization")
        let configDir = (packageRoot as NSString).appendingPathComponent("Config")

        let languages = ["zh-Hans", "zh-Hant", "en", "ja", "ko"]
        let baseLocPath = (localizationDir as NSString).appendingPathComponent("zh-Hans.lproj/Localizable.strings")
        let baseLocKeys = try Self.parseLocalizationKeys(at: baseLocPath)
        XCTAssertFalse(baseLocKeys.isEmpty, "zh-Hans Localizable.strings 不应为空")

        let basePlistPath = (configDir as NSString).appendingPathComponent("zh-Hans.lproj/InfoPlist.strings")
        let basePlistKeys = try Self.parseLocalizationKeys(at: basePlistPath)
        XCTAssertFalse(basePlistKeys.isEmpty, "zh-Hans InfoPlist.strings 不应为空")

        for lang in languages.dropFirst() {
            let locPath = (localizationDir as NSString).appendingPathComponent("\(lang).lproj/Localizable.strings")
            let locKeys = try Self.parseLocalizationKeys(at: locPath)
            XCTAssertFalse(locKeys.isEmpty, "\(lang) Localizable.strings 不应为空")
            XCTAssertEqual(locKeys, baseLocKeys, "\(lang) 与 zh-Hans 的 Localizable.strings 键集合必须完全一致")

            let plistPath = (configDir as NSString).appendingPathComponent("\(lang).lproj/InfoPlist.strings")
            let plistKeys = try Self.parseLocalizationKeys(at: plistPath)
            XCTAssertFalse(plistKeys.isEmpty, "\(lang) InfoPlist.strings 不应为空")
            XCTAssertEqual(plistKeys, basePlistKeys, "\(lang) 与 zh-Hans 的 InfoPlist.strings 键集合必须完全一致")
        }
    }

    private static func parseLocalizationKeys(at path: String) throws -> Set<String> {
        let content = try String(contentsOfFile: path, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #""([^"]+)"\s*="#)
        let range = NSRange(content.startIndex..., in: content)
        var keys = Set<String>()
        for match in regex.matches(in: content, range: range) {
            if let keyRange = Range(match.range(at: 1), in: content) {
                keys.insert(String(content[keyRange]))
            }
        }
        return keys
    }
    // MARK: - OB-L10N-01: 跟随系统语言解析回归测试
    // 场景：系统为 zh-Hans-US，而 SwiftPM 把 zh-Hans.lproj 小写化为 zh-hans.lproj，
    // Foundation 自动匹配失败会静默回退 en.lproj（用户反馈「系统是中文却显示英文」）。

    func testLanguageResolverMatchesSystemChineseToLowercasedBundleDir() {
        let available = ["zh-hans", "en"]
        XCTAssertEqual(
            OmniLanguageResolver.resolve(preferredLanguages: ["zh-Hans-US"], availableLocalizations: available),
            "zh-hans",
            "系统语言 zh-Hans-US 必须命中被 SwiftPM 小写化的 zh-hans.lproj"
        )
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["zh-Hans"], availableLocalizations: available), "zh-hans")
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["zh_Hans_CN"], availableLocalizations: available), "zh-hans")
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["en-US"], availableLocalizations: available), "en")
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["en"], availableLocalizations: available), "en")
    }

    func testLanguageResolverHandlesExplicitOverrideAndFallback() {
        let available = ["zh-hans", "en"]
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["zh-Hans"], availableLocalizations: available), "zh-hans")
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["en"], availableLocalizations: available), "en")
        // 繁体/地区变体按语言主码兜底到简体中文，而不是掉回英文
        XCTAssertEqual(OmniLanguageResolver.resolve(preferredLanguages: ["zh-Hant-TW"], availableLocalizations: available), "zh-hans")
        // 完全不支持的语言返回 nil，交由调用方决定回退策略
        XCTAssertNil(OmniLanguageResolver.resolve(preferredLanguages: ["fr-FR"], availableLocalizations: available))
        XCTAssertNil(OmniLanguageResolver.resolve(preferredLanguages: ["zh-Hans"], availableLocalizations: []))
    }

    func testLanguageResolverNormalizeAndCandidates() {
        XCTAssertEqual(OmniLanguageResolver.normalize("zh_Hans_CN"), "zh-hans-cn")
        XCTAssertEqual(OmniLanguageResolver.candidates(for: "zh-Hans-US"), ["zh-hans-us", "zh-hans", "zh"])
        // 资源目录名大小写异常时仍能命中，且返回目录原名供 path(forResource:) 使用
        XCTAssertEqual(
            OmniLanguageResolver.resolve(preferredLanguages: ["zh-Hans"], availableLocalizations: ["ZH-Hans", "en"]),
            "ZH-Hans"
        )
    }
    // MARK: - OB-ORDER-01: 面板模块自由排序纯函数 OmniPopupSectionOrder

    func testNormalizedEmptyInputReturnsAllCases() {
        XCTAssertEqual(
            OmniPopupSectionOrder.normalized([]),
            OmniPopupSection.defaultOrder,
            "空持久化列表应回退为默认全序"
        )
        XCTAssertEqual(
            OmniPopupSection.defaultOrder,
            [.systemVitals, .awake, .volume, .network, .vpn, .inputSource, .battery, .audioInput, .bluetooth, .systemControls, .clipboard]
        )
        XCTAssertEqual(
            OmniPopupSection.defaultEnabledSections,
            [.systemVitals, .awake, .volume, .network, .vpn, .inputSource, .battery, .audioInput, .bluetooth, .systemControls]
        )
        XCTAssertFalse(OmniPopupSection.defaultEnabledSections.contains(.clipboard))
        XCTAssertFalse(OmniSceneState().enabledPopupSections.contains(.clipboard))
    }

    func testNormalizedDropsUnknownsAndDeduplicatesKeepingFirstOccurrence() {
        // 11 个合法 case 全部出现，但顺序打乱并混入未知字符串与重复项。
        // 因为已凑齐全集，结果不含「补齐」部分，可纯粹校验丢弃/去重/首现顺序。
        let input = [
            "battery", "ghostModule", "volume", "awake", "battery",
            "network", "vpn", "___", "bluetooth", "audioInput",
            "inputSource", "systemControls", "clipboard", "systemVitals", "awake"
        ]
        let normalized = OmniPopupSectionOrder.normalized(input)
        XCTAssertEqual(
            normalized,
            [.battery, .volume, .awake, .network, .vpn, .bluetooth, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals],
            "未知值丢弃、重复项仅保留首次出现的位置"
        )
        XCTAssertEqual(normalized.count, OmniPopupSection.allCases.count, "结果必须是恰含每个 case 一次的全序")
        XCTAssertEqual(Set(normalized), Set(OmniPopupSection.allCases))
    }

    func testNormalizedAppendsMissingCasesInAllCasesOrder() {
        // 仅给两个合法值，其余缺失项必须按 defaultOrder 默认顺序追加在末尾。
        let normalized = OmniPopupSectionOrder.normalized(["inputSource", "awake"])
        XCTAssertEqual(
            normalized,
            [.inputSource, .awake, .systemVitals, .volume, .network, .vpn, .battery, .audioInput, .bluetooth, .systemControls, .clipboard],
            "显式给出的顺序保持不变，缺失项按 defaultOrder 默认顺序补在后面"
        )
        // 反序的完整输入应原样保留（本身就是全序，无补齐）。
        let reversed = Array(OmniPopupSection.allCases.reversed())
        XCTAssertEqual(OmniPopupSectionOrder.normalized(reversed.map(\.rawValue)), reversed)
    }

    func testVisibleFiltersHiddenPreservingFullOrder() {
        let full: [OmniPopupSection] = [
            .network, .awake, .battery, .vpn, .bluetooth, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals
        ]
        XCTAssertEqual(
            OmniPopupSectionOrder.visible(full, hidden: [.awake, .vpn, .inputSource]),
            [.network, .battery, .bluetooth, .volume, .audioInput, .systemControls, .clipboard, .systemVitals],
            "应在完整全序基础上过滤隐藏项并保持剩余项的相对位置"
        )
        XCTAssertEqual(OmniPopupSectionOrder.visible(full, hidden: []), full, "无隐藏项时恒等")
        XCTAssertTrue(
            OmniPopupSectionOrder.visible(full, hidden: Set(full)).isEmpty,
            "全部隐藏时渲染顺序为空"
        )
    }

    func testMovingBySectionAndOffsetMovesUpDownAndNoOps() {
        let order = Array(OmniPopupSection.allCases)
        // 下移 +1：network(index 2) → index 3
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, section: .network, offset: 1),
            [.awake, .battery, .vpn, .network, .bluetooth, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
        // 上移 -1：network(index 2) → index 1
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, section: .network, offset: -1),
            [.awake, .network, .battery, .vpn, .bluetooth, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
        // 跨多格下移 +2：awake(index 0) → index 2
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, section: .awake, offset: 2),
            [.battery, .network, .awake, .vpn, .bluetooth, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
        // 边界 / 零位移 / 越界 → 原样返回
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, section: .awake, offset: -1), order)
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, section: .systemVitals, offset: 1), order)
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, section: .awake, offset: 99), order)
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, section: .network, offset: -99), order)
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, section: .battery, offset: 0), order)
        // 不存在的 section → 原样返回
        let partial: [OmniPopupSection] = [.awake, .battery, .network]
        XCTAssertEqual(OmniPopupSectionOrder.moving(partial, section: .vpn, offset: 1), partial)
    }

    func testMovingFromOffsetsSingleElementDownUpAndInvalid() {
        let order = Array(OmniPopupSection.allCases)
        // 下移：battery(offset 1) 拖到 toOffset 4 → 落到 index 3
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet(integer: 1), toOffset: 4),
            [.awake, .network, .vpn, .battery, .bluetooth, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
        // 上移：bluetooth(offset 4) 拖到 toOffset 1 → 落到 index 1
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet(integer: 4), toOffset: 1),
            [.awake, .bluetooth, .battery, .network, .vpn, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
        // toOffset 越界(>count)：钳制到末尾，等价于追加
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet(integer: 0), toOffset: 99),
            [.battery, .network, .vpn, .bluetooth, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals, .awake]
        )
        // 无效输入：空 IndexSet / 越界源索引 / 负 toOffset → 原样返回
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet(), toOffset: 3), order)
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet(integer: 99), toOffset: 3), order)
        XCTAssertEqual(OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet(integer: 1), toOffset: -1), order)
    }

    func testMovingFromOffsetsMultipleIndices() {
        let order = Array(OmniPopupSection.allCases)
        // 不连续多项作为有序块 [awake, network] 移到 toOffset 5：
        // 移除 0、2 后剩余 [battery, vpn, bluetooth, volume, audioInput, inputSource, ...]，
        // destination=5、其下有 2 个被移除项 → insertIndex=3。
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet([0, 2]), toOffset: 5),
            [.battery, .vpn, .bluetooth, .awake, .network, .volume, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
        // 连续两项上移：bluetooth(4)+volume(5) 移到 toOffset 1，块内顺序保持 [bluetooth, volume]
        XCTAssertEqual(
            OmniPopupSectionOrder.moving(order, fromOffsets: IndexSet([4, 5]), toOffset: 1),
            [.awake, .bluetooth, .volume, .battery, .network, .vpn, .audioInput, .inputSource, .systemControls, .clipboard, .systemVitals]
        )
    }

    func testRawValuesRoundTripThroughNormalizedIsIdentity() {
        let full = Array(OmniPopupSection.allCases)
        let raw = OmniPopupSectionOrder.rawValues(full)
        XCTAssertEqual(raw, full.map(\.rawValue))
        XCTAssertEqual(OmniPopupSectionOrder.normalized(raw), full)

        // 任意自定义全序（完整排列）往返后必须保持原序不变。
        let custom: [OmniPopupSection] = [
            .network, .awake, .inputSource, .battery, .vpn, .bluetooth, .volume, .audioInput, .systemVitals, .clipboard, .systemControls
        ]
        XCTAssertEqual(OmniPopupSectionOrder.normalized(OmniPopupSectionOrder.rawValues(custom)), custom)
    }

    // MARK: - OB-ORDER-02: 面板模块排序偏好持久化 · 旧 JSON 兼容与往返

    /// 旧版磁盘 JSON 不含两个新增排序字段，必须靠自定义 decoder 回落为空数组，
    /// 且不得因此丢弃用户已保存的其它偏好（语言 / 阈值 / 槽位映射）。
    func testPreferencesDecodeLegacyJSONWithoutSectionOrderFields() throws {
        let original = OmniPreferencesStore.Preferences(
            failsafeBatteryThresholdPercent: 33,
            preferredLanguage: "en"
        )
        let data = try JSONEncoder().encode(original)

        let jsonObject = try JSONSerialization.jsonObject(with: data)
        var json = try XCTUnwrap(jsonObject as? [String: Any])
        json.removeValue(forKey: "popupSectionOrderRawValues")
        json.removeValue(forKey: "enabledPopupSectionRawValues")
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.Preferences.self,
            from: legacyData
        )
        XCTAssertTrue(decoded.popupSectionOrderRawValues.isEmpty,
            "旧 JSON 缺键时全序字段应回落为空数组")
        XCTAssertTrue(decoded.enabledPopupSectionRawValues.isEmpty,
            "旧 JSON 缺键时可见集合字段应回落为空数组")
        XCTAssertEqual(decoded.preferredLanguage, "en",
            "自定义 decoder 必须保留旧 JSON 里已保存的语言偏好")
        XCTAssertEqual(decoded.failsafeBatteryThresholdPercent, 33,
            "自定义 decoder 必须保留旧 JSON 里已保存的阈值，而非回退到默认值")
    }

    func testPreferencesSectionOrderRoundTrip() throws {
        let original = OmniPreferencesStore.Preferences(
            preferredLanguage: "zh-Hans",
            popupSectionOrderRawValues: ["network", "battery", "vpn", "awake"],
            enabledPopupSectionRawValues: ["network", "battery"]
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.Preferences.self,
            from: data
        )
        XCTAssertEqual(decoded, original,
            "含非空排序字段的 Preferences 编码后再解码必须逐字段相等")
    }
    // MARK: - OB-APPEAR-01: 外观快照持久化 · Dock 判重字段 · 旧 JSON 兼容

    /// 旧版磁盘 JSON 根本没有 appearance 键，合成 decoder 会 throw 并被 load() 的 try? 吞掉，
    /// 从而静默丢弃用户已保存的全部偏好；这里回落为默认快照且保留其它字段。
    func testPreferencesDecodeLegacyJSONWithoutAppearanceField() throws {
        let original = OmniPreferencesStore.Preferences(preferredLanguage: "en")
        let data = try JSONEncoder().encode(original)

        let jsonObject = try JSONSerialization.jsonObject(with: data)
        var json = try XCTUnwrap(jsonObject as? [String: Any])
        json.removeValue(forKey: "appearance")
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.Preferences.self,
            from: legacyData
        )
        XCTAssertEqual(decoded.appearance, OmniPreferencesStore.AppearancePreferences(),
            "旧 JSON 缺 appearance 键时应回落为默认外观快照")
        XCTAssertEqual(decoded.preferredLanguage, "en",
            "缺 appearance 键时不得丢弃已保存的语言偏好")
    }
    /// 端到端：外观快照必须真的能经 UserDefaults 存下并读回，
    /// 否则「设置生效」只在本次进程内成立、重启即丢。
    func testPreferencesStorePersistsAppearancePreferences() async throws {
        let suite = "com.torus.tests.appearance.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            throw XCTSkip("无法创建临时 UserDefaults suite")
        }
        defer { defaults.removePersistentDomain(forName: suite) }

        let appearance = OmniPreferencesStore.AppearancePreferences(
            iconPlacement: .dock,
            iconSizePt: 30,
            dockBackgroundStyle: .dark,
            volumeIndicatorStyle: .arc,
            usesBluetoothAudioIconTakeover: true
        )
        let store = OmniPreferencesStore()
        await store.save(
            OmniPreferencesStore.Preferences(preferredLanguage: "zh-Hans", appearance: appearance),
            suiteName: suite
        )
        let loaded = await store.load(suiteName: suite)
        XCTAssertEqual(loaded.appearance, appearance,
            "外观设置必须能经 UserDefaults 完整往返")
        XCTAssertEqual(loaded.preferredLanguage, "zh-Hans",
            "新增外观字段不得影响已有语言偏好")
    }

    // MARK: - OB-ONBOARD-01: 首次启动授权引导完成标志 · 旧 JSON 兼容与往返

    /// 旧版磁盘 JSON 不含 hasCompletedOnboarding 键，合成 decoder 会 throw 并被 load() 的 try? 吞掉，
    /// 从而静默丢弃用户已保存的全部偏好；这里回落为 false 且保留其它字段。
    func testPreferencesDecodeLegacyJSONWithoutOnboardingFlag() throws {
        let original = OmniPreferencesStore.Preferences(
            preferredLanguage: "en",
            appearance: OmniPreferencesStore.AppearancePreferences(dockBackgroundStyle: .dark)
        )
        let data = try JSONEncoder().encode(original)

        let jsonObject = try JSONSerialization.jsonObject(with: data)
        var json = try XCTUnwrap(jsonObject as? [String: Any])
        json.removeValue(forKey: "hasCompletedOnboarding")
        let legacyData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.Preferences.self,
            from: legacyData
        )
        XCTAssertFalse(decoded.hasCompletedOnboarding,
            "旧 JSON 缺键时引导完成标志应回落到 false（首次启动必须显示引导）")
        XCTAssertEqual(decoded.preferredLanguage, "en",
            "缺引导标志键时不得丢弃已保存的语言偏好")
        XCTAssertEqual(decoded.appearance.dockBackgroundStyle, .dark,
            "缺引导标志键时不得丢弃已保存的外观设置")
    }

    func testPreferencesOnboardingFlagRoundTrip() throws {
        let original = OmniPreferencesStore.Preferences(hasCompletedOnboarding: true)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.Preferences.self,
            from: data
        )
        XCTAssertEqual(decoded, original,
            "含引导完成标志的 Preferences 编码后再解码必须逐字段相等")
        XCTAssertTrue(decoded.hasCompletedOnboarding,
            "用户完成引导后标志必须持久化为 true")
    }

    func testOnboardingGateRules() {
        // 首次安装（未完成引导）：无论系统权限如何都必须弹出新手引导
        XCTAssertTrue(
            OmniOnboardingGate.needsOnboardingAtBoot(hasCompletedOnboarding: false, bluetoothGranted: false)
        )
        XCTAssertTrue(
            OmniOnboardingGate.needsOnboardingAtBoot(hasCompletedOnboarding: false, bluetoothGranted: true)
        )
        XCTAssertTrue(
            OmniOnboardingGate.shouldPresentOnboarding(
                hasCompletedOnboarding: false,
                bluetoothGranted: true,
                wifiLocationGranted: true,
                hasReceivedLocationStatus: true
            )
        )

        // 已完成引导后即使覆盖安装导致系统 TCC 权限重置，也不再强行重走整套新手引导
        XCTAssertFalse(
            OmniOnboardingGate.needsOnboardingAtBoot(hasCompletedOnboarding: true, bluetoothGranted: false)
        )
        XCTAssertFalse(
            OmniOnboardingGate.shouldPresentOnboarding(
                hasCompletedOnboarding: true,
                bluetoothGranted: false,
                wifiLocationGranted: true,
                hasReceivedLocationStatus: true
            )
        )

        // 已完成引导 + 定位未授权：由控制台/设置页原地引导，不重弹新手引导窗
        XCTAssertFalse(
            OmniOnboardingGate.shouldPresentOnboarding(
                hasCompletedOnboarding: true,
                bluetoothGranted: true,
                wifiLocationGranted: false,
                hasReceivedLocationStatus: false
            )
        )
        XCTAssertFalse(
            OmniOnboardingGate.shouldPresentOnboarding(
                hasCompletedOnboarding: true,
                bluetoothGranted: true,
                wifiLocationGranted: false,
                hasReceivedLocationStatus: true
            )
        )

        // 已完成引导 + 双权限已授：不弹出引导
        XCTAssertFalse(
            OmniOnboardingGate.needsOnboardingAtBoot(hasCompletedOnboarding: true, bluetoothGranted: true)
        )
        XCTAssertFalse(
            OmniOnboardingGate.shouldPresentOnboarding(
                hasCompletedOnboarding: true,
                bluetoothGranted: true,
                wifiLocationGranted: true,
                hasReceivedLocationStatus: true
            )
        )

        // 本次会话主动跳过或完成：当前运行期不再重复弹出
        XCTAssertFalse(
            OmniOnboardingGate.shouldPresentOnboarding(
                hasCompletedOnboarding: false,
                bluetoothGranted: false,
                wifiLocationGranted: false,
                hasReceivedLocationStatus: true,
                dismissedInCurrentSession: true
            )
        )
    }
    // MARK: - OB-BT-AUTH-01: 真实蓝牙 TCC 授权状态机（杜绝点击“不允许”后误判为已授权）

    func testBluetoothAuthorizationIsGrantedOnlyForAllowedAlways() {
        XCTAssertTrue(OmniBluetoothAuthorization.allowedAlways.isGranted)
        XCTAssertFalse(OmniBluetoothAuthorization.notDetermined.isGranted, "未决定状态绝不能判定为已授权")
        XCTAssertFalse(OmniBluetoothAuthorization.denied.isGranted, "用户点击『不允许』(.denied) 时绝不能误判为已授权")
        XCTAssertFalse(OmniBluetoothAuthorization.restricted.isGranted, "受限状态 (.restricted) 绝不能误判为已授权")
    }

    func testBluetoothRequestResolverRoutesCorrectlyForEachState() {
        // 首次未决定：弹系统蓝牙授权框
        XCTAssertEqual(
            OmniBluetoothRequestResolver.resolve(authorization: .notDetermined, hasRequested: false),
            .requested
        )
        // 已发起过一次但仍未决定：改为打开系统隐私设置，避免卡死
        XCTAssertEqual(
            OmniBluetoothRequestResolver.resolve(authorization: .notDetermined, hasRequested: true),
            .openSettings
        )
        // 用户点击“不允许”或系统受限：直接打开系统蓝牙隐私设置
        XCTAssertEqual(
            OmniBluetoothRequestResolver.resolve(authorization: .denied, hasRequested: false),
            .openSettings
        )
        XCTAssertEqual(
            OmniBluetoothRequestResolver.resolve(authorization: .restricted, hasRequested: false),
            .openSettings
        )
        // 已授权：无需再次弹窗
        XCTAssertEqual(
            OmniBluetoothRequestResolver.resolve(authorization: .allowedAlways, hasRequested: false),
            .notNeeded
        )
    }

    func testBluetoothPrivacySystemSettingsRouteIncludesExtensionAndFallback() {
        let candidates = OmniSystemSettingsRoute.candidates(
            for: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
        )
        XCTAssertEqual(candidates.count, 2)
        XCTAssertTrue(candidates[0].contains("PrivacySecurity.extension?Privacy_Bluetooth"))
        XCTAssertTrue(candidates[1].contains("preference.security?Privacy_Bluetooth"))
    }
    func testInputSourceShortLabelReflectsCapsLockState() {
        let lowerABC = OmniSystemHardwareBridge.makeInputSourceShortLabel(
            id: "com.apple.keylayout.ABC",
            name: "ABC",
            languages: ["en"],
            capsLockEnabled: false
        )
        let upperABC = OmniSystemHardwareBridge.makeInputSourceShortLabel(
            id: "com.apple.keylayout.ABC",
            name: "ABC",
            languages: ["en"],
            capsLockEnabled: true
        )
        let pinyin = OmniSystemHardwareBridge.makeInputSourceShortLabel(
            id: "com.apple.inputmethod.SCIM.ITABC",
            name: "简体拼音",
            languages: ["zh-Hans"],
            capsLockEnabled: false
        )
        XCTAssertEqual(lowerABC, "a")
        XCTAssertEqual(upperABC, "A")
        XCTAssertEqual(pinyin, "简")
        let traditional = OmniSystemHardwareBridge.makeInputSourceShortLabel(
            id: "com.apple.inputmethod.TCIM.Pinyin",
            name: "繁体拼音",
            languages: ["zh-Hant"],
            capsLockEnabled: false
        )
        let zhong = OmniSystemHardwareBridge.makeInputSourceShortLabel(
            id: "com.apple.inputmethod.SCIM.ITABC",
            name: "简体拼音",
            languages: ["zh-Hans"],
            capsLockEnabled: false,
            usesZhongForPinyin: true
        )
        XCTAssertEqual(traditional, "繁")
        XCTAssertEqual(zhong, "中")
    }
    func testNewAppearancePreferencesSurviveOldJSON() throws {
        let json = #"{"iconPlacement":"both","iconSizePt":24}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.AppearancePreferences.self,
            from: json
        )
        XCTAssertEqual(decoded.scrollWheelStepPercent, 10)
        XCTAssertFalse(decoded.usesZhongForPinyinLabel)
        XCTAssertTrue(decoded.confirmsWiFiPowerOff)
        XCTAssertEqual(decoded.hardwareRefreshIntervalSeconds, 10)
    }

    func testSettingsTransferRejectsUnknownSchemaAndRoundTrips() throws {
        var prefs = OmniPreferencesStore.Preferences()
        prefs.preferredLanguage = "zh-Hans"
        prefs.appearance.scrollWheelStepPercent = 12
        let document = OmniSettingsTransferDocument(
            preferences: prefs,
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let data = try OmniSettingsTransferDocument.encode(document)
        let decoded = try OmniSettingsTransferDocument.decode(data)
        XCTAssertEqual(decoded.preferences.preferredLanguage, "zh-Hans")
        XCTAssertEqual(decoded.preferences.appearance.scrollWheelStepPercent, 12)

        let oversized = Data(count: OmniSettingsTransferDocument.maximumByteCount + 1)
        XCTAssertThrowsError(try OmniSettingsTransferDocument.decode(oversized))
        let wrongSchema = #"{"schemaVersion":9,"exportedAt":"2026-11-20T00:00:00Z","appVersion":"2","preferences":{}}"#
            .data(using: .utf8)!
        XCTAssertThrowsError(try OmniSettingsTransferDocument.decode(wrongSchema))
    }
    func testAppearancePreferencesDecodeLegacyJSONWithoutNewSettingsKeys() throws {
        let original = OmniPreferencesStore.AppearancePreferences(iconSizePt: 30)
        let data = try JSONEncoder().encode(original)
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in [
            "usesStatusBasedArcColor", "wifiIconScalePercent", "bluetoothIconScalePercent",
            "prefersNetworkIssueOverBluetoothIcon", "alwaysExpandsAudioDeviceList",
            "hardwareRefreshIntervalSeconds"
        ] {
            json.removeValue(forKey: key)
        }
        let legacyData = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.AppearancePreferences.self,
            from: legacyData
        )
        XCTAssertEqual(decoded.iconSizePt, 30, "旧 JSON 不得丢弃已保存的图标大小")
        XCTAssertTrue(decoded.usesStatusBasedArcColor)
        XCTAssertEqual(decoded.wifiIconScalePercent, 100)
        XCTAssertEqual(decoded.bluetoothIconScalePercent, 100)
        XCTAssertTrue(decoded.prefersNetworkIssueOverBluetoothIcon)
        XCTAssertFalse(decoded.alwaysExpandsAudioDeviceList)
        XCTAssertEqual(decoded.hardwareRefreshIntervalSeconds, 10)
    }

    func testAppearancePreferencesClampsNewFieldsOnRestore() {
        let snapshot = OmniPreferencesStore.AppearancePreferences(
            usesStatusBasedArcColor: false,
            wifiIconScalePercent: 999,
            bluetoothIconScalePercent: -5,
            prefersNetworkIssueOverBluetoothIcon: false,
            alwaysExpandsAudioDeviceList: true,
            hardwareRefreshIntervalSeconds: 1
        )
        var scene = OmniSceneState()
        snapshot.apply(to: &scene)
        XCTAssertEqual(scene.wifiIconScalePercent, 180)
        XCTAssertEqual(scene.bluetoothIconScalePercent, 100)
        XCTAssertEqual(scene.hardwareRefreshIntervalSeconds, 5)
        XCTAssertTrue(scene.alwaysExpandsAudioDeviceList)
        XCTAssertFalse(scene.usesStatusBasedArcColor)
    }

    func testSceneStateClampsNewSettingsFieldsAndPersistsSnapshot() {
        let scene = OmniSceneState(
            usesStatusBasedArcColor: false,
            wifiIconScalePercent: 999,
            bluetoothIconScalePercent: 1,
            prefersNetworkIssueOverBluetoothIcon: false,
            alwaysExpandsAudioDeviceList: true,
            hardwareRefreshIntervalSeconds: 999
        )
        XCTAssertEqual(scene.wifiIconScalePercent, 180)
        XCTAssertEqual(scene.bluetoothIconScalePercent, 100)
        XCTAssertEqual(scene.hardwareRefreshIntervalSeconds, 60)
        let snapshot = OmniPreferencesStore.AppearancePreferences(scene: scene)
        XCTAssertEqual(snapshot.hardwareRefreshIntervalSeconds, 60)
        XCTAssertNotEqual(snapshot, OmniPreferencesStore.AppearancePreferences(),
            "新设置项必须进入外观快照，否则 refreshUI() 的判重会漏写盘")
    }

    // MARK: - 回归新增：应用内外观切换绝不卡死于深色模式

    @MainActor
    func testSystemAppearanceRoundTripDoesNotStickOnDark() throws {
        let suite = "com.torus.tests.systemAppearance.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            throw XCTSkip("无法创建临时 UserDefaults suite")
        }
        defer { defaults.removePersistentDomain(forName: suite) }

        // 模拟遗留错误写入的全局 AppleInterfaceStyle 字段，验证切换后会主动清理
        defaults.set("Dark", forKey: "AppleInterfaceStyle")
        defaults.set(true, forKey: "AppleInterfaceStyleSwitchesAutomatically")

        OmniSystemAppearance.dark.apply(defaults: defaults)
        XCTAssertEqual(OmniSystemAppearance.current(defaults: defaults), .dark)
        XCTAssertNil(defaults.object(forKey: "AppleInterfaceStyle"))
        XCTAssertNil(defaults.object(forKey: "AppleInterfaceStyleSwitchesAutomatically"))

        OmniSystemAppearance.system.apply(defaults: defaults)
        XCTAssertEqual(
            OmniSystemAppearance.current(defaults: defaults),
            .system,
            "切回 .system 后不得被遗留键锁死在 .dark"
        )

        OmniSystemAppearance.light.apply(defaults: defaults)
        XCTAssertEqual(OmniSystemAppearance.current(defaults: defaults), .light)
    }

    func testNewPreferencesFieldsSurviveLegacyJSON() throws {
        // 模拟不包含充电脉冲、多胶囊、反向滚轮和 Carbon 热键字段的历史 JSON
        let legacyJSON = """
        {
          "slotMapping": {
            "outerRing": "batteryOrAwakeCountdown",
            "centerFocal": "adaptiveNetworkOrAudioGlyph",
            "baseIndicator": "masterVolume"
          },
          "failsafeBatteryThresholdPercent": 28,
          "lowBatteryPeripheralAlertThresholdPercent": 15,
          "showInDock": false,
          "appearance": {
            "iconPlacement": "both",
            "iconSizePt": 22
          }
        }
        """
        let legacyData = Data(legacyJSON.utf8)
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.Preferences.self, from: legacyData)
        XCTAssertEqual(decodedLegacy.failsafeBatteryThresholdPercent, 28)
        XCTAssertEqual(decodedLegacy.appearance.accentTheme, .cobalt)
        XCTAssertEqual(decodedLegacy.appearance.panelSizePreset, .panoramic)
        XCTAssertFalse(decodedLegacy.appearance.showsChargingAnimation)
        XCTAssertFalse(decodedLegacy.appearance.invertsScrollWheelVolumeDirection)
        XCTAssertFalse(decodedLegacy.appearance.showsVitalsCapsule)
        XCTAssertFalse(decodedLegacy.appearance.showsFocusMicCapsule)
        XCTAssertNil(decodedLegacy.hotKeyTogglePanel)
        XCTAssertNil(decodedLegacy.hotKeyToggleAwake)
        XCTAssertNil(decodedLegacy.hotKeyToggleMicMute)

        // 验证新字段非默认值编码/解码往返完全一致
        let panelHotKey = OmniHotKeyCombo(keyCode: 31, modifiers: OmniHotKeyCombo.commandMask | OmniHotKeyCombo.optionMask)
        let awakeHotKey = OmniHotKeyCombo(keyCode: 0, modifiers: OmniHotKeyCombo.controlMask | OmniHotKeyCombo.optionMask)
        let micHotKey = OmniHotKeyCombo(keyCode: 46, modifiers: OmniHotKeyCombo.commandMask | OmniHotKeyCombo.shiftMask)
        let modern = OmniPreferencesStore.Preferences(
            hotKeyTogglePanel: panelHotKey,
            hotKeyToggleAwake: awakeHotKey,
            hotKeyToggleMicMute: micHotKey,
            appearance: OmniPreferencesStore.AppearancePreferences(
                iconSizePt: 26,
                accentTheme: .cobalt,
                panelSizePreset: .wide,
                showsChargingAnimation: true,
                invertsScrollWheelVolumeDirection: true,
                showsVitalsCapsule: true,
                showsFocusMicCapsule: true
            )
        )
        let encoded = try JSONEncoder().encode(modern)
        let decodedModern = try JSONDecoder().decode(OmniPreferencesStore.Preferences.self, from: encoded)
        XCTAssertEqual(decodedModern, modern)
        XCTAssertEqual(decodedModern.appearance.accentTheme, .cobalt)
        XCTAssertEqual(decodedModern.appearance.panelSizePreset, .wide)

        let mono = OmniPreferencesStore.AppearancePreferences(accentTheme: .mono, panelSizePreset: .compact)
        let decodedMono = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: JSONEncoder().encode(mono))
        XCTAssertEqual(decodedMono.accentTheme, .mono)
        XCTAssertEqual(decodedMono.panelSizePreset, .compact)
    }

    func testSectionOrderMovedToTargetIndexHandlesBounds() {
        let base = OmniPopupSection.allCases
        let movedDown = OmniPopupSectionOrder.moved(base, section: .awake, toIndex: 3)
        XCTAssertEqual(movedDown[3], .awake)
        XCTAssertEqual(movedDown.count, base.count)

        let movedUp = OmniPopupSectionOrder.moved(movedDown, section: .clipboard, toIndex: 0)
        XCTAssertEqual(movedUp[0], .clipboard)

        let clampedLow = OmniPopupSectionOrder.moved(base, section: .vpn, toIndex: -5)
        XCTAssertEqual(clampedLow[0], .vpn)

        let clampedHigh = OmniPopupSectionOrder.moved(base, section: .awake, toIndex: 999)
        XCTAssertEqual(clampedHigh.last, .awake)

        XCTAssertEqual(OmniPopupSectionOrder.moved(base, section: .awake, toIndex: 0), base)
        XCTAssertEqual(OmniPopupSectionOrder.moved([], section: .awake, toIndex: 0), [])
    }

    func testHotKeyComboDisplayFormatting() {
        let validCombo = OmniHotKeyCombo(
            keyCode: 31,
            modifiers: OmniHotKeyCombo.commandMask | OmniHotKeyCombo.optionMask
        )
        XCTAssertTrue(validCombo.isValid)
        XCTAssertEqual(validCombo.displayString, "⌥⌘O")

        let invalidNoMod = OmniHotKeyCombo(keyCode: 31, modifiers: 0)
        XCTAssertFalse(invalidNoMod.isValid)
    }

    func testTierOnePreferencesSurviveLegacyJSONAndRoundTrip() throws {
        let legacyJSON = #"{"iconPlacement":"dock","iconSizePt":24}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.rightClickAction, .contextMenu)
        XCTAssertTrue(decodedLegacy.enablesHoverToOpenPanel)
        XCTAssertEqual(decodedLegacy.hoverEnabledCapsules, Set(OmniMenuBarCapsuleKind.allCases))
        XCTAssertFalse(decodedLegacy.enablesScrollWheelVolumeControl)
        XCTAssertFalse(decodedLegacy.playsScrollWheelFeedbackSound)
        XCTAssertFalse(decodedLegacy.invertsScrollWheelVolumeDirection)
        XCTAssertEqual(decodedLegacy.batteryRefreshIntervalSeconds, 20)

        let explicitHoverDisabledJSON = #"{"enablesHoverToOpenPanel":false}"#.data(using: .utf8)!
        let decodedHoverDisabled = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: explicitHoverDisabledJSON)
        XCTAssertFalse(decodedHoverDisabled.enablesHoverToOpenPanel)
        XCTAssertTrue(decodedHoverDisabled.hoverEnabledCapsules.isEmpty)

        let modern = OmniPreferencesStore.AppearancePreferences(
            rightClickAction: .toggleWiFi,
            enablesHoverToOpenPanel: false,
            hoverEnabledCapsules: [.clipboard, .cpu],
            batteryRefreshIntervalSeconds: 45
        )
        let data = try JSONEncoder().encode(modern)
        let decodedModern = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        XCTAssertEqual(decodedModern, modern)
        XCTAssertFalse(decodedModern.enablesHoverToOpenPanel)
        XCTAssertEqual(decodedModern.hoverEnabledCapsules, [.clipboard, .cpu])

        var clampedScene = OmniSceneState()
        OmniPreferencesStore.AppearancePreferences(batteryRefreshIntervalSeconds: 999).apply(to: &clampedScene)
        XCTAssertEqual(clampedScene.batteryRefreshIntervalSeconds, 60)
    }

    func testPerIconHoverPreviewPolicyAndAllCapsulesPersistence() throws {
        var scene = OmniSceneState()
        XCTAssertTrue(scene.isHoverPreviewEnabled(for: .primary))
        XCTAssertEqual(scene.hoverEnabledCapsules, Set(OmniMenuBarCapsuleKind.allCases))
        XCTAssertFalse(scene.enablesScrollWheelVolumeControl)
        XCTAssertFalse(scene.playsScrollWheelFeedbackSound)
        XCTAssertFalse(scene.invertsScrollWheelVolumeDirection)

        for kind in OmniMenuBarCapsuleKind.optionalKinds {
            XCTAssertTrue(scene.isHoverPreviewEnabled(for: kind), "Optional capsule \(kind.rawValue) should default hover on")
        }
        XCTAssertEqual(OmniMenuBarCapsuleKind.allOrderedForSettings.count, OmniMenuBarCapsuleKind.allCases.count)
        XCTAssertEqual(OmniMenuBarCapsuleKind.allOrderedForSettings.first, .primary)

        XCTAssertEqual(
            OmniHoverPreviewPolicy.switchDelayNanoseconds(currentPreview: nil),
            OmniHoverPreviewPolicy.initialOpenDelayNanoseconds
        )
        XCTAssertEqual(
            OmniHoverPreviewPolicy.switchDelayNanoseconds(currentPreview: .primary),
            OmniHoverPreviewPolicy.switchCapsuleDelayNanoseconds
        )

        // 悬停预览离场防抖判定：处于面板热区或保护态立即归零，连续离开达到阈值后才自动收起
        XCTAssertEqual(OmniHoverPreviewPolicy.outsideDismissTickThreshold, 2)
        var ticks = OmniHoverPreviewPolicy.nextOutsideTickCount(current: 0, isPointerInsideOrProtected: false)
        XCTAssertEqual(ticks, 1)
        XCTAssertFalse(OmniHoverPreviewPolicy.shouldDismissHoverPreview(outsideTicks: ticks))
        ticks = OmniHoverPreviewPolicy.nextOutsideTickCount(current: ticks, isPointerInsideOrProtected: true)
        XCTAssertEqual(ticks, 0)
        XCTAssertFalse(OmniHoverPreviewPolicy.shouldDismissHoverPreview(outsideTicks: ticks))
        ticks = OmniHoverPreviewPolicy.nextOutsideTickCount(current: ticks, isPointerInsideOrProtected: false)
        ticks = OmniHoverPreviewPolicy.nextOutsideTickCount(current: ticks, isPointerInsideOrProtected: false)
        XCTAssertEqual(ticks, 2)
        XCTAssertTrue(OmniHoverPreviewPolicy.shouldDismissHoverPreview(outsideTicks: ticks))

        scene.setHoverPreviewEnabled(false, for: .clipboard)
        scene.setHoverPreviewEnabled(false, for: .network)
        scene.setHoverPreviewEnabled(false, for: .primary)
        XCTAssertFalse(scene.enablesHoverToOpenPanel)
        XCTAssertFalse(scene.isHoverPreviewEnabled(for: .clipboard))
        XCTAssertFalse(scene.isHoverPreviewEnabled(for: .network))
        XCTAssertTrue(scene.isHoverPreviewEnabled(for: .cpu))

        let expectedCapsules = scene.hoverEnabledCapsules
        let snapshot = OmniPreferencesStore.AppearancePreferences(scene: scene)
        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: encoded)
        XCTAssertEqual(decoded.hoverEnabledCapsules, expectedCapsules)
        XCTAssertFalse(decoded.enablesHoverToOpenPanel)

        var restored = OmniSceneState()
        decoded.apply(to: &restored)
        XCTAssertEqual(restored.hoverEnabledCapsules, expectedCapsules)
        XCTAssertFalse(restored.enablesHoverToOpenPanel)
    }

    func testTierTwoAndVersion100PreferencesSurviveLegacyJSONAndRoundTrip() throws {
        // 1. 导出文档默认版本号应与当前版本 1.1.0 对齐
        let doc = OmniSettingsTransferDocument(preferences: OmniPreferencesStore.Preferences())
        XCTAssertEqual(doc.appVersion, "1.1.0")

        // 2. 旧版仅带 usesBluetoothVolumeBlueTint = false 的 JSON 应自动迁移到 .monochrome
        let legacyMonoJSON = """
        {
          "iconPlacement": "menuBar",
          "usesBluetoothVolumeBlueTint": false
        }
        """.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyMonoJSON)
        XCTAssertEqual(decodedLegacy.bluetoothVolumeTintMode, .monochrome)
        XCTAssertFalse(decodedLegacy.usesBluetoothVolumeBlueTint)
        XCTAssertFalse(decodedLegacy.usesSplitArcForTopGap)
        XCTAssertEqual(decodedLegacy.bluetoothTakeoverGlyph, .auto)
        XCTAssertFalse(decodedLegacy.remembersLastPanelRoute)
        XCTAssertEqual(decodedLegacy.panelBackdropStyle, .glass)
        XCTAssertEqual(decodedLegacy.preferredReleaseMirror, .direct)

        // 3. 第二/三梯队全部新增字段完整编码/解码与 Scene 同步验证
        let rich = OmniPreferencesStore.AppearancePreferences(
            hiddenDisplayIDs: [42, 88],
            hiddenAudioOutputUIDs: ["BlackHole2ch_UID"],
            audioOutputOrderUIDs: ["BuiltInSpeaker", "StudioDAC"],
            hiddenAudioInputUIDs: ["VirtualMic"],
            audioInputOrderUIDs: ["BuiltInMic"],
            hiddenBluetoothDeviceIDs: ["aa:bb:cc:dd:ee:ff"],
            bluetoothDeviceOrderIDs: ["11:22:33:44:55:66"],
            usesSplitArcForTopGap: true,
            bluetoothVolumeTintMode: .accentTheme,
            bluetoothTakeoverGlyph: .speaker,
            remembersLastPanelRoute: true,
            panelBackdropStyle: .solid,
            preferredReleaseMirror: .ghProxy
        )
        let encoded = try JSONEncoder().encode(rich)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: encoded)
        XCTAssertEqual(decoded, rich)

        var scene = OmniSceneState()
        decoded.apply(to: &scene)
        XCTAssertEqual(scene.hiddenDisplayIDs, [42, 88])
        XCTAssertEqual(scene.hiddenAudioOutputUIDs, ["BlackHole2ch_UID"])
        XCTAssertEqual(scene.audioOutputOrderUIDs, ["BuiltInSpeaker", "StudioDAC"])
        XCTAssertEqual(scene.hiddenAudioInputUIDs, ["VirtualMic"])
        XCTAssertEqual(scene.audioInputOrderUIDs, ["BuiltInMic"])
        XCTAssertEqual(scene.hiddenBluetoothDeviceIDs, ["aa:bb:cc:dd:ee:ff"])
        XCTAssertEqual(scene.bluetoothDeviceOrderIDs, ["11:22:33:44:55:66"])
        XCTAssertTrue(scene.usesSplitArcForTopGap)
        XCTAssertEqual(scene.bluetoothVolumeTintMode, .accentTheme)
        XCTAssertTrue(scene.usesBluetoothVolumeBlueTint)
        XCTAssertEqual(scene.bluetoothTakeoverGlyph, .speaker)
        XCTAssertTrue(scene.remembersLastPanelRoute)
        XCTAssertEqual(scene.panelBackdropStyle, .solid)
        XCTAssertEqual(scene.preferredReleaseMirror, .ghProxy)
    }

    func testClipboardAndCompactStripPreferencesRoundTrip() throws {
        let legacyJSON = #"{"iconPlacement":"menuBar"}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertFalse(decodedLegacy.showsClipboardCapsule)
        XCTAssertEqual(decodedLegacy.capsuleSpacingPreset, .compact)
        XCTAssertEqual(decodedLegacy.clipboardHistoryLimit, 200)
        XCTAssertEqual(decodedLegacy.clipboardSearchMode, .mixed)
        XCTAssertFalse(decodedLegacy.ignoresRemoteClipboard)
        XCTAssertFalse(decodedLegacy.pastesAutomaticallyOnClipboardSelect)

        var clampedScene = OmniSceneState()
        OmniPreferencesStore.AppearancePreferences(clipboardHistoryLimit: 2000).apply(to: &clampedScene)
        XCTAssertEqual(clampedScene.clipboardHistoryLimit, 999)
        OmniPreferencesStore.AppearancePreferences(clipboardHistoryLimit: 0).apply(to: &clampedScene)
        XCTAssertEqual(clampedScene.clipboardHistoryLimit, 1)

        let clipHotKey = OmniHotKeyCombo(keyCode: 9, modifiers: OmniHotKeyCombo.commandMask | OmniHotKeyCombo.shiftMask)
        let modernPrefs = OmniPreferencesStore.Preferences(
            hotKeyToggleClipboard: clipHotKey,
            appearance: OmniPreferencesStore.AppearancePreferences(
                showsClipboardCapsule: true,
                capsuleSpacingPreset: .ultraCompact,
                clipboardHistoryLimit: 150,
                clipboardSearchMode: .fuzzy,
                ignoresRemoteClipboard: true,
                pastesAutomaticallyOnClipboardSelect: true
            )
        )
        let data = try JSONEncoder().encode(modernPrefs)
        let decodedPrefs = try JSONDecoder().decode(OmniPreferencesStore.Preferences.self, from: data)
        XCTAssertEqual(decodedPrefs, modernPrefs)

        var appliedScene = OmniSceneState()
        decodedPrefs.appearance.apply(to: &appliedScene)
        XCTAssertTrue(appliedScene.showsClipboardCapsule)
        XCTAssertEqual(appliedScene.capsuleSpacingPreset, .ultraCompact)
        XCTAssertEqual(appliedScene.clipboardHistoryLimit, 150)
        XCTAssertEqual(appliedScene.clipboardSearchMode, .fuzzy)
        XCTAssertTrue(appliedScene.ignoresRemoteClipboard)
        XCTAssertTrue(appliedScene.pastesAutomaticallyOnClipboardSelect)
    }

    func testLiquidGlassProfileResolutionAndPersistence() throws {
        let solidProfile = OmniLiquidGlassProfile.resolve(
            backdropStyle: .solid,
            intensity: 0.90,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertEqual(solidProfile.tier, .solid)
        XCTAssertFalse(solidProfile.usesNativeGlass)
        XCTAssertEqual(solidProfile.effectiveIntensity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(solidProfile.atmosphereBaseOpacity, 1.0, accuracy: 0.0001)

        let reduceTransProfile = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.90,
            isClassicTheme: false,
            reduceTransparency: true
        )
        XCTAssertEqual(reduceTransProfile.tier, .solid)
        XCTAssertFalse(reduceTransProfile.usesNativeGlass)

        let frosted = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.25,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertEqual(frosted.tier, .frosted)
        XCTAssertTrue(frosted.usesNativeGlass)
        XCTAssertFalse(frosted.prefersClearGlassStyle)

        let balanced = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.50,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertEqual(balanced.tier, .balanced)
        XCTAssertFalse(balanced.prefersClearGlassStyle)

        let defaultBalanced = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.65,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertEqual(defaultBalanced.tier, .balanced)
        XCTAssertFalse(defaultBalanced.prefersClearGlassStyle)

        let crystal = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.92,
            isClassicTheme: false,
            reduceTransparency: false
        )
        XCTAssertEqual(crystal.effectiveIntensity, OmniLiquidGlassProfile.maxGlassTransparency, accuracy: 0.0001)
        XCTAssertEqual(crystal.tier, .crystal)
        XCTAssertFalse(crystal.prefersClearGlassStyle)
        XCTAssertLessThan(crystal.atmosphereBaseOpacity, frosted.atmosphereBaseOpacity)
        XCTAssertGreaterThan(crystal.specularHighlightOpacity, frosted.specularHighlightOpacity)

        let crystalClassic = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.92,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertEqual(crystalClassic.effectiveIntensity, 0.70, accuracy: 0.0001)
        XCTAssertFalse(crystalClassic.prefersClearGlassStyle)
        XCTAssertLessThan(crystalClassic.cardFillOpacityLightClassic, balanced.cardFillOpacityLightClassic)
        XCTAssertLessThan(balanced.cardFillOpacityLightClassic, frosted.cardFillOpacityLightClassic)
        XCTAssertEqual(solidProfile.specularHighlightOpacity, 0.0, accuracy: 0.0001)
        XCTAssertGreaterThan(crystalClassic.specularHighlightOpacity, balanced.specularHighlightOpacity)

        let legacyJSON = #"{"panelBackdropStyle":"glass"}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.liquidGlassIntensity, 0.65, accuracy: 0.0001)

        var clamped = OmniSceneState(liquidGlassIntensity: 2.5)
        XCTAssertEqual(clamped.liquidGlassIntensity, OmniLiquidGlassProfile.maxGlassTransparency, accuracy: 0.0001)
        clamped = OmniSceneState(liquidGlassIntensity: -0.4)
        XCTAssertEqual(clamped.liquidGlassIntensity, 0.0, accuracy: 0.0001)

        // 旧版 > 0.70 的持久化偏好必须在解码与 apply 时钳制到官方清晰度上限 0.70
        let prefs = OmniPreferencesStore.AppearancePreferences(
            panelBackdropStyle: .glass,
            liquidGlassIntensity: 0.88
        )
        XCTAssertEqual(prefs.liquidGlassIntensity, 0.70, accuracy: 0.0001)
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        XCTAssertEqual(decoded.liquidGlassIntensity, 0.70, accuracy: 0.0001)
        var restored = OmniSceneState()
        decoded.apply(to: &restored)
        XCTAssertEqual(restored.liquidGlassIntensity, 0.70, accuracy: 0.0001)
    }

    func testEnablingCapsuleAutoEnablesHoverAndPersistsOrder() throws {
        var scene = OmniSceneState(
            enablesHoverToOpenPanel: false,
            hoverEnabledCapsules: []
        )
        XCTAssertFalse(scene.isHoverPreviewEnabled(for: .cpu))
        scene.setCapsuleEnabled(.cpu, true)
        XCTAssertTrue(scene.showsCPUCapsule)
        XCTAssertTrue(scene.isHoverPreviewEnabled(for: .cpu), "开启胶囊开关时应自动开启其悬停预览开关")

        // 用户仍可单独关闭悬停开关而不影响胶囊显示
        scene.setHoverPreviewEnabled(false, for: .cpu)
        XCTAssertTrue(scene.showsCPUCapsule)
        XCTAssertFalse(scene.isHoverPreviewEnabled(for: .cpu))

        scene.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.moving(scene.menuBarCapsuleOrder, from: .primary, to: .clipboard)
        scene.autoCollapseCapsulesForNotch = true
        scene.hardwareChargeLimitEnabled = true
        scene.hardwareChargeLimitPercent = 85
        scene.deskPreferredAudioOutputUID = "usb-dac-1"

        let saved = OmniPreferencesStore.AppearancePreferences(scene: scene)
        let data = try JSONEncoder().encode(saved)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        XCTAssertEqual(decoded.menuBarCapsuleOrder.first, .primary)
        XCTAssertTrue(decoded.autoCollapseCapsulesForNotch)
        XCTAssertTrue(decoded.hardwareChargeLimitEnabled)
        XCTAssertEqual(decoded.hardwareChargeLimitPercent, 85)
        XCTAssertEqual(decoded.deskPreferredAudioOutputUID, "usb-dac-1")

        var restored = OmniSceneState()
        decoded.apply(to: &restored)
        XCTAssertEqual(restored.menuBarCapsuleOrder.first, .primary)
        XCTAssertTrue(restored.autoCollapseCapsulesForNotch)
        XCTAssertTrue(restored.hardwareChargeLimitEnabled)
        XCTAssertEqual(restored.hardwareChargeLimitPercent, 85)
        XCTAssertEqual(restored.deskPreferredAudioOutputUID, "usb-dac-1")
    }

    func testHoverDelayAndAutoDismissPolicyAndPersistence() throws {
        // 1. 默认悬停延时与默认不因鼠标移出自动收起
        XCTAssertEqual(OmniHoverPreviewPolicy.initialOpenDelayMilliseconds, 500)
        XCTAssertEqual(OmniHoverPreviewPolicy.switchCapsuleDelayMilliseconds, 220)
        XCTAssertFalse(OmniHoverPreviewPolicy.defaultAutoDismissesOnMouseLeave)

        let defaultScene = OmniSceneState()
        XCTAssertFalse(defaultScene.hoverAutoDismissesOnMouseLeave)
        XCTAssertEqual(defaultScene.hoverOpenDelayMs, 500)

        // 2. 延时钳制与分支计算
        XCTAssertEqual(OmniHoverPreviewPolicy.clampedOpenDelayMilliseconds(50), 200)
        XCTAssertEqual(OmniHoverPreviewPolicy.clampedOpenDelayMilliseconds(2000), 1000)
        XCTAssertEqual(
            OmniHoverPreviewPolicy.switchDelayNanoseconds(currentPreview: nil, initialOpenDelayMs: 750),
            750_000_000
        )
        XCTAssertEqual(
            OmniHoverPreviewPolicy.switchDelayNanoseconds(currentPreview: .primary, initialOpenDelayMs: 750),
            220_000_000
        )
        XCTAssertEqual(
            OmniHoverPreviewPolicy.switchDelayNanoseconds(currentPreview: .primary, initialOpenDelayMs: 200),
            200_000_000
        )

        // 3. 悬停展开后点击菜单栏同图标行为判定（防闪退宽限期 vs 直接关闭）
        XCTAssertFalse(
            OmniHoverPreviewPolicy.shouldPinInsteadOfDismissOnIconClick(
                autoDismissesOnMouseLeave: false,
                elapsedSinceHoverOpen: 0.60
            )
        )
        XCTAssertTrue(
            OmniHoverPreviewPolicy.shouldPinInsteadOfDismissOnIconClick(
                autoDismissesOnMouseLeave: false,
                elapsedSinceHoverOpen: 0.10
            )
        )
        XCTAssertFalse(
            OmniHoverPreviewPolicy.shouldPinInsteadOfDismissOnIconClick(
                autoDismissesOnMouseLeave: false,
                elapsedSinceHoverOpen: nil
            )
        )
        XCTAssertTrue(
            OmniHoverPreviewPolicy.shouldPinInsteadOfDismissOnIconClick(
                autoDismissesOnMouseLeave: true,
                elapsedSinceHoverOpen: 2.0
            )
        )

        // 4. AppearancePreferences 往返持久化及旧 JSON 缺省值兼容
        let legacyData = #"{}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyData)
        XCTAssertFalse(decodedLegacy.hoverAutoDismissesOnMouseLeave)
        XCTAssertEqual(decodedLegacy.hoverOpenDelayMs, 500)

        var customScene = OmniSceneState()
        customScene.hoverAutoDismissesOnMouseLeave = true
        customScene.hoverOpenDelayMs = 750
        let saved = OmniPreferencesStore.AppearancePreferences(scene: customScene)
        let encoded = try JSONEncoder().encode(saved)
        let decodedCustom = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: encoded)
        XCTAssertTrue(decodedCustom.hoverAutoDismissesOnMouseLeave)
        XCTAssertEqual(decodedCustom.hoverOpenDelayMs, 750)

        var restored = OmniSceneState()
        decodedCustom.apply(to: &restored)
        XCTAssertTrue(restored.hoverAutoDismissesOnMouseLeave)
        XCTAssertEqual(restored.hoverOpenDelayMs, 750)
    }

    func testLegacyScrollWheelVolumeDefaultOffMigrationAndUserOverride() {
        let defaultScene = OmniSceneState()
        XCTAssertFalse(defaultScene.enablesScrollWheelVolumeControl)
        XCTAssertFalse(defaultScene.playsScrollWheelFeedbackSound)

        let defaultAppearance = OmniPreferencesStore.AppearancePreferences()
        XCTAssertFalse(defaultAppearance.enablesScrollWheelVolumeControl)
        XCTAssertFalse(defaultAppearance.playsScrollWheelFeedbackSound)

        var legacyPrefs = OmniPreferencesStore.Preferences(
            appearance: OmniPreferencesStore.AppearancePreferences(
                enablesScrollWheelVolumeControl: true,
                playsScrollWheelFeedbackSound: true
            )
        )
        let migratedFirstRun = OmniPreferencesStore.migrateLegacyScrollWheelVolumeDefaultIfNeeded(
            &legacyPrefs,
            alreadyMigrated: false
        )
        XCTAssertTrue(migratedFirstRun)
        XCTAssertFalse(legacyPrefs.appearance.enablesScrollWheelVolumeControl)
        XCTAssertFalse(legacyPrefs.appearance.playsScrollWheelFeedbackSound)

        // 迁移后用户主动重新开启时，后续启动不得再次重置
        legacyPrefs.appearance.enablesScrollWheelVolumeControl = true
        legacyPrefs.appearance.playsScrollWheelFeedbackSound = true
        let migratedSecondRun = OmniPreferencesStore.migrateLegacyScrollWheelVolumeDefaultIfNeeded(
            &legacyPrefs,
            alreadyMigrated: true
        )
        XCTAssertFalse(migratedSecondRun)
        XCTAssertTrue(legacyPrefs.appearance.enablesScrollWheelVolumeControl)
        XCTAssertTrue(legacyPrefs.appearance.playsScrollWheelFeedbackSound)
    }

    func testPrimaryIconStylePersistenceAndLegacyDefaultFallback() throws {
        let legacyJSON = #"{}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.primaryIconStyle, .prismCapsule)

        for style in OmniPrimaryIconStyle.allCases {
            var scene = OmniSceneState()
            scene.primaryIconStyle = style
            let saved = OmniPreferencesStore.AppearancePreferences(scene: scene)
            let data = try JSONEncoder().encode(saved)
            let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
            XCTAssertEqual(decoded.primaryIconStyle, style)

            var restored = OmniSceneState()
            decoded.apply(to: &restored)
            XCTAssertEqual(restored.primaryIconStyle, style)
        }
    }

    func testDockBackgroundBrandDefaultAndOneShotMigration() throws {
        XCTAssertEqual(OmniSceneState().dockBackgroundStyle, .brand)
        XCTAssertEqual(OmniSceneState().accentTheme, .cobalt)
        XCTAssertEqual(OmniPreferencesStore.AppearancePreferences().dockBackgroundStyle, .brand)
        XCTAssertEqual(OmniPreferencesStore.AppearancePreferences().accentTheme, .cobalt)

        let legacyJSON = #"{}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.dockBackgroundStyle, .brand)
        XCTAssertEqual(decodedLegacy.accentTheme, .cobalt)

        // 已移除的 "clear" / "staticAppIcon" 旧值解码必须无报错并安全回落到 .brand
        for removedRaw in ["clear", "staticAppIcon"] {
            let retiredJSON = #"{"dockBackgroundStyle": "\#(removedRaw)"}"#.data(using: .utf8)!
            let decodedRetired = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: retiredJSON)
            XCTAssertEqual(decodedRetired.dockBackgroundStyle, .brand)
        }

        // 旧默认 .system 在首次迁移后应升级为 .brand
        var legacySystemPrefs = OmniPreferencesStore.Preferences(
            appearance: OmniPreferencesStore.AppearancePreferences(dockBackgroundStyle: .system)
        )
        XCTAssertTrue(
            OmniPreferencesStore.migrateLegacyDockBackgroundDefaultIfNeeded(
                &legacySystemPrefs,
                alreadyMigrated: false
            )
        )
        XCTAssertEqual(legacySystemPrefs.appearance.dockBackgroundStyle, .brand)

        // 用户曾显式选择的 .dark 不得被迁移覆盖
        var customDarkPrefs = OmniPreferencesStore.Preferences(
            appearance: OmniPreferencesStore.AppearancePreferences(dockBackgroundStyle: .dark)
        )
        XCTAssertFalse(
            OmniPreferencesStore.migrateLegacyDockBackgroundDefaultIfNeeded(
                &customDarkPrefs,
                alreadyMigrated: false
            )
        )
        XCTAssertEqual(customDarkPrefs.appearance.dockBackgroundStyle, .dark)

        // 已完成迁移后即使用户主动切回 .system，后续启动也不得再次覆盖
        var userChoseSystemPrefs = OmniPreferencesStore.Preferences(
            appearance: OmniPreferencesStore.AppearancePreferences(dockBackgroundStyle: .system)
        )
        XCTAssertFalse(
            OmniPreferencesStore.migrateLegacyDockBackgroundDefaultIfNeeded(
                &userChoseSystemPrefs,
                alreadyMigrated: true
            )
        )
        XCTAssertEqual(userChoseSystemPrefs.appearance.dockBackgroundStyle, .system)
    }

    func testStatusItemPositionPolicySeedsOnceAndRespectsUserDrag() {
        let suiteName = "com.torus.tests.statusItemPosition.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let key = OmniStatusItemPositionPolicy.preferredPositionKey(
            for: OmniStatusItemPositionPolicy.mainAutosaveName
        )
        XCTAssertEqual(key, "NSStatusItem Preferred Position com.torus.statusitem.main")

        // 首次预置写入系统 Wi-Fi / 电池旁默认推荐偏移（238.0）
        let didSeed = OmniStatusItemPositionPolicy.seedPreferredPositionIfUnset(
            autosaveName: OmniStatusItemPositionPolicy.mainAutosaveName,
            defaultPosition: OmniStatusItemPositionPolicy.defaultMainPreferredPosition,
            userDefaults: defaults
        )
        XCTAssertTrue(didSeed)
        XCTAssertEqual(defaults.double(forKey: key), 238.0, accuracy: 0.0001)

        // 旧版出厂默认值（1.0）静默迁移至 238.0
        defaults.set(1.0, forKey: key)
        let didMigrateLegacy = OmniStatusItemPositionPolicy.seedPreferredPositionIfUnset(
            autosaveName: OmniStatusItemPositionPolicy.mainAutosaveName,
            defaultPosition: OmniStatusItemPositionPolicy.defaultMainPreferredPosition,
            userDefaults: defaults
        )
        XCTAssertTrue(didMigrateLegacy)
        XCTAssertEqual(defaults.double(forKey: key), 238.0, accuracy: 0.0001)

        // 模拟用户按住 Command 拖动图标到自定义位置后，再次启动不得覆盖
        defaults.set(186.0, forKey: key)
        let didSeedAgain = OmniStatusItemPositionPolicy.seedPreferredPositionIfUnset(
            autosaveName: OmniStatusItemPositionPolicy.mainAutosaveName,
            defaultPosition: OmniStatusItemPositionPolicy.defaultMainPreferredPosition,
            userDefaults: defaults
        )
        XCTAssertFalse(didSeedAgain)
        XCTAssertEqual(defaults.double(forKey: key), 186.0, accuracy: 0.0001)

        // 用户主动点击重置默认位置后恢复到 238.0
        OmniStatusItemPositionPolicy.resetPreferredPositionToRightmost(
            autosaveName: OmniStatusItemPositionPolicy.mainAutosaveName,
            defaultPosition: OmniStatusItemPositionPolicy.defaultMainPreferredPosition,
            userDefaults: defaults
        )
        XCTAssertEqual(defaults.double(forKey: key), 238.0, accuracy: 0.0001)
    }
}
