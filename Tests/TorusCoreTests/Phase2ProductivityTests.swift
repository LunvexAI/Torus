import XCTest
import Foundation
import CryptoKit
@testable import TorusCore

final class Phase2ProductivityTests: XCTestCase {

    // MARK: - 1. 剪贴板 AES-256-GCM 静态加密与明文向后兼容迁移
    @MainActor
    func testClipboardCryptoVaultAndSQLiteEncryptionRoundTrip() throws {
        let key = SymmetricKey(size: .bits256)
        let vault = OmniClipboardCryptoVault(injectedKey: key)

        let secret = "sk-torus-secret-token-123456"
        let cipher = vault.encryptString(secret)
        XCTAssertTrue(OmniClipboardCryptoVault.isEncryptedString(cipher))
        XCTAssertNotEqual(cipher, secret)
        XCTAssertEqual(vault.decryptString(cipher), secret)
        // 旧明文直接透传
        XCTAssertEqual(vault.decryptString("legacy plain text"), "legacy plain text")

        let fm = FileManager.default
        let dbURL = fm.temporaryDirectory.appendingPathComponent("torus-enc-\(UUID().uuidString).sqlite")
        defer { try? fm.removeItem(at: dbURL) }

        let store = OmniClipboardSQLiteStore(databaseURL: dbURL, cryptoVault: vault, encryptsWrites: false)
        let legacyEntry = OmniClipboardEntry(text: "Legacy Row", contentKind: .text)
        store.upsertEntry(legacyEntry, payloads: [OmniClipboardPayload(type: "public.utf8-plain-text", data: Data("Legacy Row".utf8))])

        store.encryptsWrites = true
        let encryptedEntry = OmniClipboardEntry(text: "Encrypted Row", contentKind: .text, ocrText: "Secret OCR")
        store.upsertEntry(encryptedEntry, payloads: [OmniClipboardPayload(type: "public.utf8-plain-text", data: Data("Encrypted Row".utf8))])

        let loaded = store.loadAllEntries()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertTrue(loaded.contains(where: { $0.text == "Legacy Row" }))
        XCTAssertTrue(loaded.contains(where: { $0.text == "Encrypted Row" && $0.ocrText == "Secret OCR" }))

        let payloads = store.loadPayloads(for: encryptedEntry.id)
        XCTAssertEqual(payloads.first?.data, Data("Encrypted Row".utf8))
    }

    // MARK: - 2. 复用历史条目自动置顶
    func testReusedEntryBumpToTop() {
        let now = Date()
        let e1 = OmniClipboardEntry(text: "First", capturedAt: now.addingTimeInterval(-10))
        let e2 = OmniClipboardEntry(text: "Second", capturedAt: now.addingTimeInterval(-60), copyCount: 1)

        let result = OmniClipboardFilter.bumpingReusedEntry(e2.id, in: [e1, e2], now: now)
        XCTAssertEqual(result.entries.first?.id, e2.id)
        XCTAssertEqual(result.updatedEntry?.copyCount, 2)
    }

    // MARK: - 3. File Shelf 暂存、去重与 ZIP 打包
    @MainActor
    func testFileShelfPersistenceAndZipArchive() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("torus-shelf-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let sampleFile = tempDir.appendingPathComponent("note.txt")
        try "Hello Shelf".write(to: sampleFile, atomically: true, encoding: .utf8)

        let jsonURL = tempDir.appendingPathComponent("FileShelf.json")
        let store = OmniFileShelfStore(storageURL: jsonURL)
        store.addFiles([sampleFile])
        store.addFiles([sampleFile]) // 去重
        store.addTextOrLink("https://torus.lunvexai.com")
        XCTAssertEqual(store.items.count, 2)

        let reloaded = OmniFileShelfStore(storageURL: jsonURL)
        XCTAssertEqual(reloaded.items.count, 2)

        let zipURL = OmniFileShelfStore.createZipArchive(for: [sampleFile], archiveName: "TestShelf")
        XCTAssertNotNil(zipURL)
        if let zipURL {
            XCTAssertTrue(fm.fileExists(atPath: zipURL.path))
            try? fm.removeItem(at: zipURL.deletingLastPathComponent())
        }
    }

    // MARK: - 4. 日历会议多平台链接提取
    func testMeetingLinkParserMultiPlatform() {
        let zoom = OmniMeetingLinkParser.extract(url: nil, location: "Room 4", notes: "Join https://us06web.zoom.us/j/123456789")
        XCTAssertEqual(zoom?.platform, .zoom)
        XCTAssertEqual(zoom?.url.absoluteString, "https://us06web.zoom.us/j/123456789")

        let tencent = OmniMeetingLinkParser.extract(notes: "入会链接：https://meeting.tencent.com/dm/abc12345")
        XCTAssertEqual(tencent?.platform, .tencentMeeting)

        let feishu = OmniMeetingLinkParser.extract(location: "https://vc.feishu.cn/j/987654")
        XCTAssertEqual(feishu?.platform, .feishu)

        let meet = OmniMeetingLinkParser.extract(url: URL(string: "https://meet.google.com/abc-defg-hij"))
        XCTAssertEqual(meet?.platform, .googleMeet)

        let teams = OmniMeetingLinkParser.extract(notes: "https://teams.microsoft.com/l/meetup-join/xyz")
        XCTAssertEqual(teams?.platform, .teams)
    }

    // MARK: - 5. 专注计时器番茄钟流转与菜单栏紧凑文本
    func testPomodoroCycleAndMenuBarBadge() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let work = OmniFocusTimerEngine.startPomodoro(workMinutes: 25, breakMinutes: 5, label: "Code", now: t0)
        XCTAssertEqual(work.mode, .pomodoro)
        XCTAssertFalse(work.isBreakPhase)
        XCTAssertEqual(work.completedSessions, 0)
        XCTAssertEqual(work.menuBarBadgeText(at: t0), "25:00")

        let brk = OmniFocusTimerEngine.advancePomodoroPhase(from: work, now: t0.addingTimeInterval(1500))
        XCTAssertTrue(brk.isBreakPhase)
        XCTAssertEqual(brk.completedSessions, 1)
        XCTAssertEqual(brk.menuBarBadgeText(at: t0.addingTimeInterval(1500)), "B 05:00")

        let round2 = OmniFocusTimerEngine.advancePomodoroPhase(from: brk, now: t0.addingTimeInterval(1800))
        XCTAssertFalse(round2.isBreakPhase)
        XCTAssertEqual(round2.completedSessions, 1)

        var hiddenBadge = round2
        hiddenBadge.showsInMenuBar = false
        XCTAssertNil(hiddenBadge.menuBarBadgeText(at: t0.addingTimeInterval(1800)))
    }
}
