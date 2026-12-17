import Foundation
import SQLite3

private let omniSQLiteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// 基于系统 SQLite3（WAL 模式）的剪贴板多格式二进制与元数据持久化仓库
@MainActor
public final class OmniClipboardSQLiteStore {
    public let databaseURL: URL?
    nonisolated(unsafe) private var db: OpaquePointer?
    public var cryptoVault: OmniClipboardCryptoVault?
    public var encryptsWrites: Bool

    public init(
        databaseURL: URL?,
        cryptoVault: OmniClipboardCryptoVault? = nil,
        encryptsWrites: Bool = false
    ) {
        self.databaseURL = databaseURL
        self.cryptoVault = cryptoVault
        self.encryptsWrites = encryptsWrites
        openDatabase()
        createSchemaIfNeeded()
    }

    deinit {
        if let db {
            sqlite3_close_v2(db)
        }
    }

    public static var defaultDatabaseURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Torus", isDirectory: true)
            .appendingPathComponent("ClipboardHistory.sqlite", isDirectory: false)
    }

    // MARK: - 连接与建表

    private func openDatabase() {
        let path: String
        if let databaseURL {
            try? FileManager.default.createDirectory(
                at: databaseURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            path = databaseURL.path
        } else {
            path = ":memory:"
        }
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK {
            db = handle
            executeSQL("PRAGMA journal_mode=WAL;")
            executeSQL("PRAGMA synchronous=NORMAL;")
            executeSQL("PRAGMA foreign_keys=ON;")
        }
    }

    private func createSchemaIfNeeded() {
        executeSQL("""
        CREATE TABLE IF NOT EXISTS entries (
            id TEXT PRIMARY KEY NOT NULL,
            text TEXT NOT NULL,
            captured_at REAL NOT NULL,
            first_copied_at REAL NOT NULL,
            copy_count INTEGER NOT NULL DEFAULT 1,
            is_pinned INTEGER NOT NULL DEFAULT 0,
            content_kind TEXT NOT NULL,
            source_app_name TEXT,
            source_app_bundle_id TEXT,
            image_filename TEXT,
            image_pixel_width INTEGER,
            image_pixel_height INTEGER,
            rtf_filename TEXT,
            file_paths_json TEXT NOT NULL DEFAULT '[]',
            has_rich_formatting INTEGER NOT NULL DEFAULT 0,
            content_digest TEXT,
            custom_title TEXT,
            pin_key TEXT,
            ocr_text TEXT,
            payload_byte_count INTEGER NOT NULL DEFAULT 0
        );
        """)
        executeSQL("""
        CREATE TABLE IF NOT EXISTS payloads (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
            uti TEXT NOT NULL,
            data BLOB NOT NULL
        );
        """)
        executeSQL("CREATE INDEX IF NOT EXISTS idx_payloads_entry_id ON payloads(entry_id);")
        executeSQL("CREATE INDEX IF NOT EXISTS idx_entries_captured_at ON entries(captured_at DESC);")
        executeSQL("""
        CREATE TABLE IF NOT EXISTS clipboard_snippets (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL,
            keyword TEXT NOT NULL DEFAULT '',
            content TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL,
            use_count INTEGER NOT NULL DEFAULT 0
        );
        """)
    }

    // MARK: - 读取

    public func loadAllEntries() -> [OmniClipboardEntry] {
        guard let db else { return [] }
        let sql = """
        SELECT id, text, captured_at, first_copied_at, copy_count, is_pinned,
               content_kind, source_app_name, source_app_bundle_id,
               image_filename, image_pixel_width, image_pixel_height,
               rtf_filename, file_paths_json, has_rich_formatting,
               content_digest, custom_title, pin_key, ocr_text, payload_byte_count
        FROM entries
        ORDER BY captured_at DESC;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        var results: [OmniClipboardEntry] = []
        var repairedTitles: [(UUID, String)] = []

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idStr = columnText(stmt, 0), let uuid = UUID(uuidString: idStr) else { continue }
            let rawText = columnText(stmt, 1) ?? ""
            let text = decodeStoredString(rawText)
            let capturedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 2))
            let firstCopiedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 3))
            let copyCount = max(1, Int(sqlite3_column_int(stmt, 4)))
            let isPinned = sqlite3_column_int(stmt, 5) != 0
            let kindRaw = columnText(stmt, 6) ?? "text"
            let kind = OmniClipboardContentKind(rawValue: kindRaw) ?? OmniClipboardTextClassifier.detectKind(for: text)
            let sourceAppName = columnText(stmt, 7)
            let sourceAppBundleID = columnText(stmt, 8)
            let imageFilename = columnText(stmt, 9)
            let imageWidth = sqlite3_column_type(stmt, 10) == SQLITE_NULL ? nil : Int(sqlite3_column_int(stmt, 10))
            let imageHeight = sqlite3_column_type(stmt, 11) == SQLITE_NULL ? nil : Int(sqlite3_column_int(stmt, 11))
            let rtfFilename = columnText(stmt, 12)
            let rawFilePathsJSON = columnText(stmt, 13) ?? "[]"
            let filePathsJSON = decodeStoredString(rawFilePathsJSON)
            let filePaths = (try? JSONDecoder().decode([String].self, from: Data(filePathsJSON.utf8))) ?? []
            let hasRichFormatting = sqlite3_column_int(stmt, 14) != 0
            let contentDigest = columnText(stmt, 15)
            var customTitle = columnText(stmt, 16)
            let pinKey = columnText(stmt, 17)
            let ocrText = columnText(stmt, 18).map { decodeStoredString($0) }
            let payloadByteCount = max(0, Int(sqlite3_column_int64(stmt, 19)))

            if let existingCustom = customTitle,
               OmniClipboardTextSanitizer.containsUnsafeTitleScalars(existingCustom) {
                let sanitized = OmniClipboardTextSanitizer.removingUnsafeTitleScalars(existingCustom)
                customTitle = sanitized
                repairedTitles.append((uuid, sanitized))
            }

            results.append(
                OmniClipboardEntry(
                    id: uuid,
                    text: text,
                    capturedAt: capturedAt,
                    firstCapturedAt: firstCopiedAt,
                    copyCount: copyCount,
                    isPinned: isPinned,
                    contentKind: kind,
                    sourceAppName: sourceAppName,
                    sourceAppBundleID: sourceAppBundleID,
                    imageFilename: imageFilename,
                    imagePixelWidth: imageWidth,
                    imagePixelHeight: imageHeight,
                    rtfFilename: rtfFilename,
                    filePaths: filePaths,
                    hasRichFormatting: hasRichFormatting,
                    contentDigest: contentDigest,
                    customTitle: customTitle,
                    pinKey: pinKey,
                    ocrText: ocrText,
                    payloadByteCount: payloadByteCount
                )
            )
        }

        for (id, repaired) in repairedTitles {
            updateCustomTitle(entryID: id, customTitle: repaired)
        }
        return results
    }

    public func loadPayloads(for entryID: UUID) -> [OmniClipboardPayload] {
        guard let db else { return [] }
        let sql = "SELECT uti, data FROM payloads WHERE entry_id = ? ORDER BY id ASC;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        bindText(stmt, index: 1, value: entryID.uuidString)
        var payloads: [OmniClipboardPayload] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let uti = columnText(stmt, 0) else { continue }
            let byteCount = Int(sqlite3_column_bytes(stmt, 1))
            let rawData: Data
            if let blob = sqlite3_column_blob(stmt, 1), byteCount > 0 {
                rawData = Data(bytes: blob, count: byteCount)
            } else {
                rawData = Data()
            }
            let data = decodeStoredData(rawData)
            payloads.append(OmniClipboardPayload(type: uti, data: data))
        }
        return payloads
    }

    public func loadImageData(for entryID: UUID) -> Data? {
        let payloads = loadPayloads(for: entryID)
        let preferredTypes = ["public.png", "public.tiff", "public.jpeg", "public.heic"]
        for uti in preferredTypes {
            if let hit = payloads.first(where: { $0.type == uti && !$0.data.isEmpty }) {
                return hit.data
            }
        }
        return nil
    }

    // MARK: - 写入与更新

    public func upsertEntry(_ entry: OmniClipboardEntry, payloads: [OmniClipboardPayload]?) {
        guard let db else { return }
        executeSQL("BEGIN IMMEDIATE TRANSACTION;")
        var committed = false
        defer {
            if !committed {
                executeSQL("ROLLBACK;")
            }
        }

        let sql = """
        INSERT INTO entries (
            id, text, captured_at, first_copied_at, copy_count, is_pinned,
            content_kind, source_app_name, source_app_bundle_id,
            image_filename, image_pixel_width, image_pixel_height,
            rtf_filename, file_paths_json, has_rich_formatting,
            content_digest, custom_title, pin_key, ocr_text, payload_byte_count
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            text = excluded.text,
            captured_at = excluded.captured_at,
            first_copied_at = excluded.first_copied_at,
            copy_count = excluded.copy_count,
            is_pinned = excluded.is_pinned,
            content_kind = excluded.content_kind,
            source_app_name = excluded.source_app_name,
            source_app_bundle_id = excluded.source_app_bundle_id,
            image_filename = excluded.image_filename,
            image_pixel_width = excluded.image_pixel_width,
            image_pixel_height = excluded.image_pixel_height,
            rtf_filename = excluded.rtf_filename,
            file_paths_json = excluded.file_paths_json,
            has_rich_formatting = excluded.has_rich_formatting,
            content_digest = excluded.content_digest,
            custom_title = excluded.custom_title,
            pin_key = excluded.pin_key,
            ocr_text = excluded.ocr_text,
            payload_byte_count = excluded.payload_byte_count;
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }

        let filePathsJSON: String
        if let jsonData = try? JSONEncoder().encode(entry.filePaths),
           let str = String(data: jsonData, encoding: .utf8) {
            filePathsJSON = str
        } else {
            filePathsJSON = "[]"
        }

        let resolvedByteCount = payloads.map { $0.reduce(0) { $0 + $1.data.count } } ?? entry.payloadByteCount

        bindText(stmt, index: 1, value: entry.id.uuidString)
        bindText(stmt, index: 2, value: encodeStringIfNeeded(entry.text))
        sqlite3_bind_double(stmt, 3, entry.capturedAt.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 4, entry.firstCapturedAt.timeIntervalSince1970)
        sqlite3_bind_int(stmt, 5, Int32(max(1, entry.copyCount)))
        sqlite3_bind_int(stmt, 6, entry.isPinned ? 1 : 0)
        bindText(stmt, index: 7, value: entry.contentKind.rawValue)
        bindOptionalText(stmt, index: 8, value: entry.sourceAppName)
        bindOptionalText(stmt, index: 9, value: entry.sourceAppBundleID)
        bindOptionalText(stmt, index: 10, value: entry.imageFilename)
        bindOptionalInt(stmt, index: 11, value: entry.imagePixelWidth)
        bindOptionalInt(stmt, index: 12, value: entry.imagePixelHeight)
        bindOptionalText(stmt, index: 13, value: entry.rtfFilename)
        bindText(stmt, index: 14, value: encodeStringIfNeeded(filePathsJSON))
        sqlite3_bind_int(stmt, 15, entry.hasRichFormatting ? 1 : 0)
        bindOptionalText(stmt, index: 16, value: entry.contentDigest)
        bindOptionalText(stmt, index: 17, value: entry.customTitle)
        bindOptionalText(stmt, index: 18, value: entry.pinKey)
        bindOptionalText(stmt, index: 19, value: entry.ocrText.map { encodeStringIfNeeded($0) })
        sqlite3_bind_int64(stmt, 20, Int64(max(0, resolvedByteCount)))

        guard sqlite3_step(stmt) == SQLITE_DONE else { return }

        if let payloads {
            guard replacePayloads(entryID: entry.id, payloads: payloads) else { return }
        }

        executeSQL("COMMIT;")
        committed = true
    }

    public func updateOCRText(entryID: UUID, ocrText: String) {
        guard let db else { return }
        let sql = "UPDATE entries SET ocr_text = ? WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: encodeStringIfNeeded(ocrText))
        bindText(stmt, index: 2, value: entryID.uuidString)
        _ = sqlite3_step(stmt)
    }

    public func updatePinState(entryID: UUID, isPinned: Bool, pinKey: String?) {
        guard let db else { return }
        let sql = "UPDATE entries SET is_pinned = ?, pin_key = ? WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, isPinned ? 1 : 0)
        bindOptionalText(stmt, index: 2, value: pinKey)
        bindText(stmt, index: 3, value: entryID.uuidString)
        _ = sqlite3_step(stmt)
    }

    public func updateEditedEntry(
        entryID: UUID,
        customTitle: String?,
        pinKey: String?,
        updatedPlainText: String?
    ) {
        guard let db else { return }
        executeSQL("BEGIN IMMEDIATE TRANSACTION;")
        var committed = false
        defer {
            if !committed {
                executeSQL("ROLLBACK;")
            }
        }

        let normalizedTitle = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleToStore = (normalizedTitle?.isEmpty == false) ? normalizedTitle : nil
        let isPinnedFlag: Int32 = (pinKey != nil && !(pinKey?.isEmpty ?? true)) ? 1 : 0

        if let updatedPlainText {
            let newData = Data(updatedPlainText.utf8)
            let sql = """
            UPDATE entries
            SET custom_title = ?, pin_key = ?, is_pinned = CASE WHEN ? = 1 THEN 1 ELSE is_pinned END,
                text = ?, has_rich_formatting = 0, payload_byte_count = ?
            WHERE id = ?;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
            defer { sqlite3_finalize(stmt) }
            bindOptionalText(stmt, index: 1, value: titleToStore)
            bindOptionalText(stmt, index: 2, value: pinKey)
            sqlite3_bind_int(stmt, 3, isPinnedFlag)
            bindText(stmt, index: 4, value: encodeStringIfNeeded(updatedPlainText))
            sqlite3_bind_int64(stmt, 5, Int64(newData.count))
            bindText(stmt, index: 6, value: entryID.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else { return }
            guard replacePayloads(
                entryID: entryID,
                payloads: [OmniClipboardPayload(type: "public.utf8-plain-text", data: newData)]
            ) else { return }
        } else {
            let sql = """
            UPDATE entries
            SET custom_title = ?, pin_key = ?, is_pinned = CASE WHEN ? = 1 THEN 1 ELSE is_pinned END
            WHERE id = ?;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
            defer { sqlite3_finalize(stmt) }
            bindOptionalText(stmt, index: 1, value: titleToStore)
            bindOptionalText(stmt, index: 2, value: pinKey)
            sqlite3_bind_int(stmt, 3, isPinnedFlag)
            bindText(stmt, index: 4, value: entryID.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else { return }
        }

        executeSQL("COMMIT;")
        committed = true
    }

    public func deleteEntries(ids: [UUID]) {
        guard let db, !ids.isEmpty else { return }
        executeSQL("BEGIN IMMEDIATE TRANSACTION;")
        let sql = "DELETE FROM entries WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            executeSQL("ROLLBACK;")
            return
        }
        defer { sqlite3_finalize(stmt) }
        for id in ids {
            sqlite3_reset(stmt)
            bindText(stmt, index: 1, value: id.uuidString)
            _ = sqlite3_step(stmt)
        }
        executeSQL("COMMIT;")
    }

    public func deleteAllUnpinned() {
        executeSQL("DELETE FROM entries WHERE is_pinned = 0;")
    }

    public func deleteAll() {
        executeSQL("DELETE FROM entries;")
    }

    // MARK: - 常用片段 (Snippets) 独立持久化

    public func loadSnippets() -> [OmniClipboardSnippet] {
        guard let db else { return [] }
        let sql = """
        SELECT id, title, keyword, content, created_at, updated_at, use_count
        FROM clipboard_snippets
        ORDER BY use_count DESC, updated_at DESC;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        var list: [OmniClipboardSnippet] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idStr = columnText(stmt, 0), let uuid = UUID(uuidString: idStr) else { continue }
            let title = columnText(stmt, 1) ?? ""
            let keyword = columnText(stmt, 2) ?? ""
            let content = columnText(stmt, 3) ?? ""
            let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4))
            let updatedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5))
            let useCount = max(0, Int(sqlite3_column_int(stmt, 6)))
            list.append(OmniClipboardSnippet(
                id: uuid,
                title: title,
                keyword: keyword,
                content: content,
                createdAt: createdAt,
                updatedAt: updatedAt,
                useCount: useCount
            ))
        }
        return list
    }

    public func upsertSnippet(_ snippet: OmniClipboardSnippet) {
        guard let db else { return }
        let sql = """
        INSERT INTO clipboard_snippets (id, title, keyword, content, created_at, updated_at, use_count)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            keyword = excluded.keyword,
            content = excluded.content,
            updated_at = excluded.updated_at,
            use_count = excluded.use_count;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: snippet.id.uuidString)
        bindText(stmt, index: 2, value: snippet.title)
        bindText(stmt, index: 3, value: snippet.keyword)
        bindText(stmt, index: 4, value: snippet.content)
        sqlite3_bind_double(stmt, 5, snippet.createdAt.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 6, snippet.updatedAt.timeIntervalSince1970)
        sqlite3_bind_int(stmt, 7, Int32(max(0, snippet.useCount)))
        _ = sqlite3_step(stmt)
    }

    public func deleteSnippet(id: UUID) {
        guard let db else { return }
        let sql = "DELETE FROM clipboard_snippets WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: id.uuidString)
        _ = sqlite3_step(stmt)
    }

    public func incrementSnippetUseCount(id: UUID) {
        guard let db else { return }
        let sql = "UPDATE clipboard_snippets SET use_count = use_count + 1, updated_at = ? WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_double(stmt, 1, Date().timeIntervalSince1970)
        bindText(stmt, index: 2, value: id.uuidString)
        _ = sqlite3_step(stmt)
    }

    public func databaseFileByteSize() -> Int64 {
        guard let databaseURL else {
            return Int64(loadAllEntries().reduce(0) { $0 + $1.payloadByteCount })
        }
        var total: Int64 = 0
        for suffix in ["", "-wal", "-shm"] {
            let fileURL = URL(fileURLWithPath: databaseURL.path + suffix)
            if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }

    // MARK: - 从旧版 UserDefaults 无损迁移

    public func migrateLegacyUserDefaultsIfNeeded(
        defaults: UserDefaults = .standard,
        legacyStorageKey: String = "com.torus.app.clipboard.history.v1",
        legacyAssetDir: URL? = nil,
        migrationFlagKey: String = "com.torus.app.clipboard.sqliteMigrated.v2"
    ) -> Int {
        guard !defaults.bool(forKey: migrationFlagKey) else { return 0 }
        guard loadAllEntries().isEmpty else {
            defaults.set(true, forKey: migrationFlagKey)
            return 0
        }
        guard let data = defaults.data(forKey: legacyStorageKey),
              let legacyEntries = try? JSONDecoder().decode([OmniClipboardEntry].self, from: data),
              !legacyEntries.isEmpty else {
            defaults.set(true, forKey: migrationFlagKey)
            return 0
        }

        var migratedCount = 0
        for entry in legacyEntries {
            var payloads: [OmniClipboardPayload] = []
            if entry.contentKind == .image,
               let imageName = entry.imageFilename,
               let imgURL = legacyAssetDir?.appendingPathComponent(imageName, isDirectory: false),
               let imgData = try? Data(contentsOf: imgURL) {
                payloads.append(OmniClipboardPayload(type: "public.png", data: imgData))
            } else if entry.contentKind == .file, !entry.filePaths.isEmpty {
                for path in entry.filePaths {
                    let urlData = URL(fileURLWithPath: path).dataRepresentation
                    payloads.append(OmniClipboardPayload(type: "public.file-url", data: urlData))
                }
            } else {
                payloads.append(OmniClipboardPayload(type: "public.utf8-plain-text", data: Data(entry.text.utf8)))
                if let rtfName = entry.rtfFilename,
                   let rtfURL = legacyAssetDir?.appendingPathComponent(rtfName, isDirectory: false),
                   let rtfData = try? Data(contentsOf: rtfURL) {
                    payloads.append(OmniClipboardPayload(type: "public.rtf", data: rtfData))
                }
            }
            var updated = entry
            updated.payloadByteCount = payloads.reduce(0) { $0 + $1.data.count }
            upsertEntry(updated, payloads: payloads)
            migratedCount += 1
        }
        defaults.set(true, forKey: migrationFlagKey)
        return migratedCount
    }

    // MARK: - 私有辅助

    private func updateCustomTitle(entryID: UUID, customTitle: String) {
        guard let db else { return }
        let sql = "UPDATE entries SET custom_title = ? WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: customTitle)
        bindText(stmt, index: 2, value: entryID.uuidString)
        _ = sqlite3_step(stmt)
    }

    private func replacePayloads(entryID: UUID, payloads: [OmniClipboardPayload]) -> Bool {
        guard let db else { return false }
        let deleteSQL = "DELETE FROM payloads WHERE entry_id = ?;"
        var delStmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, deleteSQL, -1, &delStmt, nil) == SQLITE_OK, let delStmt else { return false }
        defer { sqlite3_finalize(delStmt) }
        bindText(delStmt, index: 1, value: entryID.uuidString)
        guard sqlite3_step(delStmt) == SQLITE_DONE else { return false }

        let insertSQL = "INSERT INTO payloads (entry_id, uti, data) VALUES (?, ?, ?);"
        var insStmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, insertSQL, -1, &insStmt, nil) == SQLITE_OK, let insStmt else { return false }
        defer { sqlite3_finalize(insStmt) }

        for payload in payloads {
            let storedBytes = encodeDataIfNeeded(payload.data)
            sqlite3_reset(insStmt)
            bindText(insStmt, index: 1, value: entryID.uuidString)
            bindText(insStmt, index: 2, value: payload.type)
            storedBytes.withUnsafeBytes { rawBuffer in
                if let base = rawBuffer.baseAddress, !storedBytes.isEmpty {
                    _ = sqlite3_bind_blob(insStmt, 3, base, Int32(storedBytes.count), omniSQLiteTransient)
                } else {
                    _ = Data([0]).withUnsafeBytes { zeroBuf in
                        sqlite3_bind_blob(insStmt, 3, zeroBuf.baseAddress, 0, omniSQLiteTransient)
                    }
                }
            }
            guard sqlite3_step(insStmt) == SQLITE_DONE else { return false }
        }
        return true
    }

    private func encodeStringIfNeeded(_ plain: String) -> String {
        guard encryptsWrites else { return plain }
        let vault = resolveVault()
        return vault.encryptString(plain)
    }

    private func decodeStoredString(_ stored: String) -> String {
        guard OmniClipboardCryptoVault.isEncryptedString(stored) else { return stored }
        let vault = resolveVault()
        return vault.decryptString(stored)
    }

    private func encodeDataIfNeeded(_ plain: Data) -> Data {
        guard encryptsWrites else { return plain }
        let vault = resolveVault()
        return vault.encryptData(plain) ?? plain
    }

    private func decodeStoredData(_ stored: Data) -> Data {
        guard OmniClipboardCryptoVault.isEncryptedData(stored) else { return stored }
        let vault = resolveVault()
        return vault.decryptData(stored) ?? stored
    }

    private func resolveVault() -> OmniClipboardCryptoVault {
        if let cryptoVault { return cryptoVault }
        let created = OmniClipboardCryptoVault()
        cryptoVault = created
        return created
    }

    private func executeSQL(_ sql: String) {
        guard let db else { return }
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    private func columnText(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: ptr)
    }

    private func bindText(_ stmt: OpaquePointer, index: Int32, value: String) {
        value.withCString { cStr in
            _ = sqlite3_bind_text(stmt, index, cStr, -1, omniSQLiteTransient)
        }
    }

    private func bindOptionalText(_ stmt: OpaquePointer, index: Int32, value: String?) {
        if let value {
            bindText(stmt, index: index, value: value)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindOptionalInt(_ stmt: OpaquePointer, index: Int32, value: Int?) {
        if let value {
            sqlite3_bind_int(stmt, index, Int32(value))
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }
}
