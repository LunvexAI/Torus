import Foundation
import XCTest
@testable import TorusCore

final class MacToolsInspiredAndStabilityTests: XCTestCase {
    func testBoundedProcessRunnerStatusSuccessFailureAndTimeout() {
        let ok = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/bin/echo",
            arguments: ["torus-ok"],
            timeout: 2.0
        )
        XCTAssertFalse(ok.timedOut)
        XCTAssertEqual(ok.exitCode, 0)
        XCTAssertEqual(String(data: ok.output, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), "torus-ok")

        let fail = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/false",
            arguments: [],
            timeout: 2.0
        )
        XCTAssertFalse(fail.timedOut)
        XCTAssertEqual(fail.exitCode, 1)

        let timeoutRes = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/bin/sleep",
            arguments: ["5"],
            timeout: 0.2
        )
        XCTAssertTrue(timeoutRes.timedOut)
        XCTAssertEqual(timeoutRes.exitCode, -1)

        let missingRes = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/nonexistent/torus/binary",
            arguments: [],
            timeout: 1.0
        )
        XCTAssertFalse(missingRes.timedOut)
        XCTAssertEqual(missingRes.exitCode, -1)
    }

    func testMountedVolumeEjectableClassification() {
        let rootVol = OmniMountedVolumeInfo(
            name: "Macintosh HD",
            mountPath: "/",
            totalBytes: 1_000_000,
            availableBytes: 500_000,
            isRemovable: false,
            isInternal: true,
            isRootVolume: true
        )
        let usbVol = OmniMountedVolumeInfo(
            name: "TorusUSB",
            mountPath: "/Volumes/TorusUSB",
            totalBytes: 1_000_000,
            availableBytes: 500_000,
            isRemovable: true,
            isInternal: false,
            isRootVolume: false
        )
        let externalNVMe = OmniMountedVolumeInfo(
            name: "WorkSSD",
            mountPath: "/Volumes/WorkSSD",
            totalBytes: 1_000_000,
            availableBytes: 500_000,
            isRemovable: false,
            isInternal: false,
            isRootVolume: false
        )
        let internalPartition = OmniMountedVolumeInfo(
            name: "Data",
            mountPath: "/System/Volumes/Data",
            totalBytes: 1_000_000,
            availableBytes: 500_000,
            isRemovable: false,
            isInternal: true,
            isRootVolume: false
        )

        XCTAssertFalse(rootVol.isEjectable)
        XCTAssertTrue(usbVol.isEjectable)
        XCTAssertTrue(externalNVMe.isEjectable)
        XCTAssertFalse(internalPartition.isEjectable)

        let ejectables = OmniVolumeEjector.ejectableVolumes(from: [rootVol, usbVol, externalNVMe, internalPartition])
        XCTAssertEqual(ejectables.map(\.name), ["TorusUSB", "WorkSSD"])

        let rejected = OmniVolumeEjector.ejectVolume(mountPath: "/", volumeName: "Macintosh HD")
        XCTAssertFalse(rejected.succeeded)
    }

    func testAppInputSourceMatcherAndUpsert() {
        let abcRule = OmniAppInputSourceRule(
            bundleIdentifier: " com.apple.Terminal ",
            appName: "Terminal",
            inputSourceID: "com.apple.keylayout.ABC",
            inputSourceName: "ABC",
            isEnabled: true
        )
        let disabledRule = OmniAppInputSourceRule(
            bundleIdentifier: "com.apple.Notes",
            appName: "Notes",
            inputSourceID: "com.apple.inputmethod.SCIM.ITABC",
            inputSourceName: "Pinyin",
            isEnabled: false
        )

        let matched = OmniAppInputSourceMatcher.resolveTargetInputSource(
            forBundleID: "COM.APPLE.TERMINAL",
            rules: [abcRule, disabledRule],
            currentInputSourceID: "com.apple.inputmethod.SCIM.ITABC",
            autoSwitchEnabled: true,
            excludedBundleIDs: ["com.torus.app"]
        )
        XCTAssertEqual(matched?.inputSourceID, "com.apple.keylayout.ABC")

        // 已是目标输入法时不重复触发
        XCTAssertNil(OmniAppInputSourceMatcher.resolveTargetInputSource(
            forBundleID: "com.apple.Terminal",
            rules: [abcRule],
            currentInputSourceID: "com.apple.keylayout.ABC",
            autoSwitchEnabled: true
        ))

        // 禁用规则、总开关关闭、或自身 Bundle ID 均跳过
        XCTAssertNil(OmniAppInputSourceMatcher.resolveTargetInputSource(
            forBundleID: "com.apple.Notes",
            rules: [disabledRule],
            currentInputSourceID: "com.apple.keylayout.ABC",
            autoSwitchEnabled: true
        ))
        XCTAssertNil(OmniAppInputSourceMatcher.resolveTargetInputSource(
            forBundleID: "com.apple.Terminal",
            rules: [abcRule],
            currentInputSourceID: "com.apple.inputmethod.SCIM.ITABC",
            autoSwitchEnabled: false
        ))
        XCTAssertNil(OmniAppInputSourceMatcher.resolveTargetInputSource(
            forBundleID: "com.torus.app",
            rules: [OmniAppInputSourceRule(bundleIdentifier: "com.torus.app", appName: "Torus", inputSourceID: "x", inputSourceName: "x")],
            currentInputSourceID: "y",
            autoSwitchEnabled: true,
            excludedBundleIDs: ["com.torus.app"]
        ))

        // Upsert 覆盖同 Bundle ID 并保留原 Rule ID
        let updatedRule = OmniAppInputSourceRule(
            bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal",
            inputSourceID: "com.apple.keylayout.US",
            inputSourceName: "U.S.",
            isEnabled: true
        )
        let list = OmniAppInputSourceMatcher.upsertRule(updatedRule, in: [abcRule, disabledRule])
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list[0].id, abcRule.id)
        XCTAssertEqual(list[0].inputSourceID, "com.apple.keylayout.US")
    }

    func testURLRouteParserValidAndInvalidRoutes() {
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://open")!), .openPanel(nil))
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://panel/vitals")!), .openPanel(.systemVitalsDetails))
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://clipboard")!), .openClipboard)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://settings")!), .openSettings)
        XCTAssertEqual(
            OmniURLRouteParser.parse(URL(string: "torus://awake/on?mode=display&minutes=90")!),
            .engageAwake(mode: .displayAlwaysOn, durationSeconds: 5400)
        )
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://awake/off")!), .disengageAwake)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://profile/presentation")!), .applySceneProfile(.presentation))
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://toggle/truetone")!), .toggleTrueTone)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://toggle/nightshift")!), .toggleNightShift)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://action/sleepdisplay")!), .sleepDisplay)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://action/ejectall")!), .ejectAllExternalVolumes)

        XCTAssertNil(OmniURLRouteParser.parse(URL(string: "https://torus.lunvexai.com")!))
        XCTAssertNil(OmniURLRouteParser.parse(URL(string: "torus://unknown")!))
        XCTAssertNil(OmniURLRouteParser.parse(URL(string: "torus://toggle/invalid")!))
    }

    func testCommandPaletteIncludesTrueToneSleepAndEjectableVolumes() {
        var scene = OmniSceneState()
        scene.systemVitals.mountedVolumes = [
            OmniMountedVolumeInfo(
                name: "BackupSSD",
                mountPath: "/Volumes/BackupSSD",
                totalBytes: 2_000_000,
                availableBytes: 1_000_000,
                isRemovable: false,
                isInternal: false,
                isRootVolume: false
            )
        ]

        let catalog = OmniCommandPaletteEngine.buildCatalog(scene: scene)
        XCTAssertTrue(catalog.contains(where: { $0.action == .toggleTrueTone }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .sleepDisplay }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .ejectVolume(mountPath: "/Volumes/BackupSSD", name: "BackupSSD") }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .ejectAllExternalVolumes }))

        let ejectHits = OmniCommandPaletteEngine.search(query: "BackupSSD eject", in: catalog)
        XCTAssertEqual(ejectHits.first?.action, .ejectVolume(mountPath: "/Volumes/BackupSSD", name: "BackupSSD"))
    }

    func testPreferencesPersistenceRoundTripForAutoInputRules() throws {
        var appearance = OmniPreferencesStore.AppearancePreferences()
        appearance.autoSwitchInputSourceEnabled = true
        appearance.appInputSourceRules = [
            OmniAppInputSourceRule(
                bundleIdentifier: "com.apple.dt.Xcode",
                appName: "Xcode",
                inputSourceID: "com.apple.keylayout.ABC",
                inputSourceName: "ABC",
                isEnabled: true
            )
        ]

        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        XCTAssertTrue(decoded.autoSwitchInputSourceEnabled)
        XCTAssertEqual(decoded.appInputSourceRules.count, 1)
        XCTAssertEqual(decoded.appInputSourceRules[0].bundleIdentifier, "com.apple.dt.xcode")

        // 老版本 JSON 缺失新增字段时安全回落默认值
        let legacyDecoded = try JSONDecoder().decode(
            OmniPreferencesStore.AppearancePreferences.self,
            from: Data("{}".utf8)
        )
        XCTAssertFalse(legacyDecoded.autoSwitchInputSourceEnabled)
        XCTAssertTrue(legacyDecoded.appInputSourceRules.isEmpty)
    }
}
