import XCTest
@testable import TorusCore

final class AutoUpdateAndFeaturesTests: XCTestCase {
    func testReleaseEvaluatorExtractsDMGAndSHA256AndChecksumVerifier() {
        let json = """
        {
          "tag_name": "v1.2.0",
          "html_url": "https://github.com/LunvexAI/Torus/releases/tag/v1.2.0",
          "body": "- Auto updater support",
          "assets": [
            {
              "name": "Torus-1.2.0.dmg",
              "browser_download_url": "https://github.com/LunvexAI/Torus/releases/download/v1.2.0/Torus-1.2.0.dmg"
            },
            {
              "name": "Torus-1.2.0.dmg.sha256",
              "browser_download_url": "https://github.com/LunvexAI/Torus/releases/download/v1.2.0/Torus-1.2.0.dmg.sha256"
            }
          ]
        }
        """.data(using: .utf8)!

        let evaluated = OmniReleaseCheckEvaluator.evaluate(currentVersion: "1.0.0", statusCode: 200, data: json)
        XCTAssertEqual(
            evaluated,
            .updateAvailable(
                latestVersion: "1.2.0",
                releaseURL: URL(string: "https://github.com/LunvexAI/Torus/releases/tag/v1.2.0")!,
                dmgDownloadURL: URL(string: "https://github.com/LunvexAI/Torus/releases/download/v1.2.0/Torus-1.2.0.dmg")!,
                sha256URL: URL(string: "https://github.com/LunvexAI/Torus/releases/download/v1.2.0/Torus-1.2.0.dmg.sha256")!,
                releaseNotes: "- Auto updater support"
            )
        )

        let manifest = """
        0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  other-file.zip
        ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789  dist/Torus-1.2.0.dmg
        """
        let expected = OmniUpdateChecksumVerifier.parseExpectedSHA256(
            from: manifest,
            expectedFileName: "Torus-1.2.0.dmg"
        )
        XCTAssertEqual(expected, "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789")
        XCTAssertTrue(OmniUpdateChecksumVerifier.verify(
            actualHex: "ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789",
            expectedHex: expected!
        ))
        XCTAssertFalse(OmniUpdateChecksumVerifier.verify(actualHex: "short", expectedHex: expected!))
        XCTAssertNil(OmniUpdateChecksumVerifier.parseExpectedSHA256(from: "invalid checksum line"))
    }

    func testUpdateSchedulePolicyAndInstallScriptBuilder() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertTrue(OmniUpdateSchedulePolicy.shouldAutoCheck(now: base, lastCheckDate: nil, autoCheckEnabled: true, isFullScreen: false))
        XCTAssertFalse(OmniUpdateSchedulePolicy.shouldAutoCheck(now: base, lastCheckDate: nil, autoCheckEnabled: false, isFullScreen: false))
        XCTAssertFalse(OmniUpdateSchedulePolicy.shouldAutoCheck(now: base, lastCheckDate: nil, autoCheckEnabled: true, isFullScreen: true))
        XCTAssertFalse(OmniUpdateSchedulePolicy.shouldAutoCheck(
            now: base.addingTimeInterval(3600),
            lastCheckDate: base,
            autoCheckEnabled: true,
            isFullScreen: false
        ))
        XCTAssertTrue(OmniUpdateSchedulePolicy.shouldAutoCheck(
            now: base.addingTimeInterval(86_400),
            lastCheckDate: base,
            autoCheckEnabled: true,
            isFullScreen: false
        ))

        XCTAssertFalse(OmniUpdateSchedulePolicy.shouldNotify(latestVersion: "1.1.0", skippedVersion: "v1.1.0"))
        XCTAssertTrue(OmniUpdateSchedulePolicy.shouldNotify(latestVersion: "1.2.0", skippedVersion: "1.1.0"))

        // 三阶段自动更新弹窗策略校验
        XCTAssertTrue(
            OmniUpdateSchedulePolicy.shouldPresentUpdatePrompt(
                latestVersion: "1.2.0",
                skippedVersion: "1.2.0",
                lastPromptedVersion: "1.2.0",
                userInitiated: true,
                isFullScreen: true
            ),
            "用户手动点击检查更新时必须立即弹出更新详情窗"
        )
        XCTAssertTrue(
            OmniUpdateSchedulePolicy.shouldPresentUpdatePrompt(
                latestVersion: "1.2.0",
                skippedVersion: nil,
                lastPromptedVersion: nil,
                userInitiated: false,
                isFullScreen: false
            )
        )
        XCTAssertFalse(
            OmniUpdateSchedulePolicy.shouldPresentUpdatePrompt(
                latestVersion: "1.2.0",
                skippedVersion: nil,
                lastPromptedVersion: "1.2.0",
                userInitiated: false,
                isFullScreen: false
            ),
            "同版本后台已提示过不再重复弹窗打扰"
        )
        XCTAssertFalse(
            OmniUpdateSchedulePolicy.shouldPresentUpdatePrompt(
                latestVersion: "1.2.0",
                skippedVersion: "1.2.0",
                lastPromptedVersion: nil,
                userInitiated: false,
                isFullScreen: false
            )
        )
        XCTAssertFalse(
            OmniUpdateSchedulePolicy.shouldPresentUpdatePrompt(
                latestVersion: "1.2.0",
                skippedVersion: nil,
                lastPromptedVersion: nil,
                userInitiated: false,
                isFullScreen: true
            )
        )

