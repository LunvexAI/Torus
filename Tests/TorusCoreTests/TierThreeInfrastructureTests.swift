import Foundation
import XCTest
import TorusPowerHelperProtocol
@testable import TorusCore

final class TierThreeInfrastructureTests: XCTestCase {
    func testPowerHelperProtocolConstantsAndPMSetParser() {
        XCTAssertEqual(OmniPowerHelperConstants.machServiceName, "com.torus.powerhelper")
        XCTAssertEqual(OmniPowerHelperConstants.protocolVersion, 4)
        XCTAssertEqual(OmniPowerHelperConstants.daemonPlistName, "com.torus.powerhelper.plist")

        let standardOutput = """
        Active Profiles:
        Battery Power\t\t-1
        AC Power\t\t-1*
        Currently in use:
         lowpowermode         1
         highpowermode        0
         standby              1
        """
        let parsedMissingSleepDisabled = OmniPowerHelperPMSetParser.parse(pmsetOutput: standardOutput)
        XCTAssertTrue(parsedMissingSleepDisabled.supported)
        XCTAssertTrue(parsedMissingSleepDisabled.lowPowerMode)
        XCTAssertFalse(parsedMissingSleepDisabled.highPowerMode)
        // 缺失 SleepDisabled 字段时必须诚实返回 false，绝不伪造关闭睡眠生效
        XCTAssertFalse(parsedMissingSleepDisabled.disableSleep)

        let fullOutput = """
        Currently in use:
         lowpowermode         0
         powermode            2
         SleepDisabled        1
        """
        let parsedFull = OmniPowerHelperPMSetParser.parse(pmsetOutput: fullOutput)
        XCTAssertTrue(parsedFull.supported)
        XCTAssertFalse(parsedFull.lowPowerMode)
        XCTAssertTrue(parsedFull.highPowerMode)
        XCTAssertTrue(parsedFull.disableSleep)

        let emptyParsed = OmniPowerHelperPMSetParser.parse(pmsetOutput: "")
        XCTAssertFalse(emptyParsed.supported)
        XCTAssertFalse(emptyParsed.disableSleep)
    }

    func testClamshellAutoDisablePolicyOnUnplug() {
        XCTAssertTrue(
            OmniClamshellSafetyPolicy.shouldAutoDisableClamshell(
                wasPluggedIn: true,
                isPluggedIn: false,
                isDisableSleepActive: true
            )
        )
        XCTAssertFalse(
            OmniClamshellSafetyPolicy.shouldAutoDisableClamshell(
                wasPluggedIn: true,
                isPluggedIn: false,
                isDisableSleepActive: false
            )
        )
        XCTAssertFalse(
            OmniClamshellSafetyPolicy.shouldAutoDisableClamshell(
                wasPluggedIn: true,
                isPluggedIn: true,
                isDisableSleepActive: true
            )
        )
        XCTAssertFalse(
            OmniClamshellSafetyPolicy.shouldAutoDisableClamshell(
                wasPluggedIn: false,
                isPluggedIn: false,
                isDisableSleepActive: true
            )
        )
    }

    func testGiteeMirrorAndAppcastDualFeedAndEDKeyValidation() {
        let githubDMG = "https://github.com/LunvexAI/Torus/releases/download/v1.0.0/Torus-1.0.0.dmg"
        XCTAssertEqual(
            OmniReleaseMirror.gitee.transformedURL(githubDMG),
            "https://gitee.com/LunvexAI/Torus/releases/download/v1.0.0/Torus-1.0.0.dmg"
        )
        XCTAssertEqual(
            OmniAppcastFeedResolver.feedURLString(for: .direct),
            "https://github.com/LunvexAI/Torus/releases/latest/download/appcast.xml"
        )
        XCTAssertEqual(
            OmniAppcastFeedResolver.feedURLString(for: .gitee),
            "https://gitee.com/LunvexAI/Torus/releases/latest/download/appcast.xml"
        )
        XCTAssertEqual(
            OmniAppcastFeedResolver.feedURLString(for: .ghProxy),
            "https://gh-proxy.com/https://github.com/LunvexAI/Torus/releases/latest/download/appcast.xml"
        )

        XCTAssertFalse(OmniAppcastFeedResolver.isValidSparklePublicEDKey(nil))
        XCTAssertFalse(OmniAppcastFeedResolver.isValidSparklePublicEDKey("EXAMPLE_ED25519_PUBLIC_KEY"))
        XCTAssertFalse(OmniAppcastFeedResolver.isValidSparklePublicEDKey("AAAA"))
        let valid32ByteKey = Data(repeating: 0xAB, count: 32).base64EncodedString()
        XCTAssertTrue(OmniAppcastFeedResolver.isValidSparklePublicEDKey(valid32ByteKey))
    }

    func testChargeLimitHysteresisAndTransferDiff() {
        // 达到上限时停止充电；高于 target - hysteresis 保持当前抑制态；跌破迟滞带宽恢复充电；临时充满 100% 强制允许充电
        XCTAssertTrue(OmniChargeLimitPolicy.shouldInhibitCharging(
            currentPercent: 80, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: false
        ))
        XCTAssertTrue(OmniChargeLimitPolicy.shouldInhibitCharging(
            currentPercent: 79, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: true
        ))
        XCTAssertFalse(OmniChargeLimitPolicy.shouldInhibitCharging(
            currentPercent: 79, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: false
        ))
        XCTAssertFalse(OmniChargeLimitPolicy.shouldInhibitCharging(
            currentPercent: 78, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: true
        ))
        XCTAssertFalse(OmniChargeLimitPolicy.shouldInhibitCharging(
            currentPercent: 95, targetPercent: 80, temporaryFullCharge: true, currentlyInhibited: true
        ))

        let base = OmniPreferencesStore.Preferences()
        var imported = OmniPreferencesStore.Preferences()
        imported.appearance.visualTheme = .aurora
        imported.appearance.liquidGlassIntensity = 0.85
        imported.appearance.autoCollapseCapsulesForNotch = true
        imported.appearance.hardwareChargeLimitEnabled = true
        imported.appearance.hardwareChargeLimitPercent = 75
        imported.appearance.deskPreferredAudioOutputUID = "built-in-out"
        let doc = OmniSettingsTransferDocument(preferences: imported)
        let diffKeys = Set(OmniSettingsTransferPreview.build(current: base, importedDocument: doc).diffItems.map(\.key))
        XCTAssertTrue(diffKeys.contains("appearance.visualTheme"))
        XCTAssertTrue(diffKeys.contains("appearance.liquidGlassIntensity"))
        XCTAssertTrue(diffKeys.contains("appearance.autoCollapseCapsulesForNotch"))
        XCTAssertTrue(diffKeys.contains("appearance.hardwareChargeLimitEnabled"))
        XCTAssertTrue(diffKeys.contains("appearance.hardwareChargeLimitPercent"))
        XCTAssertTrue(diffKeys.contains("appearance.deskPreferredAudioOutputUID"))
    }
}
