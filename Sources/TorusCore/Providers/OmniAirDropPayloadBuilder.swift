import Foundation

/// 隔空投送 AirDrop 分享载荷
public enum OmniAirDropPayload: Sendable, Equatable {
    case fileURLs([URL])
    case webURL(URL)
    case imageData(Data)
    case plainText(String)
}

/// 从剪贴板历史条目安全解析并封装可供 `NSSharingService` 投送的数据载荷
public enum OmniAirDropPayloadBuilder: Sendable {
    public static func buildPayload(
        for entry: OmniClipboardEntry,
        fullText: String? = nil,
        imageData: Data? = nil,
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> OmniAirDropPayload? {
        switch entry.contentKind {
        case .file:
            let validURLs = entry.filePaths
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && fileExists($0) }
                .map { URL(fileURLWithPath: $0) }
            if !validURLs.isEmpty {
                return .fileURLs(validURLs)
            }
            let fallbackText = (fullText ?? entry.plainTextRepresentation).trimmingCharacters(in: .whitespacesAndNewlines)
            return fallbackText.isEmpty ? nil : .plainText(fallbackText)

        case .image:
            if let imageData, !imageData.isEmpty {
                return .imageData(imageData)
            }
            if let ocr = entry.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
                return .plainText(ocr)
            }
            return nil

        case .link:
            let rawLink = (fullText ?? entry.plainTextRepresentation).trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: rawLink),
               let scheme = url.scheme?.lowercased(),
               scheme == "http" || scheme == "https" {
                return .webURL(url)
            }
            return rawLink.isEmpty ? nil : .plainText(rawLink)

        case .text:
            let text = (fullText ?? entry.plainTextRepresentation).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : .plainText(text)
        }
    }
}
