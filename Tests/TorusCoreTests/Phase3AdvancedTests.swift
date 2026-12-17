import XCTest
import Foundation
@testable import TorusCore

final class Phase3AdvancedTests: XCTestCase {

    // MARK: - 1. 多步骤延迟工作流触发器与延迟钳制
    func testWorkflowTriggersAndDelayNormalization() {
        let normalized = OmniWorkflowExecutionPlan.normalize([
            .delaySeconds(0),
            .delaySeconds(180),
            .startFocusTimer(minutes: 999),
            .showLiveHUD(title: "  CI Done  ", detail: "   ")
        ])
        XCTAssertEqual(normalized[0], .delaySeconds(1))
        XCTAssertEqual(normalized[1], .delaySeconds(60))
        XCTAssertEqual(normalized[2], .startFocusTimer(minutes: 360))
        XCTAssertEqual(normalized[3], .showLiveHUD(title: "CI Done", detail: nil))

        let dailyRule = OmniAutomationRule(
            name: "Morning",
            isEnabled: true,
            trigger: .dailySchedule(hour: 9, minute: 30),
            actions: [.setDarkMode(false)]
        )
        let launchRule = OmniAutomationRule(
            name: "Xcode",
            isEnabled: true,
            trigger: .appLaunched("Xcode"),
            actions: [.startFocusTimer(minutes: 25)]
        )
        let focusRule = OmniAutomationRule(
            name: "Break",
            isEnabled: true,
            trigger: .focusTimerCompleted,
            actions: [.showLiveHUD(title: "Done", detail: nil)]
        )

        let before = OmniAutomationContext(currentHour: 9, currentMinute: 29, lastLaunchedAppName: nil, focusTimerPhase: .running)
        let after = OmniAutomationContext(currentHour: 9, currentMinute: 30, lastLaunchedAppName: "Xcode", focusTimerPhase: .completed)
        let matched = OmniAutomationEvaluator.matchingRules(
            rules: [dailyRule, launchRule, focusRule],
            previousContext: before,
            currentContext: after
        )
        XCTAssertEqual(matched.map(\.id), [dailyRule.id, launchRule.id, focusRule.id])
    }

    // MARK: - 2. 窗口分屏几何计算
    func testWindowLayoutCalculatorGeometry() {
        let visible = CGRect(x: 0, y: 25, width: 1600, height: 1000)

        let left = OmniWindowLayoutCalculator.targetFrame(for: .leftHalf, in: visible)
        XCTAssertEqual(left, CGRect(x: 0, y: 25, width: 800, height: 1000))

        let right = OmniWindowLayoutCalculator.targetFrame(for: .rightHalf, in: visible)
        XCTAssertEqual(right, CGRect(x: 800, y: 25, width: 800, height: 1000))

        let top = OmniWindowLayoutCalculator.targetFrame(for: .topHalf, in: visible)
        XCTAssertEqual(top, CGRect(x: 0, y: 525, width: 1600, height: 500))

        let bottom = OmniWindowLayoutCalculator.targetFrame(for: .bottomHalf, in: visible)
        XCTAssertEqual(bottom, CGRect(x: 0, y: 25, width: 1600, height: 500))

        let center = OmniWindowLayoutCalculator.targetFrame(for: .center80, in: visible)
        XCTAssertEqual(center, CGRect(x: 160, y: 125, width: 1280, height: 800))

        let maxRect = OmniWindowLayoutCalculator.targetFrame(for: .maximize, in: visible)
        XCTAssertEqual(maxRect, visible)
    }

    // MARK: - 3. LRC 多标签解析与二分查找
    func testLRCParserMultiTagAndBinarySearch() {
        let sampleLRC = """
        [ar:Test Artist]
        [00:12.50][01:05.00]Chorus line
        [00:05.25]First verse
        """
        let doc = OmniLRCParser.parse(lrcText: sampleLRC, trackKey: "song::artist")
        XCTAssertNotNil(doc)
        guard let doc else { return }
        XCTAssertFalse(doc.isPlainFallback)
        XCTAssertEqual(doc.lines.count, 3)
        XCTAssertEqual(doc.lines[0].text, "First verse")
        XCTAssertEqual(doc.lines[1].text, "Chorus line")
        XCTAssertEqual(doc.lines[1].timeSeconds, 12.5, accuracy: 0.01)
        XCTAssertEqual(doc.lines[2].timeSeconds, 65.0, accuracy: 0.01)

        XCTAssertNil(doc.activeLineIndex(at: 2.0))
        XCTAssertEqual(doc.activeLineIndex(at: 6.0), 0)
        XCTAssertEqual(doc.activeLineIndex(at: 20.0), 1)
        XCTAssertEqual(doc.activeLineIndex(at: 70.0), 2)
    }

    // MARK: - 4. 本地 HUD 推送文件校验与 URL Scheme 路由
    func testLocalHUDPushFileAndPhase3URLRoutes() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("torus-hud-push-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let pushURL = tempDir.appendingPathComponent("live-hud-push.json")
        let json = """
        {"id":"ci-1","symbolName":"checkmark.seal.fill","title":"  Build Succeeded  ","tint":"green","progress":1.5,"durationSeconds":9.0,"timestamp":1700000000}
        """
        try json.write(to: pushURL, atomically: true, encoding: .utf8)

        let payload = OmniLocalIconPluginLoader.loadHUDPushPayload(at: pushURL)
        XCTAssertNotNil(payload)
        XCTAssertEqual(payload?.title, "Build Succeeded")
        XCTAssertEqual(payload?.progress, 1.0)
        XCTAssertEqual(payload?.durationSeconds, 5.0)
        XCTAssertEqual(payload?.toHUDNotice().tint, .green)

        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://window/left")!), .applyWindowLayout(.leftHalf))
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://window/center")!), .applyWindowLayout(.center80))
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://window/maximize")!), .applyWindowLayout(.maximize))

        let parsedHUD = OmniURLRouteParser.parse(URL(string: "torus://hud/show?title=Deploy&detail=v1.0&tint=blue&progress=0.5")!)
        if case .showLiveHUD(let hudPayload) = parsedHUD {
            XCTAssertEqual(hudPayload.title, "Deploy")
            XCTAssertEqual(hudPayload.detail, "v1.0")
            XCTAssertEqual(hudPayload.progress, 0.5)
            XCTAssertEqual(hudPayload.toHUDNotice().tint, .blue)
        } else {
            XCTFail("Expected .showLiveHUD route")
        }

        let catalog = OmniCommandPaletteEngine.buildCatalog(
            scene: OmniSceneState(),
            windows: [OmniSwitchableWindowItem(pid: 42, ownerName: "Xcode", windowTitle: "Torus")]
        )
        XCTAssertTrue(catalog.contains(where: { $0.action == .applyWindowLayout(.leftHalf) }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .focusWindow(pid: 42, title: "Torus") }))
    }
}
