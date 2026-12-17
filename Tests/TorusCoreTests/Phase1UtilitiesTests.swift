import XCTest
import Foundation
@testable import TorusCore

final class Phase1UtilitiesTests: XCTestCase {

    // MARK: - 1. 屏幕取色格式与色板历史去重上限
    func testColorSwatchFormatsAndHistoryDedupCap() {
        let swatch = OmniColorSwatch(
            color: OmniRGBAColor(red: 1.0, green: 0.5, blue: 0.0, alpha: 1.0)
        )
        XCTAssertEqual(swatch.hexString, "#FF8000")
        XCTAssertEqual(swatch.rgbString, "rgb(255, 128, 0)")
        XCTAssertEqual(swatch.hslString, "hsl(30, 100%, 50%)")
        XCTAssertEqual(swatch.swiftUICodeString, "Color(red: 1.000, green: 0.500, blue: 0.000)")

        var history: [OmniColorSwatch] = []
        for idx in 0..<10 {
            let item = OmniColorSwatch(
                color: OmniRGBAColor(red: Double(idx) / 10.0, green: 0.2, blue: 0.3, alpha: 1.0)
            )
            history = OmniColorSwatchHistory.appending(item, to: history)
        }
        XCTAssertEqual(history.count, OmniColorSwatchHistory.maxCount)

        // 插入重复 HEX 时应去重并提到首位
        let dup = OmniColorSwatch(
            color: OmniRGBAColor(red: 1.0, green: 0.5, blue: 0.0, alpha: 1.0)
        )
        history = OmniColorSwatchHistory.appending(dup, to: history)
        history = OmniColorSwatchHistory.appending(
            OmniColorSwatch(color: OmniRGBAColor(red: 0.0, green: 0.0, blue: 1.0, alpha: 1.0)),
            to: history
        )
        history = OmniColorSwatchHistory.appending(dup, to: history)
        XCTAssertEqual(history.first?.hexString, "#FF8000")
        XCTAssertEqual(history.filter { $0.hexString == "#FF8000" }.count, 1)
    }

    // MARK: - 2. Quarantine 属性解析与批量退出应用安全过滤
    func testQuarantineParserAndQuitAppSafelist() {
        let parsed = OmniSystemMaintenanceProvider.parseQuarantineValue(
            "0081;65a1b2c3;Safari;",
            targetPath: "/Applications/Demo.app",
            appName: "Demo"
        )
        XCTAssertTrue(parsed.hasQuarantineAttribute)
        XCTAssertEqual(parsed.flagsHex, "0081")
        XCTAssertEqual(parsed.agentName, "Safari")
        XCTAssertNotNil(parsed.timestamp)

        let emptyParsed = OmniSystemMaintenanceProvider.parseQuarantineValue(
            "   ",
            targetPath: "/Applications/Demo.app",
            appName: "Demo"
        )
        XCTAssertFalse(emptyParsed.hasQuarantineAttribute)

        let filtered = OmniSystemMaintenanceProvider.filterQuitCandidateBundleIDs(
            candidates: [
                ("com.apple.finder", true),
                ("com.torus.app", true),
                ("com.custom.self", true),
                ("com.apple.TextEdit", true),
                ("com.background.agent", false),
                ("com.apple.TextEdit", true)
            ],
            selfBundleID: "com.custom.self"
        )
        XCTAssertEqual(filtered, ["com.apple.TextEdit"])
    }

    // MARK: - 3. 缓存与大文件扫描器及废纸篓清空隔离沙盒验证
    func testStorageCleanerScanAndTrashIsolation() throws {
        let fm = FileManager.default
        let sandboxRoot = fm.temporaryDirectory.appendingPathComponent("torus-phase1-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: sandboxRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sandboxRoot) }

        let ddRoot = OmniStorageCleaner.rootURL(for: .xcodeDerivedData, homeDirectory: sandboxRoot)
        let projectCache = ddRoot.appendingPathComponent("SampleProject-abc", isDirectory: true)
        try fm.createDirectory(at: projectCache, withIntermediateDirectories: true)
        let payloadA = projectCache.appendingPathComponent("build.bin")
        try Data(repeating: 0xAA, count: 4096).write(to: payloadA)

        let dlRoot = OmniStorageCleaner.rootURL(for: .downloadsLargeFiles, homeDirectory: sandboxRoot)
        try fm.createDirectory(at: dlRoot, withIntermediateDirectories: true)
        let smallFile = dlRoot.appendingPathComponent("tiny.txt")
        let bigFile = dlRoot.appendingPathComponent("installer.dmg")
        try Data(repeating: 0x01, count: 64).write(to: smallFile)
        try Data(repeating: 0x02, count: 16384).write(to: bigFile)

        let entries = OmniStorageCleaner.scan(
            categories: [.xcodeDerivedData, .downloadsLargeFiles],
            homeDirectory: sandboxRoot,
            largeDownloadMinBytes: 8192
        )
        XCTAssertEqual(entries.count, 2)
        XCTAssertFalse(entries.contains(where: { $0.name == "tiny.txt" }))
        XCTAssertTrue(entries.contains(where: { $0.name == "installer.dmg" }))

        // 验证空废纸篓方法在自定义临时目录下的安全统计与删除
        let fakeTrash = sandboxRoot.appendingPathComponent(".Trash", isDirectory: true)
        try fm.createDirectory(at: fakeTrash, withIntermediateDirectories: true)
        let trashedSample = fakeTrash.appendingPathComponent("old.log")
        try Data(repeating: 0x07, count: 1024).write(to: trashedSample)
        let emptyReport = OmniSystemMaintenanceProvider.emptyTrash(in: fakeTrash)
        XCTAssertEqual(emptyReport.removedItemCount, 1)
        XCTAssertEqual(emptyReport.failedItemCount, 0)
        XCTAssertFalse(fm.fileExists(atPath: trashedSample.path))
    }

    // MARK: - 4. Phase 1 URL 路由与命令面板校验
    func testPhase1URLRoutesAndCommandCatalog() {
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://action/colorpicker")!), .pickScreenColor)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://action/pickcolor")!), .pickScreenColor)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://toggle/stagemanager")!), .toggleStageManager)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://toggle/hiddenfiles")!), .toggleHiddenFiles)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://toggle/dockautohide")!), .toggleDockAutoHide)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://action/emptytrash")!), .emptyTrash)
        XCTAssertEqual(OmniURLRouteParser.parse(URL(string: "torus://action/quitallapps")!), .quitAllApps)

        let catalog = OmniCommandPaletteEngine.buildCatalog(scene: OmniSceneState())
        XCTAssertTrue(catalog.contains(where: { $0.action == .pickScreenColor }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .toggleStageManager }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .toggleHiddenFiles }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .toggleDockAutoHide }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .openStorageCleaner }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .emptyTrash }))
        XCTAssertTrue(catalog.contains(where: { $0.action == .quitAllApps }))
    }
}
