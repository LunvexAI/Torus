import XCTest
import Foundation
@testable import TorusCore

final class StatusTrioV13AlignmentTests: XCTestCase {

    // MARK: - 1. P/E 核心组成与 Purgeable 有效内存口径
    func testVitalsCoreSummaryAndPurgeableEffectiveMemory() {
        let hybridSnapshot = OmniSystemVitalsSnapshot(
            performanceCoreCount: 8,
            efficiencyCoreCount: 4,
            performanceCoreUsagePercent: 32.5,
            efficiencyCoreUsagePercent: 18.0,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 10_000_000_000,
            memoryPurgeableBytes: 2_500_000_000,
            cpuMaxTemperatureCelsius: 71.0
        )
        XCTAssertEqual(hybridSnapshot.coreCompositionSummary, "8P + 4E")
        XCTAssertEqual(hybridSnapshot.cpuMaxTemperatureCelsius, 71.0)
        XCTAssertEqual(hybridSnapshot.effectiveMemoryUsedBytes(includingPurgeable: false), 10_000_000_000)
        XCTAssertEqual(hybridSnapshot.effectiveMemoryUsedBytes(includingPurgeable: true), 12_500_000_000)
        XCTAssertEqual(hybridSnapshot.effectiveMemoryUsedFraction(includingPurgeable: false), 0.625, accuracy: 0.0001)
        XCTAssertEqual(hybridSnapshot.effectiveMemoryUsedFraction(includingPurgeable: true), 0.78125, accuracy: 0.0001)

        // 钳制保护：包含 purgeable 后不能超过总内存
        let overflowSnapshot = OmniSystemVitalsSnapshot(
            memoryTotalBytes: 8_000_000_000,
            memoryUsedBytes: 7_200_000_000,
            memoryPurgeableBytes: 2_000_000_000
        )
        XCTAssertEqual(overflowSnapshot.effectiveMemoryUsedBytes(includingPurgeable: true), 8_000_000_000)
        XCTAssertEqual(overflowSnapshot.effectiveMemoryUsedFraction(includingPurgeable: true), 1.0, accuracy: 0.0001)

        // 非混合架构 / 单簇 / 0 核边界不输出 XP + YE 摘要
        let singleClusterSnapshot = OmniSystemVitalsSnapshot(performanceCoreCount: 8, efficiencyCoreCount: 0)
        XCTAssertNil(singleClusterSnapshot.coreCompositionSummary)
        let zeroClusterSnapshot = OmniSystemVitalsSnapshot(performanceCoreCount: 0, efficiencyCoreCount: 0)
        XCTAssertNil(zeroClusterSnapshot.coreCompositionSummary)
    }

    // MARK: - 2. 展开动效与可清除内存偏好的持久化及向后兼容
    func testAppearancePreferencesPersistenceAndLegacyDefaults() throws {
        var scene = OmniSceneState()
        scene.panelOpenAnimation = .drop
        scene.includesPurgeableInUsedMemory = true

        let encodedPrefs = OmniPreferencesStore.AppearancePreferences(scene: scene)
        let data = try JSONEncoder().encode(encodedPrefs)
        let decodedPrefs = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)

        XCTAssertEqual(decodedPrefs.panelOpenAnimation, .drop)
        XCTAssertTrue(decodedPrefs.includesPurgeableInUsedMemory)

        var restoredScene = OmniSceneState()
        decodedPrefs.apply(to: &restoredScene)
        XCTAssertEqual(restoredScene.panelOpenAnimation, .drop)
        XCTAssertTrue(restoredScene.includesPurgeableInUsedMemory)

