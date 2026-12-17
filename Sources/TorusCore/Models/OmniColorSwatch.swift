import Foundation

/// 屏幕取色导出格式
public enum OmniColorCopyFormat: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case hex
    case rgb
    case hsl
    case swiftUI

    public var id: String { rawValue }
}

/// 屏幕取色历史条目
public struct OmniColorSwatch: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public let color: OmniRGBAColor
    public let capturedAt: Date

    public init(id: UUID = UUID(), color: OmniRGBAColor, capturedAt: Date = Date()) {
        self.id = id
        self.color = color
        self.capturedAt = capturedAt
    }

    public var hexString: String {
        OmniColorFormatConverter.hexString(from: color)
    }

    public var rgbString: String {
        OmniColorFormatConverter.rgbString(from: color)
    }

    public var hslString: String {
        OmniColorFormatConverter.hslString(from: color)
    }

    public var swiftUICodeString: String {
        if color.alpha < 0.999 {
            return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f, opacity: %.2f)", color.red, color.green, color.blue, color.alpha)
        }
        return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", color.red, color.green, color.blue)
    }

    public func formatted(as format: OmniColorCopyFormat) -> String {
        switch format {
        case .hex: return hexString
        case .rgb: return rgbString
        case .hsl: return hslString
        case .swiftUI: return swiftUICodeString
        }
    }
}

/// 最近取色色板历史管理器（按 HEX 去重并保留上限 8 条）
public enum OmniColorSwatchHistory: Sendable {
    public static let maxCount = 8

    public static func appending(_ swatch: OmniColorSwatch, to existing: [OmniColorSwatch]) -> [OmniColorSwatch] {
        let hex = swatch.hexString
        var filtered = existing.filter { $0.hexString != hex }
        filtered.insert(swatch, at: 0)
        if filtered.count > maxCount {
            filtered = Array(filtered.prefix(maxCount))
        }
        return filtered
    }
}
