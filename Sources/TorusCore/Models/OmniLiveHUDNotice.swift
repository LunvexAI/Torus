import Foundation

/// 顶部非激活 Live HUD 状态胶囊色彩语义
public enum OmniLiveHUDTint: String, Sendable, Equatable, Hashable {
    case brand
    case green
    case orange
    case red
    case blue
}

/// 顶部非激活 Live HUD 状态通知载荷
public struct OmniLiveHUDNotice: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let symbolName: String
    public let title: String
    public let detail: String?
    public let tint: OmniLiveHUDTint
    public let progress: Double?
    public let durationSeconds: Double

    public init(
        id: UUID = UUID(),
        symbolName: String,
        title: String,
        detail: String? = nil,
        tint: OmniLiveHUDTint = .brand,
        progress: Double? = nil,
        durationSeconds: Double = 1.8
    ) {
        self.id = id
        self.symbolName = symbolName
        self.title = title
        let trimmedDetail = detail?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detail = (trimmedDetail?.isEmpty == false) ? trimmedDetail : nil
        self.tint = tint
        if let progress {
            self.progress = min(1.0, max(0.0, progress.isFinite ? progress : 0.0))
        } else {
            self.progress = nil
        }
        let validDuration = durationSeconds.isFinite ? durationSeconds : 1.8
        self.durationSeconds = min(5.0, max(0.8, validDuration))
    }
}