        let signedScript = OmniUpdateInstallScriptBuilder.buildScript(
            parentPID: 4242,
            dmgPath: "/tmp/Torus-1.2.0.dmg",
            targetAppPath: "/Applications/Torus.app",
            localSignIdentity: "Torus Local Signer"
        )
        XCTAssertTrue(signedScript.contains("/usr/bin/hdiutil attach"))
        XCTAssertTrue(signedScript.contains("CFBundleIdentifier"))
        XCTAssertTrue(signedScript.contains("/usr/bin/ditto"))
        XCTAssertTrue(signedScript.contains("/usr/bin/xattr -cr"))
        XCTAssertTrue(signedScript.contains("Torus Local Signer"))
        XCTAssertTrue(signedScript.contains("/usr/bin/codesign --force"))
        XCTAssertTrue(signedScript.contains("/usr/bin/open \"$TARGET_APP\""))

        let unsignedScript = OmniUpdateInstallScriptBuilder.buildScript(
            parentPID: 4242,
            dmgPath: "/tmp/Torus-1.2.0.dmg",
            targetAppPath: "/Applications/Torus.app",
            localSignIdentity: nil
        )
        XCTAssertTrue(unsignedScript.contains("LOCAL_SIGN_IDENTITY=''"))
    }

    func testColorFormatConverterAndBluetoothAudioMatcher() {
        let pureRed = OmniRGBAColor(red: 1.0, green: 0.0, blue: 0.0, alpha: 1.0)
        XCTAssertEqual(OmniColorFormatConverter.hexString(from: pureRed), "#FF0000")
        XCTAssertEqual(OmniColorFormatConverter.rgbString(from: pureRed), "rgb(255, 0, 0)")
        XCTAssertEqual(OmniColorFormatConverter.hslString(from: pureRed), "hsl(0, 100%, 50%)")

        let translucent = OmniRGBAColor(red: 0.0, green: 0.502, blue: 1.0, alpha: 0.5)
        XCTAssertTrue(OmniColorFormatConverter.hexString(from: translucent).hasPrefix("#0080FF"))
        XCTAssertTrue(OmniColorFormatConverter.rgbString(from: translucent).hasPrefix("rgba("))
        XCTAssertTrue(OmniColorFormatConverter.hslString(from: translucent).hasPrefix("hsla("))

        let outputs = [
            OmniAudioOutputDevice(id: 10, uid: "built-in", name: "Mac mini Speakers", isCurrent: true),
            OmniAudioOutputDevice(id: 22, uid: "bt-airpods", name: "Studio AirPods Pro", isCurrent: false, isBluetooth: true)
        ]
        let airPods = OmniPeripheralInfo(id: "AA:BB", name: "Studio AirPods Pro", kind: .airPods, isConnected: true)
        let mouse = OmniPeripheralInfo(id: "CC:DD", name: "Magic Mouse", kind: .mouse, isConnected: true)
        let disconnectedPods = OmniPeripheralInfo(id: "EE:FF", name: "Studio AirPods Pro", kind: .airPods, isConnected: false)

        XCTAssertEqual(OmniBluetoothAudioMatcher.matchingOutputDevice(for: airPods, in: outputs)?.id, 22)
        XCTAssertNil(OmniBluetoothAudioMatcher.matchingOutputDevice(for: mouse, in: outputs))
        XCTAssertNil(OmniBluetoothAudioMatcher.matchingOutputDevice(for: disconnectedPods, in: outputs))
    }

    func testSceneProfileAutoSwitchAndNetworkDiagnosticsParser() {
        XCTAssertEqual(
            OmniSceneProfileAutoSwitchResolver.recommendedProfile(isPluggedIn: true, hasExternalDisplay: true, currentProfile: nil),
            .desk
        )
        XCTAssertEqual(
            OmniSceneProfileAutoSwitchResolver.recommendedProfile(isPluggedIn: false, hasExternalDisplay: false, currentProfile: .desk),
            .batterySaver
        )
        XCTAssertNil(
            OmniSceneProfileAutoSwitchResolver.recommendedProfile(isPluggedIn: true, hasExternalDisplay: true, currentProfile: .presentation)
        )

        let macPing = """
        PING 1.1.1.1 (1.1.1.1): 56 data bytes
        64 bytes from 1.1.1.1: icmp_seq=0 ttl=57 time=14.212 ms
        64 bytes from 1.1.1.1: icmp_seq=1 ttl=57 time=18.438 ms
        --- 1.1.1.1 ping statistics ---
        2 packets transmitted, 2 packets received, 0.0% packet loss
        round-trip min/avg/max/stddev = 14.212/16.325/18.438/2.113 ms
        """
        XCTAssertEqual(OmniNetworkDiagnosticsParser.parsePingLatencyMs(from: macPing) ?? -1, 16.325, accuracy: 0.001)

        let fallbackPing = "64 bytes from 192.168.1.1: icmp_seq=0 ttl=64 time=2.45 ms"
        XCTAssertEqual(OmniNetworkDiagnosticsParser.parsePingLatencyMs(from: fallbackPing) ?? -1, 2.45, accuracy: 0.001)

        let ipJSON = #"{"ip":"203.0.113.42","country":"Japan","city":"Tokyo"}"#.data(using: .utf8)!
        let parsedIP = OmniNetworkDiagnosticsParser.parsePublicIPJSON(from: ipJSON)
        XCTAssertEqual(parsedIP?.ip, "203.0.113.42")
        XCTAssertEqual(parsedIP?.location, "Japan · Tokyo")
    }

    func testAwakeNaturalExpiryAndChargeTargetAlertHysteresis() async {
        let driver = StubAwakeDriver()
        let provider = OmniAwakeProvider(driver: driver)
        let stream = provider.stateStream()

        let collectTask = Task<[OmniAwakeSnapshot], Never> {
            var collected: [OmniAwakeSnapshot] = []
            for await snap in stream {
                collected.append(snap)
                if !snap.isEngaged && snap.didExpireNaturally {
                    break
                }
            }
            return collected
        }

        let started = await provider.engage(mode: .lockScreenAllowed, timeoutSeconds: 1)
        XCTAssertTrue(started)
        let snapshots = await collectTask.value
        XCTAssertTrue(snapshots.contains(where: { !$0.isEngaged && $0.didExpireNaturally }))

        // Manual disengage must NOT trigger didExpireNaturally
        _ = await provider.engage(mode: .lockScreenAllowed, timeoutSeconds: 60)
        await provider.disengage()
        var manualSnap: OmniAwakeSnapshot?
        for await snap in provider.stateStream() {
            manualSnap = snap
            break
        }
        XCTAssertEqual(manualSnap?.isEngaged, false)
        XCTAssertEqual(manualSnap?.didExpireNaturally, false)

        let chargeCoord = OmniChargeTargetAlertCoordinator()
        let eval1 = await chargeCoord.evaluate(batteryPercent: 79, isCharging: true, isInternalBatteryPresent: true, enabled: true, targetPercent: 80)
        XCTAssertFalse(eval1)
        let eval2 = await chargeCoord.evaluate(batteryPercent: 80, isCharging: true, isInternalBatteryPresent: true, enabled: true, targetPercent: 80)
        XCTAssertTrue(eval2)
        let eval3 = await chargeCoord.evaluate(batteryPercent: 85, isCharging: true, isInternalBatteryPresent: true, enabled: true, targetPercent: 80)
        XCTAssertFalse(eval3)
        // Drop >= 5% below target resets cooldown for the next cycle
        let eval4 = await chargeCoord.evaluate(batteryPercent: 75, isCharging: true, isInternalBatteryPresent: true, enabled: true, targetPercent: 80)
        XCTAssertFalse(eval4)
        let eval5 = await chargeCoord.evaluate(batteryPercent: 82, isCharging: true, isInternalBatteryPresent: true, enabled: true, targetPercent: 80)
        XCTAssertTrue(eval5)
    }

    func testLegacyAppearancePreferencesBackwardCompatibility() throws {
        let legacyJSON = #"{}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: legacyJSON)
        XCTAssertTrue(decoded.autoCheckUpdatesEnabled)
        XCTAssertNil(decoded.skippedUpdateVersion)
        XCTAssertTrue(decoded.peripheralLowBatteryAlertEnabled)
        XCTAssertEqual(decoded.peripheralLowBatteryThresholdPercent, 15)
        XCTAssertFalse(decoded.chargeTargetReminderEnabled)
        XCTAssertEqual(decoded.chargeTargetPercent, 80)
        XCTAssertTrue(decoded.awakeCompletionReminderEnabled)
        XCTAssertNil(decoded.activeSceneProfile)
        XCTAssertFalse(decoded.autoSwitchSceneProfileEnabled)
        XCTAssertEqual(decoded.visualTheme, .classic)
    }

    func testVisualThemeAllEightCasesAndPreferencesRoundTrip() throws {
        XCTAssertEqual(
            OmniVisualTheme.allCases,
            [.classic, .intelligence, .neon, .nightSky, .aurora, .synthwave, .ember, .abyss]
        )

        var original = OmniPreferencesStore.AppearancePreferences()
        original.visualTheme = .synthwave
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: encoded)
        XCTAssertEqual(decoded.visualTheme, .synthwave)

        var scene = OmniSceneState()
        decoded.apply(to: &scene)
        XCTAssertEqual(scene.visualTheme, .synthwave)
        XCTAssertEqual(OmniDockRenderKey(from: scene).visualTheme, .synthwave)
    }
}

private final class StubAwakeDriver: OmniPowerAssertionDriver, @unchecked Sendable {
    func createAssertion(mode: OmniAwakeMode, reason: String) -> UInt32? { 77 }
    func releaseAssertion(id: UInt32) {}
    func verifyAssertionActive(id: UInt32) -> Bool { true }
}
