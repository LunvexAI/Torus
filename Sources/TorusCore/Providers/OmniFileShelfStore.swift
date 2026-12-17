import Foundation
#if canImport(AppKit) && canImport(ImageIO)
import AppKit
import ImageIO
import UniformTypeIdentifiers
#endif

/// File Shelf 文件暂存架存储与快捷处理仓库（持久化至 Application Support/Torus/FileShelf.json）
@MainActor
public final class OmniFileShelfStore {
    public let storageURL: URL?
    public private(set) var items: [OmniFileShelfItem] = []

    public init(storageURL: URL? = OmniFileShelfStore.defaultStorageURL) {
        self.storageURL = storageURL
        load()
    }

    public static var defaultStorageURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Torus", isDirectory: true)
            .appendingPathComponent("FileShelf.json", isDirectory: false)
    }

    public func load() {
        guard let storageURL,
              let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([OmniFileShelfItem].self, from: data) else {
            return
        }
        items = decoded
    }

    private func persist() {
        guard let storageURL else { return }
        try? FileManager.default.createDirectory(
            at: storageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }

    public func addFiles(_ urls: [URL]) {
        for url in urls {
            guard url.isFileURL else { continue }
            let item = OmniFileShelfItem(
                kind: .file,
                title: url.lastPathComponent,
                filePath: url.path
            )
            upsert(item)
        }
        persist()
    }

    public func addTextOrLink(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let kind: OmniFileShelfKind = OmniClipboardTextClassifier.detectKind(for: trimmed) == .link ? .link : .text
        let item = OmniFileShelfItem(
            kind: kind,
            title: String(trimmed.prefix(80)),
            textContent: trimmed
        )
        upsert(item)
        persist()
    }

    public func remove(id: UUID) {
        items.removeAll { $0.id == id }
        persist()
    }

    public func clearAll() {
        items.removeAll()
        persist()
    }

    private func upsert(_ item: OmniFileShelfItem) {
        items.removeAll { $0.deduplicationKey == item.deduplicationKey }
        items.insert(item, at: 0)
        if items.count > 48 {
            items = Array(items.prefix(48))
        }
    }

    /// 将暂存架中的有效本地文件安全打包到临时 ZIP 文件中返回其 URL
    public nonisolated static func createZipArchive(for fileURLs: [URL], archiveName: String = "Torus-Shelf") -> URL? {
        let validPaths = fileURLs
            .filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
            .map(\.path)
        guard !validPaths.isEmpty else { return nil }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("torus-shelf-zip-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let safeBase = archiveName.replacingOccurrences(of: "/", with: "-")
        let zipURL = tempDir.appendingPathComponent("\(safeBase).zip", isDirectory: false)

        let args = ["-r", "-j", "-q", zipURL.path] + validPaths
        let result = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/zip",
            arguments: args,
            timeout: 15.0
        )
        guard !result.timedOut, result.exitCode == 0, FileManager.default.fileExists(atPath: zipURL.path) else {
            return nil
        }
        return zipURL
    }

    /// 将暂存架中的图片就地转换并输出至同目录新文件（原图完整保留）
    public nonisolated static func convertImage(at sourceURL: URL, to format: OmniShelfImageConvertFormat) -> URL? {
        #if canImport(AppKit) && canImport(ImageIO) && os(macOS)
        guard sourceURL.isFileURL,
              let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            return nil
        }

        let targetUTType: UTType = {
            switch format {
            case .png: return .png
            case .jpeg: return .jpeg
            case .heic: return .heic
            }
        }()

        let base = sourceURL.deletingPathExtension().lastPathComponent
        let parent = sourceURL.deletingLastPathComponent()
        var candidate = parent.appendingPathComponent("\(base).\(format.fileExtension)")
        if FileManager.default.fileExists(atPath: candidate.path) {
            candidate = parent.appendingPathComponent("\(base)-converted.\(format.fileExtension)")
        }

        guard let dest = CGImageDestinationCreateWithURL(candidate as CFURL, targetUTType.identifier as CFString, 1, nil) else {
            return nil
        }
        let props: CFDictionary = (format == .jpeg || format == .heic)
            ? [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
            : [:] as CFDictionary
        CGImageDestinationAddImage(dest, cgImage, props)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return candidate
        #else
        return nil
        #endif
    }
}
