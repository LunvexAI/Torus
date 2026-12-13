import XCTest
import Foundation
@testable import TorusCore

final class ClipboardTests: XCTestCase {
    private var tempDirURL: URL!
    private var userDefaultsSuiteName: String!
    private var userDefaults: UserDefaults!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let unique = "torus-clipboard-tests-\(UUID().uuidString)"
        tempDirURL = FileManager.default.temporaryDirectory.appendingPathComponent(unique, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirURL, withIntermediateDirectories: true)
        userDefaultsSuiteName = "test.torus.clipboard.\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: userDefaultsSuiteName)
    }

    override func tearDownWithError() throws {
        if let userDefaultsSuiteName {
            UserDefaults.standard.removePersistentDomain(forName: userDefaultsSuiteName)
        }
        if let tempDirURL {
            try? FileManager.default.removeItem(at: tempDirURL)
        }
        userDefaults = nil
        try super.tearDownWithError()
    }

    // MARK: - 1. SQLite 仓库 CRUD、级联删除与旧版迁移

    @MainActor
    func testSQLiteStoreCRUDMultiUTICascadeDeleteAndByteSize() throws {
        let dbURL = tempDirURL.appendingPathComponent("ClipboardHistory.sqlite")
        let store = OmniClipboardSQLiteStore(databaseURL: dbURL)

        let pinnedEntry = OmniClipboardEntry(
            text: "ReleaseChecklist",
            capturedAt: Date(timeIntervalSince1970: 1_000),
            firstCapturedAt: Date(timeIntervalSince1970: 900),
            copyCount: 3,
            isPinned: true,
            contentKind: .text,
            sourceAppName: "Notes",
            sourceAppBundleID: "com.apple.Notes",
            hasRichFormatting: true,
            contentDigest: "digest-1",
            pinKey: "b",
            payloadByteCount: 16
        )
        let richPayloads = [
            OmniClipboardPayload(type: "public.utf8-plain-text", data: Data("ReleaseChecklist".utf8)),
            OmniClipboardPayload(type: "public.rtf", data: Data("{\\rtf1 ReleaseChecklist}".utf8)),
            OmniClipboardPayload(type: "public.html", data: Data("<b>ReleaseChecklist</b>".utf8))
        ]
        store.upsertEntry(pinnedEntry, payloads: richPayloads)

        let unpinnedEntry = OmniClipboardEntry(
            text: "TemporarySnippet",
            capturedAt: Date(timeIntervalSince1970: 2_000),
            contentKind: .text,
            sourceAppName: "Terminal",
            sourceAppBundleID: "com.apple.Terminal",
            contentDigest: "digest-2"
        )
        store.upsertEntry(
            unpinnedEntry,
            payloads: [OmniClipboardPayload(type: "public.utf8-plain-text", data: Data("TemporarySnippet".utf8))]
        )

        let loaded = store.loadAllEntries()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertEqual(store.loadPayloads(for: pinnedEntry.id).count, 3)
        XCTAssertGreaterThan(store.databaseFileByteSize(), 0)

        // 更新 OCR 与正文编辑：编辑文本后富文本标记清零，payloads 仅保留纯文本
        store.updateOCRText(entryID: unpinnedEntry.id, ocrText: "ScannedBannerText")
        store.updateEditedEntry(
            entryID: pinnedEntry.id,
            customTitle: "发布清单别名",
            pinKey: "c",
            updatedPlainText: "ReleaseChecklistV2"
        )
        let afterEdit = store.loadAllEntries()
        let edited = try XCTUnwrap(afterEdit.first(where: { $0.id == pinnedEntry.id }))
        XCTAssertEqual(edited.customTitle, "发布清单别名")
        XCTAssertEqual(edited.pinKey, "c")
        XCTAssertEqual(edited.text, "ReleaseChecklistV2")
        XCTAssertFalse(edited.hasRichFormatting)
        let editedPayloads: [OmniClipboardPayload] = store.loadPayloads(for: pinnedEntry.id)
        XCTAssertEqual(editedPayloads.map { $0.type }, ["public.utf8-plain-text"])
        XCTAssertEqual(String(data: editedPayloads[0].data, encoding: .utf8), "ReleaseChecklistV2")

        let ocrUpdated = try XCTUnwrap(afterEdit.first(where: { $0.id == unpinnedEntry.id }))
        XCTAssertEqual(ocrUpdated.ocrText, "ScannedBannerText")

        // 删除未置顶：置顶保留，被删除条目的 payloads 随 ON DELETE CASCADE 清空
        store.deleteAllUnpinned()
        XCTAssertEqual(store.loadAllEntries().map(\.id), [pinnedEntry.id])
        XCTAssertTrue(store.loadPayloads(for: unpinnedEntry.id).isEmpty)

        // 单条与全量清空
        let extra = OmniClipboardEntry(text: "ExtraItem", capturedAt: Date(timeIntervalSince1970: 3_000))
        store.upsertEntry(extra, payloads: [OmniClipboardPayload(type: "public.utf8-plain-text", data: Data("ExtraItem".utf8))])
        store.deleteEntries(ids: [extra.id])
        XCTAssertTrue(store.loadPayloads(for: extra.id).isEmpty)

        store.deleteAll()
        XCTAssertTrue(store.loadAllEntries().isEmpty)
        XCTAssertTrue(store.loadPayloads(for: pinnedEntry.id).isEmpty)
    }

    @MainActor
    func testSQLiteStoreMigratesLegacyUserDefaultsAndImageAssetsIdempotently() throws {
        let assetDir = tempDirURL.appendingPathComponent("LegacyAssets", isDirectory: true)
        try FileManager.default.createDirectory(at: assetDir, withIntermediateDirectories: true)
        let sampleImageBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02])
        let imgFile = "sample-legacy.png"
        try sampleImageBytes.write(to: assetDir.appendingPathComponent(imgFile))

        let legacyText = OmniClipboardEntry(
            text: "LegacyTextEntry",
            capturedAt: Date(timeIntervalSince1970: 1_500),
            isPinned: true,
            contentKind: .text,
            pinKey: "b"
        )
        let legacyImage = OmniClipboardEntry(
            text: "Image 100x80",
            capturedAt: Date(timeIntervalSince1970: 1_600),
            contentKind: .image,
            imageFilename: imgFile,
            imagePixelWidth: 100,
            imagePixelHeight: 80
        )
        let encoded = try JSONEncoder().encode([legacyText, legacyImage])
        let legacyKey = "test.legacy.clipboard.history"
        let flagKey = "test.legacy.clipboard.migrated"
        userDefaults.set(encoded, forKey: legacyKey)

        let store = OmniClipboardSQLiteStore(databaseURL: tempDirURL.appendingPathComponent("Migrated.sqlite"))
        let firstCount = store.migrateLegacyUserDefaultsIfNeeded(
            defaults: userDefaults,
            legacyStorageKey: legacyKey,
            legacyAssetDir: assetDir,
            migrationFlagKey: flagKey
        )
        XCTAssertEqual(firstCount, 2)
        XCTAssertTrue(userDefaults.bool(forKey: flagKey))
        XCTAssertEqual(store.loadImageData(for: legacyImage.id), sampleImageBytes)

        // 幂等重入必须跳过，不重复迁移
        let secondCount = store.migrateLegacyUserDefaultsIfNeeded(
            defaults: userDefaults,
            legacyStorageKey: legacyKey,
            legacyAssetDir: assetDir,
            migrationFlagKey: flagKey
        )
        XCTAssertEqual(secondCount, 0)
        XCTAssertEqual(store.loadAllEntries().count, 2)
    }

    // MARK: - 2. 过滤器、纯文本清洗与三维忽略规则

    func testFilterStripFormattingAndThreeDimensionalIgnoreRules() {
        let payloads = [
            OmniClipboardPayload(type: "public.utf8-plain-text", data: Data("/tmp/demo.txt".utf8)),
            OmniClipboardPayload(type: "public.rtf", data: Data("{\\rtf1 demo}".utf8)),
            OmniClipboardPayload(type: "public.html", data: Data("<em>demo</em>".utf8)),
            OmniClipboardPayload(type: "public.file-url", data: URL(fileURLWithPath: "/tmp/demo.txt").dataRepresentation)
        ]
        let stripped = OmniClipboardFilter.stripFormatting(from: payloads)
        XCTAssertEqual(stripped.map(\.type), ["public.utf8-plain-text", "public.file-url"])

        // 应用黑名单与白名单反转
        XCTAssertTrue(
            OmniClipboardFilter.isIgnoredSourceApp(
                bundleID: "com.custom.secret",
                customIgnoredBundleIDs: ["com.custom.secret"],
                ignoreAllExceptListed: false
            )
        )
        XCTAssertFalse(
            OmniClipboardFilter.isIgnoredSourceApp(
                bundleID: "com.apple.TextEdit",
                customIgnoredBundleIDs: ["com.custom.secret"],
                ignoreAllExceptListed: false
            )
        )
        XCTAssertFalse(
            OmniClipboardFilter.isIgnoredSourceApp(
                bundleID: "com.apple.Xcode",
                customIgnoredBundleIDs: ["com.apple.Xcode"],
                ignoreAllExceptListed: true
            )
        )
        XCTAssertTrue(
            OmniClipboardFilter.isIgnoredSourceApp(
                bundleID: "com.apple.Safari",
                customIgnoredBundleIDs: ["com.apple.Xcode"],
                ignoreAllExceptListed: true
            )
        )
        XCTAssertTrue(
            OmniClipboardFilter.isIgnoredSourceApp(
                bundleID: nil,
                customIgnoredBundleIDs: ["com.apple.Xcode"],
                ignoreAllExceptListed: true
            )
        )

        // 自定义粘贴板类型与 Handoff 开关
        XCTAssertTrue(
            OmniClipboardFilter.isSensitivePasteboardTypes(
                ["public.utf8-plain-text", "com.vendor.CustomSecretType"],
                customIgnoredTypes: ["com.vendor.customsecrettype"],
                ignoresRemoteClipboard: false
            )
        )
        XCTAssertTrue(
            OmniClipboardFilter.isSensitivePasteboardTypes(
                ["com.apple.is-remote-clipboard"],
                customIgnoredTypes: [],
                ignoresRemoteClipboard: true
            )
        )

        // 正则忽略与非法正则容错
        XCTAssertTrue(
            OmniClipboardFilter.matchesIgnoredRegex(
                "token=sk-1234567890abcdef",
                patterns: ["[[invalid-regex", "sk-[a-z0-9]{10,}"]
            )
        )
        XCTAssertFalse(
            OmniClipboardFilter.matchesIgnoredRegex(
                "normal clipboard phrase",
                patterns: ["[[invalid-regex", "^secret-"]
            )
        )
    }

    // MARK: - 3. 搜索引擎高亮、HEX 色值、特殊符清理、排序与置顶键池

    func testSearchEngineHighlightsColorParserSanitizerSorterAndPinPool() throws {
        let entry1 = OmniClipboardEntry(
            text: "TorusStatusMonitor",
            capturedAt: Date(timeIntervalSince1970: 3_000),
            firstCapturedAt: Date(timeIntervalSince1970: 1_000),
            copyCount: 2
        )
        let entry2 = OmniClipboardEntry(
            text: "#18B47E",
            capturedAt: Date(timeIntervalSince1970: 2_000),
            firstCapturedAt: Date(timeIntervalSince1970: 500),
            copyCount: 9
        )
        let pinnedA = OmniClipboardEntry(
            text: "PinnedOne",
            capturedAt: Date(timeIntervalSince1970: 1_000),
            isPinned: true,
            pinKey: "b"
        )
        let pinnedB = OmniClipboardEntry(
            text: "PinnedTwo",
            capturedAt: Date(timeIntervalSince1970: 4_000),
            isPinned: true,
            pinKey: "c"
        )

        // Exact 高亮区间
        let exactHits = OmniClipboardSearchEngine.search(
            [entry1, entry2],
            query: "Status",
            mode: .exact,
            category: .all,
            showSpecialSymbols: false
        )
        XCTAssertEqual(exactHits.count, 1)
        XCTAssertEqual(String(entry1.text[exactHits[0].titleRanges[0]]), "Status")

        // Fuzzy 高亮区间
        let fuzzyHits = OmniClipboardSearchEngine.search(
            [entry1],
            query: "tsm",
            mode: .fuzzy,
            category: .all,
            showSpecialSymbols: false
        )
        XCTAssertEqual(fuzzyHits.count, 1)
        XCTAssertFalse(fuzzyHits[0].titleRanges.isEmpty)

        // Regexp 与 Mixed (/regex/) 高亮区间
        let regexpHits = OmniClipboardSearchEngine.search(
            [entry1, entry2],
            query: "18B[0-9]7E",
            mode: .regexp,
            category: .all,
            showSpecialSymbols: false
        )
        XCTAssertEqual(regexpHits.map(\.entry.id), [entry2.id])
        XCTAssertEqual(String(entry2.text[regexpHits[0].titleRanges[0]]), "18B47E")

        let mixedSlashHits = OmniClipboardSearchEngine.search(
            [entry1, entry2],
            query: "/rusStatus/",
            mode: .mixed,
            category: .all,
            showSpecialSymbols: false
        )
        XCTAssertEqual(mixedSlashHits.map(\.entry.id), [entry1.id])
        XCTAssertEqual(String(entry1.text[mixedSlashHits[0].titleRanges[0]]), "rusStatus")

        // HEX 解析（#RGB / #RGBA / #RRGGBB / #RRGGBBAA / 非法）
        let shortHex = try XCTUnwrap(OmniHexColorParser.parse("#F08"))
        XCTAssertEqual(shortHex.red, 1.0, accuracy: 0.01)
        XCTAssertEqual(shortHex.green, 0.0, accuracy: 0.01)
        XCTAssertEqual(shortHex.blue, 0x88 / 255.0, accuracy: 0.01)
        XCTAssertEqual(shortHex.alpha, 1.0, accuracy: 0.01)

        let alphaHex = try XCTUnwrap(OmniHexColorParser.parse("#10203080"))
        XCTAssertEqual(alphaHex.alpha, 0x80 / 255.0, accuracy: 0.01)
        XCTAssertNotNil(OmniHexColorParser.parse("#1A2B"))
        XCTAssertNil(OmniHexColorParser.parse("18B47E"))
        XCTAssertNil(OmniHexColorParser.parse("#ZZZZZZ"))

        // 文本清洗与不可见符号可视化
        let unsafe = "ok\u{202E}bad\u{0007}end"
        XCTAssertTrue(OmniClipboardTextSanitizer.containsUnsafeTitleScalars(unsafe))
        XCTAssertEqual(OmniClipboardTextSanitizer.removingUnsafeTitleScalars(unsafe), "okbadend")
        XCTAssertEqual(
            OmniClipboardTextSanitizer.applyingSpecialSymbols(" a\tb\nc "),
            "·a⇥b⏎c·"
        )

        // 排序（最近复制 / 首次复制 / 复制频次）与置顶底/顶布局
        let all = [entry1, entry2, pinnedA, pinnedB]
        let byLastTop = OmniClipboardSorter.sort(all, by: .lastCopiedAt, pinOrder: ["c", "b"], pinsPosition: .top)
        XCTAssertEqual(byLastTop.map(\.id), [pinnedB.id, pinnedA.id, entry1.id, entry2.id])

        let byFirstBottom = OmniClipboardSorter.sort(all, by: .firstCopiedAt, pinOrder: ["b", "c"], pinsPosition: .bottom)
        XCTAssertEqual(byFirstBottom.map(\.id), [entry1.id, entry2.id, pinnedA.id, pinnedB.id])

        let byCopiesTop = OmniClipboardSorter.sort(all, by: .numberOfCopies, pinOrder: ["b", "c"], pinsPosition: .top)
        XCTAssertEqual(byCopiesTop.map(\.id), [pinnedA.id, pinnedB.id, entry2.id, entry1.id])

        // 置顶键池分配、排除与顺序调和
        let avail = OmniClipboardPinPool.availablePins(assignedPins: ["b", "c"], excludedKeys: ["D", "p"])
        XCTAssertFalse(avail.contains("b"))
        XCTAssertFalse(avail.contains("c"))
        XCTAssertFalse(avail.contains("d"))
        XCTAssertFalse(avail.contains("p"))
        XCTAssertEqual(
            OmniClipboardPinPool.reconcilePinOrder(["c", "x", "b"], assignedPins: ["b", "d", "c"]),
            ["c", "b", "d"]
        )
    }

    // MARK: - 4. 动作解析真值表、弹窗定位与偏好兼容迁移

    func testActionResolverPopupGeometryAndPreferencesLegacyMigration() throws {
        // 默认只复制（pasteByDefault = false）
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [], pasteByDefault: false, removeFormattingByDefault: false), .copy)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.command], pasteByDefault: false, removeFormattingByDefault: false), .copy)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.option], pasteByDefault: false, removeFormattingByDefault: false), .paste)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.option], pasteByDefault: false, removeFormattingByDefault: true), .pasteWithoutFormatting)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.option, .shift], pasteByDefault: false, removeFormattingByDefault: false), .pasteWithoutFormatting)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.option, .shift], pasteByDefault: false, removeFormattingByDefault: true), .paste)

        // 默认自动粘贴（pasteByDefault = true）
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [], pasteByDefault: true, removeFormattingByDefault: false), .paste)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [], pasteByDefault: true, removeFormattingByDefault: true), .pasteWithoutFormatting)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.command], pasteByDefault: true, removeFormattingByDefault: false), .paste)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.option], pasteByDefault: true, removeFormattingByDefault: false), .copy)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.command, .shift], pasteByDefault: true, removeFormattingByDefault: false), .pasteWithoutFormatting)
        XCTAssertEqual(OmniClipboardActionResolver.resolveAction(modifiers: [.command, .shift], pasteByDefault: true, removeFormattingByDefault: true), .paste)

        // modifierMask 与 resolveAction 对偶一致
        for action in [OmniClipboardAction.copy, .paste, .pasteWithoutFormatting] {
            for pasteDefault in [false, true] {
                for stripDefault in [false, true] {
                    let mask = OmniClipboardActionResolver.modifierMask(
                        for: action,
                        pasteByDefault: pasteDefault,
                        removeFormattingByDefault: stripDefault
                    )
                    let resolved = OmniClipboardActionResolver.resolveAction(
                        modifiers: mask,
                        pasteByDefault: pasteDefault,
                        removeFormattingByDefault: stripDefault
                    )
                    XCTAssertEqual(resolved, action)
                }
            }
        }

        // 5 种弹出位置与越界钳制 + 左右侧滑自动避让
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let size = CGSize(width: 420, height: 560)

        let cursorOrigin = OmniClipboardPopupGeometry.origin(
            position: .cursor,
            panelSize: size,
            screenVisibleFrame: screen,
            cursorLocation: CGPoint(x: 1380, y: 200)
        )
        XCTAssertEqual(cursorOrigin.x, 1020)
        XCTAssertEqual(cursorOrigin.y, 0)

        let statusOrigin = OmniClipboardPopupGeometry.origin(
            position: .statusItem,
            panelSize: size,
            screenVisibleFrame: screen,
            statusAnchorRect: CGRect(x: 900, y: 875, width: 32, height: 22)
        )
        XCTAssertEqual(statusOrigin.x, 900)
        XCTAssertEqual(statusOrigin.y, 311)

        let windowOrigin = OmniClipboardPopupGeometry.origin(
            position: .window,
            panelSize: size,
            screenVisibleFrame: screen,
            activeWindowFrame: CGRect(x: 100, y: 100, width: 800, height: 600)
        )
        XCTAssertEqual(windowOrigin.x, 290)
        XCTAssertEqual(windowOrigin.y, 120)

        let centerOrigin = OmniClipboardPopupGeometry.origin(
            position: .center,
            panelSize: size,
            screenVisibleFrame: screen
        )
        XCTAssertEqual(centerOrigin.x, 510)
        XCTAssertEqual(centerOrigin.y, 157.5)

        let lastOrigin = OmniClipboardPopupGeometry.origin(
            position: .lastPosition,
            panelSize: size,
            screenVisibleFrame: screen,
            savedRelativeOrigin: CGPoint(x: 0.5, y: 0.9)
        )
        XCTAssertEqual(lastOrigin.x, 510)
        XCTAssertEqual(lastOrigin.y, 227.5, accuracy: 0.1)

        XCTAssertEqual(
            OmniClipboardPopupGeometry.preferredSlideoutPlacement(
                panelFrame: CGRect(x: 300, y: 100, width: 420, height: 560),
                slideoutWidth: 360,
                screenFrame: screen
            ),
            .right
        )
        XCTAssertEqual(
            OmniClipboardPopupGeometry.preferredSlideoutPlacement(
                panelFrame: CGRect(x: 1000, y: 100, width: 420, height: 560),
                slideoutWidth: 360,
                screenFrame: screen
            ),
            .left
        )

        // 默认开启 Paste Stack 与指针位置弹出，默认浮窗高度 700 pt
        let defaultPrefs = OmniClipboardPreferences()
        XCTAssertTrue(defaultPrefs.enablePasteStack)
        XCTAssertEqual(defaultPrefs.popupPosition, .cursor)
        XCTAssertEqual(OmniClipboardPreferences.defaultWindowHeight, 700.0)
        XCTAssertEqual(defaultPrefs.windowHeight, 700.0)
        XCTAssertEqual(OmniClipboardPreferences(windowHeight: 100).windowHeight, 280.0)
        XCTAssertEqual(OmniClipboardPreferences(windowHeight: 2000).windowHeight, 1080.0)

        // 旧版离散 JSON 字段向 clipboardPreferences 无损反序列化迁移
        let legacyJSON = """
        {
            "clipboardHistoryLimit": 150,
            "clipboardSearchMode": "fuzzy",
            "ignoresRemoteClipboard": true,
            "pastesAutomaticallyOnClipboardSelect": true
        }
        """
        let decoded = try JSONDecoder().decode(
            OmniPreferencesStore.AppearancePreferences.self,
            from: Data(legacyJSON.utf8)
        )
        XCTAssertEqual(decoded.clipboardPreferences.historyLimit, 150)
        XCTAssertEqual(decoded.clipboardPreferences.searchMode, .fuzzy)
        XCTAssertTrue(decoded.clipboardPreferences.ignoresRemoteClipboard)
        XCTAssertTrue(decoded.clipboardPreferences.pasteByDefault)
        XCTAssertTrue(decoded.clipboardPreferences.enablePasteStack)
        XCTAssertEqual(decoded.clipboardPreferences.windowHeight, 700.0)
    }

    // MARK: - 5. 去重保留原始 UUID、零延迟边界与展开屏幕钳制回归

    @MainActor
    func testDeduplicatedCopyRetainsOriginalIDInSQLiteZeroDelayClampingAndWideSlideoutClamping() throws {
        // 1. 去重后保持原有 ID 并在 SQLite 写回更新而不丢失原始多 UTI payload
        let dbURL = tempDirURL.appendingPathComponent("DedupUpdate.sqlite")
        let store = OmniClipboardSQLiteStore(databaseURL: dbURL)

        let firstTime = Date(timeIntervalSince1970: 5_000)
        let original = OmniClipboardEntry(
            text: "Image 1270x1332",
            capturedAt: firstTime,
            firstCapturedAt: firstTime,
            copyCount: 1,
            contentKind: .image,
            imagePixelWidth: 1270,
            imagePixelHeight: 1332,
            contentDigest: "same-sha256-digest",
            payloadByteCount: 8
        )
        let imageBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let payloads = [OmniClipboardPayload(type: "public.png", data: imageBytes)]
        store.upsertEntry(original, payloads: payloads)

        let dupTime = Date(timeIntervalSince1970: 5_600)
        let duplicateCapture = OmniClipboardEntry(
            text: "Image 1270x1332",
            capturedAt: dupTime,
            firstCapturedAt: dupTime,
            copyCount: 1,
            contentKind: .image,
            imagePixelWidth: 1270,
            imagePixelHeight: 1332,
            contentDigest: "same-sha256-digest",
            payloadByteCount: 8
        )
        let mergedResult = OmniClipboardFilter.insertEntry(
            duplicateCapture,
            into: [original],
            maxItems: 200
        )
        let savedEntry = try XCTUnwrap(
            mergedResult.entries.first(where: { $0.deduplicationKey == duplicateCapture.deduplicationKey })
        )
        XCTAssertEqual(savedEntry.id, original.id, "去重更新必须保留原始 entry.id")
        XCTAssertEqual(savedEntry.copyCount, 2)
        store.upsertEntry(savedEntry, payloads: payloads)

        let loaded = try XCTUnwrap(store.loadAllEntries().first)
        XCTAssertEqual(loaded.id, original.id)
        XCTAssertEqual(loaded.copyCount, 2)
        XCTAssertEqual(store.loadImageData(for: loaded.id), imageBytes)

        // 2. 默认预览延迟 250ms，且支持 0...10000ms 范围钳制
        let defaultsPrefs = OmniClipboardPreferences()
        XCTAssertEqual(defaultsPrefs.previewDelayMilliseconds, 250)
        XCTAssertEqual(OmniClipboardPreferences(previewDelayMilliseconds: 0).previewDelayMilliseconds, 0)
        XCTAssertEqual(OmniClipboardPreferences(previewDelayMilliseconds: -50).previewDelayMilliseconds, 0)
        XCTAssertEqual(OmniClipboardPreferences(previewDelayMilliseconds: 99_999).previewDelayMilliseconds, 10_000)

        // 3. 侧滑展开后若右侧紧贴边缘，钳制后的原点与尺寸不得越出 visibleFrame
        let narrowScreen = CGRect(x: 100, y: 50, width: 900, height: 700)
        let expandedSize = CGSize(width: 780, height: 560)
        let clampedOrigin = OmniClipboardPopupGeometry.clampOrigin(
            CGPoint(x: 520, y: 120),
            panelSize: expandedSize,
            toVisibleFrame: narrowScreen
        )
        XCTAssertGreaterThanOrEqual(clampedOrigin.x, narrowScreen.minX)
        XCTAssertLessThanOrEqual(clampedOrigin.x + expandedSize.width, narrowScreen.maxX)
        XCTAssertGreaterThanOrEqual(clampedOrigin.y, narrowScreen.minY)
        XCTAssertLessThanOrEqual(clampedOrigin.y + expandedSize.height, narrowScreen.maxY)
    }

    @MainActor
    func testClipboardSnippetsCRUDAndSurvivesHistoryClear() throws {
        let dbURL = tempDirURL.appendingPathComponent("Snippets.sqlite")
        let store = OmniClipboardSQLiteStore(databaseURL: dbURL)

        let entry = OmniClipboardEntry(text: "ssh -i ~/.ssh/prod ubuntu@10.0.0.1", copyCount: 1, contentKind: .text)
        store.upsertEntry(entry, payloads: [OmniClipboardPayload(type: "public.utf8-plain-text", data: Data(entry.text.utf8))])

        let s1 = OmniClipboardSnippet(title: "生产服务器 SSH", keyword: "/ssh", content: "ssh -i ~/.ssh/prod ubuntu@10.0.0.1", useCount: 1)
        let s2 = OmniClipboardSnippet(title: "邮件签名", keyword: "/sig", content: "Best regards,\nTorus Team", useCount: 5)
        store.upsertSnippet(s1)
        store.upsertSnippet(s2)

        store.deleteAll()
        XCTAssertTrue(store.loadAllEntries().isEmpty, "清空历史后 entries 应为空")

        let loadedSnippets = store.loadSnippets()
        XCTAssertEqual(loadedSnippets.count, 2, "清空剪贴板历史不得删除常用片段")
        XCTAssertEqual(loadedSnippets.first?.id, s2.id, "useCount 更高的常用片段应排在前面")

        store.incrementSnippetUseCount(id: s1.id)
        let keywordMatched = OmniClipboardSearchEngine.filterSnippets(store.loadSnippets(), query: "/ssh")
        XCTAssertEqual(keywordMatched.count, 1)
        XCTAssertEqual(keywordMatched.first?.id, s1.id)
        XCTAssertEqual(keywordMatched.first?.useCount, 2)

        store.deleteSnippet(id: s1.id)
        XCTAssertEqual(store.loadSnippets().count, 1)
        XCTAssertEqual(OmniClipboardCategoryFilter.snippets.rawValue, "snippets")
    }
}