        // 旧版本 JSON 缺失新字段时必须回退至 .fade 与 false，并将超限的 0.75 自动钳制到 0.70
        let legacyJSON = #"{"panelBackdropStyle":"glass","liquidGlassIntensity":0.75}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.panelOpenAnimation, .fade)
        XCTAssertFalse(decodedLegacy.includesPurgeableInUsedMemory)
        XCTAssertEqual(decodedLegacy.liquidGlassIntensity, OmniLiquidGlassProfile.maxGlassTransparency, accuracy: 0.0001)
    }

    // MARK: - 3. Liquid Glass 新通透曲线参数校验
    func testLiquidGlassTranslucentProfileCalibration() {
        let classicCrystal = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.92,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertTrue(classicCrystal.usesNativeGlass)
        XCTAssertFalse(classicCrystal.prefersClearGlassStyle)
        XCTAssertEqual(classicCrystal.effectiveIntensity, OmniLiquidGlassProfile.maxGlassTransparency, accuracy: 0.0001)
        XCTAssertLessThan(classicCrystal.atmosphereBaseOpacity, 0.05)
        XCTAssertLessThan(classicCrystal.cardFillOpacityLightClassic, 0.35)

        let themedBalanced = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.65,
            isClassicTheme: false,
            reduceTransparency: false
        )
        XCTAssertTrue(themedBalanced.usesNativeGlass)
        XCTAssertLessThan(themedBalanced.atmosphereBaseOpacity, 0.25)

        let solid = OmniLiquidGlassProfile.resolve(
            backdropStyle: .solid,
            intensity: 0.92,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertFalse(solid.usesNativeGlass)
        XCTAssertEqual(solid.atmosphereBaseOpacity, 1.0, accuracy: 0.0001)

        let reduceTransparency = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.92,
            isClassicTheme: false,
            reduceTransparency: true
        )
        XCTAssertFalse(reduceTransparency.usesNativeGlass)
        XCTAssertEqual(reduceTransparency.atmosphereBaseOpacity, 1.0, accuracy: 0.0001)
    }

    // MARK: - 4. URL Scheme 与命令面板支持键盘清洁模式
    func testKeyboardCleaningURLRouteAndCommandCatalog() {
        XCTAssertEqual(
            OmniURLRouteParser.parse(URL(string: "torus://action/cleankeyboard")!),
            .toggleKeyboardCleaning
        )
        XCTAssertEqual(
            OmniURLRouteParser.parse(URL(string: "torus://action/keyboardclean")!),
            .toggleKeyboardCleaning
        )

        let catalog = OmniCommandPaletteEngine.buildCatalog(scene: OmniSceneState())
        XCTAssertTrue(catalog.contains(where: { $0.action == .toggleKeyboardCleaning }))
    }

    // MARK: - 5. Apple 原生三段 Liquid Glass 策略与亮度恒定校验
    func testSmokedDarkGlassAppearancePolicyAndScrimBounds() {
        XCTAssertTrue(OmniPanelAppearancePolicy.usesSmokedDarkGlass(backdropStyle: .glass, reduceTransparency: false))
        XCTAssertFalse(OmniPanelAppearancePolicy.usesSmokedDarkGlass(backdropStyle: .solid, reduceTransparency: false))
        XCTAssertFalse(OmniPanelAppearancePolicy.usesSmokedDarkGlass(backdropStyle: .glass, reduceTransparency: true))

        // 1. 25% 磨砂通透：使用 .regular 玻璃，叠加较高比例等亮度柔雾层且零黑蒙版
        let pFrosted = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.25,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertTrue(pFrosted.usesNativeGlass)
        XCTAssertFalse(pFrosted.prefersClearGlassStyle)
        XCTAssertEqual(pFrosted.darkSmokedScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(pFrosted.darkClassicCardScrimOpacity, 0.12, accuracy: 0.0001)

        // 2. 50% 均衡玻璃：柔雾层平滑递减，明暗亮度完全恒定
        let pBalanced = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.50,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertTrue(pBalanced.usesNativeGlass)
        XCTAssertFalse(pBalanced.prefersClearGlassStyle)
        XCTAssertLessThan(pBalanced.frostedOverlayOpacity, pFrosted.frostedOverlayOpacity)
        XCTAssertEqual(pBalanced.darkSmokedScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(pBalanced.darkClassicCardScrimOpacity, 0.12, accuracy: 0.0001)

        // 3. 70%（及超限 92%）清晰液态上限：锁定 Glass.regular，绝不进入 raw .clear，保留 0.22 基准柔雾底线
        let pClear = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.92,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertTrue(pClear.usesNativeGlass)
        XCTAssertEqual(pClear.effectiveIntensity, OmniLiquidGlassProfile.maxGlassTransparency, accuracy: 0.0001)
        XCTAssertFalse(pClear.prefersClearGlassStyle)
        XCTAssertEqual(pClear.frostedOverlayOpacity, 0.22, accuracy: 0.0001)
        XCTAssertLessThan(pClear.frostedOverlayOpacity, pBalanced.frostedOverlayOpacity)
        XCTAssertEqual(pClear.darkSmokedScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(pClear.darkClassicCardScrimOpacity, 0.12, accuracy: 0.0001)

        let themedProfile = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.65,
            isClassicTheme: false,
            reduceTransparency: false
        )
        XCTAssertFalse(themedProfile.prefersClearGlassStyle)
        XCTAssertEqual(themedProfile.darkSmokedScrimOpacity, 0.0, accuracy: 0.0001)

        let solidProfile = OmniLiquidGlassProfile.resolve(
            backdropStyle: .solid,
            intensity: 0.92,
            isClassicTheme: true,
            reduceTransparency: false
        )
        XCTAssertEqual(solidProfile.darkSmokedGlassTintAlpha, 0.0, accuracy: 0.0001)
        XCTAssertEqual(solidProfile.darkSmokedScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(solidProfile.darkClassicCardScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(solidProfile.frostedOverlayOpacity, 0.0, accuracy: 0.0001)

        let reducedProfile = OmniLiquidGlassProfile.resolve(
            backdropStyle: .glass,
            intensity: 0.92,
            isClassicTheme: false,
            reduceTransparency: true
        )
        XCTAssertEqual(reducedProfile.darkSmokedGlassTintAlpha, 0.0, accuracy: 0.0001)
        XCTAssertEqual(reducedProfile.darkSmokedScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(reducedProfile.darkClassicCardScrimOpacity, 0.0, accuracy: 0.0001)
        XCTAssertEqual(reducedProfile.frostedOverlayOpacity, 0.0, accuracy: 0.0001)
    }
}
