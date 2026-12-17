import Foundation

/// 文件暂存架 (File Shelf) 条目类型
public enum OmniFileShelfKind: String, Codable, Sendable, Equatable, Hashable {
    case file
    case link
    case text
}

/// 轻量文件暂存架条目（仅记录文件 URL 路径、链接或文本摘要，不复制大文件膨胀磁盘）
public struct OmniFileShelfItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let kind: OmniFileShelfKind
    public var title: String
    public var filePath: String?
    public var textContent: String?
    public let addedAt: Date

    public init(
        id: UUID = UUID(),
        kind: OmniFileShelfKind,
        title: String,
        filePath: String? = nil,
        textContent: String? = nil,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.filePath = filePath
        self.textContent = textContent
        self.addedAt = addedAt
    }

    public var fileURL: URL? {
        guard let filePath else { return nil }
        return URL(fileURLWithPath: filePath)
    }

    public var isImageFile: Bool {
        guard let ext = fileURL?.pathExtension.lowercased() else { return false }
        return ["png", "jpg", "jpeg", "heic", "tiff", "tif", "webp", "bmp", "gif"].contains(ext)
    }

    public var deduplicationKey: String {
        switch kind {
        case .file:
            return "file:\(filePath ?? title)"
        case .link:
            return "link:\(textContent ?? title)"
        case .text:
            return "text:\(textContent ?? title)"
        }
    }
}

/// 暂存架图片目标转换格式
public enum OmniShelfImageConvertFormat: String, CaseIterable, Identifiable, Sendable {
    case png
    case jpeg
    case heic

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
}
