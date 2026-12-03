import Foundation
import XCTest
@testable import TorusCore

final class TierTwoFeaturesTests: XCTestCase {
    func testBetterDisplayClientPolicyAndScalarParser() {
        XCTAssertFalse(OmniBetterDisplayClient.isBackendUsable(executablePath: "/opt/homebrew/bin/betterdisplaycli", betterDisplayRunning: false))
        XCTAssertFalse(OmniBetterDisplayClient.isBackendUsable(executablePath: nil, betterDisplayRunning: true))
        XCTAssertTrue(OmniBetterDisplayClient.isBackendUsable(executablePath: "/opt/homebrew/bin/betterdisplaycli", betterDisplayRunning: true))

        XCTAssertEqual(OmniBetterDisplayClient.parseNormalizedScalar("0.75") ?? -1, 0.75, accuracy: 0.001)
        XCTAssertEqual(OmniBetterDisplayClient.parseNormalizedScalar("brightness: 64%") ?? -1, 0.64, accuracy: 0.001)
        XCTAssertEqual(OmniBetterDisplayClient.parseNormalizedScalar("85") ?? -1, 0.85, accuracy: 0.001)
        XCTAssertNil(OmniBetterDisplayClient.parseNormalizedScalar("error: unsupported"))
    }

    func testIconCustomPaletteHexScenariosDiagnosisAndChromaticOverlay() throws {
        XCTAssertEqual(OmniHexColor.normalize("ff453a"), "#FF453A")
        XCTAssertEqual(OmniHexColor.normalize("#0a84ff"), "#0A84FF")
        XCTAssertNil(OmniHexColor.normalize("not-hex"))

        let customColors = OmniIconCustomColors(
            dischargingHex: "#38BDF8",
            bluetoothGlyphHex: "#A855F7"
        )
        XCTAssertTrue(customColors.isCustomized)

        let base = OmniSceneState(
            slotMapping: OmniSlotMapping(
                outerRing: .gpuLoad,
                centerFocal: .adaptiveNetworkOrAudioGlyph,
                baseIndicator: .externalDisplayBrightness,
                fallbackOuterRing: .batteryOnly,
                fallbackBaseIndicator: .masterVolume
            ),
            usesBluetoothAudioIconTakeover: true,
            customIconColors: customColors,
            usesStatusBasedArcColor: true
        )

        // 无 GPU 且无外接屏数据时应诚实触发外环与底槽回退诊断
        let diag = OmniIconSlotResolutionDiagnosis(scene: base)
        XCTAssertEqual(diag.outerResolvedMetric, .batteryOnly)
        XCTAssertTrue(diag.outerUsingFallback)
        XCTAssertEqual(diag.baseResolvedMetric, .masterVolume)
        XCTAssertTrue(diag.baseUsingFallback)

        // 10 种场景模拟保留自定义配色且零副作用切换状态
        let simBT = OmniIconPreviewScenario.bluetoothAudio.simulatedScene(base: base)
        XCTAssertTrue(simBT.isBluetoothAudioOutputActive)
        XCTAssertEqual(simBT.customIconColors, customColors)
        let layers = OmniWidgetRenderer.renderAppKitLayers(scene: simBT)
        XCTAssertTrue(layers.plan.requiresChromaticOverlay)
        XCTAssertNotNil(layers.chromaticImage)

        // 旧版 AppearancePreferences JSON 缺字段时安全回落默认值
        let legacyJSON = try JSONSerialization.data(withJSONObject: ["iconPlacement": "both"])
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertEqual(decoded.externalDisplayBackendMode, .auto)
        XCTAssertEqual(decoded.customIconColors, .empty)
    }

    func testMultiBrandHeadphoneDetectionAndPacketsWithCRC16XModem() {
        XCTAssertEqual(OmniHeadphoneBrand.detect(deviceName: "HUAWEI FreeBuds Pro 3"), .huawei)
        XCTAssertEqual(OmniHeadphoneBrand.detect(deviceName: "OPPO Enco X3"), .oppoOnePlusRealme)
        XCTAssertEqual(OmniHeadphoneBrand.detect(deviceName: "OnePlus Buds Pro 2"), .oppoOnePlusRealme)
        XCTAssertEqual(OmniHeadphoneBrand.detect(deviceName: "Redmi Buds 5 Pro"), .xiaomiRedmi)
        XCTAssertEqual(OmniHeadphoneBrand.detect(deviceName: "AirPods Pro"), .apple)

        // 标准 CRC16-XMODEM 测试向量："123456789" -> 0x31C3
        XCTAssertEqual(OmniHeadphoneProtocolEncoder.crc16XModem(Array("123456789".utf8)), 0x31C3)

        let huaweiANC = OmniHeadphoneProtocolEncoder.encodeHuaweiListeningModePacket(.noiseCancellation)
        XCTAssertEqual(huaweiANC.prefix(2), [0x5A, 0x00])
        XCTAssertGreaterThanOrEqual(huaweiANC.count, 10)
        let bodyWithoutCRC = Array(huaweiANC.dropLast(2))
        let expectedCRC = OmniHeadphoneProtocolEncoder.crc16XModem(bodyWithoutCRC)
        XCTAssertEqual(huaweiANC[huaweiANC.count - 2], UInt8((expectedCRC >> 8) & 0xFF))
        XCTAssertEqual(huaweiANC[huaweiANC.count - 1], UInt8(expectedCRC & 0xFF))

        let oppoOff = OmniHeadphoneProtocolEncoder.encodePacket(for: .oppoOnePlusRealme, mode: .off)
        XCTAssertEqual(oppoOff?.first, 0xAA)

        let xiaomiTrans = OmniHeadphoneProtocolEncoder.encodePacket(for: .xiaomiRedmi, mode: .transparency)
        XCTAssertEqual(xiaomiTrans?.prefix(2), [0xFD, 0xDC])

        XCTAssertNil(OmniHeadphoneProtocolEncoder.encodePacket(for: .apple, mode: .noiseCancellation))
    }
}
