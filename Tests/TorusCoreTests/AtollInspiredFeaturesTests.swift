import Foundation
import XCTest
@testable import TorusCore

final class AtollInspiredFeaturesTests: XCTestCase {
    func testFocusTimerLifecyclePauseResumeExtendAndZeroDriftCompletion() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var timer = OmniFocusTimerEngine.start(minutes: 25, label: "Deep Work", now: t0)
        XCTAssertEqual(timer.phase, .running)
        XCTAssertEqual(timer.totalSeconds, 1500)
        XCTAssertEqual(timer.remainingSeconds(at: t0), 1500)
        XCTAssertEqual(timer.formattedRemaining(at: t0), "25:00")
        XCTAssertFalse(timer.hasReachedCompletion(at: t0.addingTimeInterval(1499)))

        // 经过 5 分钟后暂停
        let t5m = t0.addingTimeInterval(300)
        timer = OmniFocusTimerEngine.pause(timer, now: t5m)
        XCTAssertEqual(timer.phase, .paused)
        XCTAssertEqual(timer.remainingSeconds(at: t5m.addingTimeInterval(600)), 1200)
        XCTAssertEqual(timer.formattedRemaining(at: t5m), "20:00")

        // 暂停态续时 +5 分钟
        timer = OmniFocusTimerEngine.extend(timer, addMinutes: 5, now: t5m)
        XCTAssertEqual(timer.remainingSeconds(at: t5m), 1500)
        XCTAssertEqual(timer.totalSeconds, 1800)

        // 恢复运行并在跨越绝对截止时间后立即感知完成（熄屏零漂移）
        let tResume = t5m.addingTimeInterval(100)
        timer = OmniFocusTimerEngine.resume(timer, now: tResume)
        XCTAssertEqual(timer.phase, .running)
        XCTAssertEqual(timer.remainingSeconds(at: tResume.addingTimeInterval(90)), 1410)
        XCTAssertTrue(timer.hasReachedCompletion(at: tResume.addingTimeInterval(1500)))

        let completed = OmniFocusTimerEngine.markCompleted(timer)
        XCTAssertEqual(completed.phase, .completed)
        XCTAssertEqual(completed.progress(at: tResume), 1.0, accuracy: 0.001)

