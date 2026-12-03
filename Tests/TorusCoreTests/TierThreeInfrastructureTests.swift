import Foundation
import XCTest
import TorusPowerHelperProtocol
@testable import TorusCore

final class TierThreeInfrastructureTests: XCTestCase {
    func testPowerHelperProtocolConstantsAndPMSetParser() {
        XCTAssertEqual(OmniPowerHelperConstants.machServiceName, "com.torus.powerhelper")
        XCTAssertEqual(OmniPowerHelperConstants.protocolVersion, 3)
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
}