        // 超过 1 小时格式化为 H:MM:SS
        let longTimer = OmniFocusTimerEngine.start(minutes: 90, now: t0)
        XCTAssertEqual(longTimer.formattedRemaining(at: t0), "1:30:00")
    }

    func testLiveHUDNoticeDurationClampingAndProgressNormalization() {
        let clampedLow = OmniLiveHUDNotice(
            symbolName: "bolt.fill",
            title: "Power",
            detail: "  ",
            tint: .green,
            progress: -0.4,
            durationSeconds: 0.1
        )
        XCTAssertNil(clampedLow.detail)
        XCTAssertEqual(clampedLow.progress ?? -1, 0.0, accuracy: 0.001)
        XCTAssertEqual(clampedLow.durationSeconds, 0.8, accuracy: 0.001)

        let clampedHigh = OmniLiveHUDNotice(
            symbolName: "timer",
            title: "Done",
            detail: "25:00",
            tint: .brand,
            progress: 1.8,
            durationSeconds: 99.0
        )
        XCTAssertEqual(clampedHigh.detail, "25:00")
        XCTAssertEqual(clampedHigh.progress ?? -1, 1.0, accuracy: 0.001)
        XCTAssertEqual(clampedHigh.durationSeconds, 5.0, accuracy: 0.001)
    }

    func testAirDropPayloadBuilderHandlesFilesImagesLinksAndText() {
        let fileEntry = OmniClipboardEntry(
            text: "Archive.zip",
            contentKind: .file,
            filePaths: ["/tmp/missing.zip", "/tmp/report.pdf"]
        )
        let filePayload = OmniAirDropPayloadBuilder.buildPayload(
            for: fileEntry,
            fileExists: { $0 == "/tmp/report.pdf" }
        )
        XCTAssertEqual(filePayload, .fileURLs([URL(fileURLWithPath: "/tmp/report.pdf")]))

        let linkEntry = OmniClipboardEntry(text: "https://torus.lunvexai.com", contentKind: .link)
        XCTAssertEqual(
            OmniAirDropPayloadBuilder.buildPayload(for: linkEntry),
            .webURL(URL(string: "https://torus.lunvexai.com")!)
        )

        let rawBytes = Data([0x89, 0x50, 0x4E, 0x47])
        let imageEntry = OmniClipboardEntry(text: "Screenshot", contentKind: .image, ocrText: "OCR fallback")
        XCTAssertEqual(
            OmniAirDropPayloadBuilder.buildPayload(for: imageEntry, imageData: rawBytes),
            .imageData(rawBytes)
        )
        XCTAssertEqual(
            OmniAirDropPayloadBuilder.buildPayload(for: imageEntry, imageData: nil),
            .plainText("OCR fallback")
        )

        let textEntry = OmniClipboardEntry(text: "Hello Torus", contentKind: .text)
        XCTAssertEqual(
            OmniAirDropPayloadBuilder.buildPayload(for: textEntry, fullText: "Hello Full Torus"),
            .plainText("Hello Full Torus")
        )
    }

    func testURLRouteParserFocusTimerRoutes() {
        XCTAssertEqual(
            OmniURLRouteParser.parse(URL(string: "torus://timer/start?minutes=25")!),
            .startFocusTimer(minutes: 25)
        )
        XCTAssertEqual(
            OmniURLRouteParser.parse(URL(string: "torus://timer/start?minutes=999")!),
            .startFocusTimer(minutes: 360)
        )
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://timer/pause")!), .pauseFocusTimer)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://timer/resume")!), .resumeFocusTimer)
        XCTAssertEqual(
            OmniURLRouteParser.parse(URL(string: "torus://timer/add?minutes=10")!),
            .extendFocusTimer(minutes: 10)
        )
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://timer/stop")!), .stopFocusTimer)
        XCTAssertNil(OmniURLRouteParser.parse(URL(string: "torus://timer/unknown")!))
    }

    func testCommandPaletteFocusTimerCatalogAndNaturalLanguageFallback() {
        var scene = OmniSceneState()
        let idleCatalog = OmniCommandPaletteEngine.buildCatalog(scene: scene)
        XCTAssertTrue(idleCatalog.contains(where: { $0.action == .startFocusTimer(minutes: 25) }))
        XCTAssertFalse(idleCatalog.contains(where: { $0.action == .stopFocusTimer }))

        scene.focusTimer = OmniFocusTimerEngine.start(minutes: 15)
        let runningCatalog = OmniCommandPaletteEngine.buildCatalog(scene: scene)
        XCTAssertTrue(runningCatalog.contains(where: { $0.action == .toggleFocusTimerPause }))
        XCTAssertTrue(runningCatalog.contains(where: { $0.action == .extendFocusTimer(minutes: 5) }))
        XCTAssertTrue(runningCatalog.contains(where: { $0.action == .stopFocusTimer }))

        XCTAssertTrue(
            OmniCommandPaletteEngine.parseNaturalLanguageFallback(query: "帮我计时 10 分钟", scene: scene)
                .contains(.startFocusTimer(minutes: 10))
        )
        XCTAssertTrue(
            OmniCommandPaletteEngine.parseNaturalLanguageFallback(query: "停止计时", scene: scene)
                .contains(.stopFocusTimer)
        )
    }

    func testPreferencesPersistenceRoundTripForLiveHUDFeedback() throws {
        var appearance = OmniPreferencesStore.AppearancePreferences()
        XCTAssertTrue(appearance.showsLiveHUDFeedback)
        appearance.showsLiveHUDFeedback = false

        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        XCTAssertFalse(decoded.showsLiveHUDFeedback)

        let legacyDecoded = try JSONDecoder().decode(
            OmniPreferencesStore.AppearancePreferences.self,
            from: Data("{}".utf8)
        )
        XCTAssertTrue(legacyDecoded.showsLiveHUDFeedback)
    }
}
