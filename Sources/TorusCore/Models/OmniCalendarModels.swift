import Foundation

/// 识别到的线上会议平台类型
public enum OmniMeetingPlatform: String, Codable, Sendable, Equatable, Hashable {
    case zoom
    case tencentMeeting
    case feishu
    case teams
    case googleMeet
    case webex
    case dingTalk
    case generic
}

/// 今日近期日程条目（按需授权 EventKit 读取，仅在内存中实时展示）
public struct OmniUpcomingMeetingItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let calendarTitle: String
    public let meetingURL: URL?
    public let platform: OmniMeetingPlatform?

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        calendarTitle: String,
        meetingURL: URL? = nil,
        platform: OmniMeetingPlatform? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.calendarTitle = calendarTitle
        self.meetingURL = meetingURL
        self.platform = platform
    }

    public func isOngoing(at now: Date = Date()) -> Bool {
        now >= startDate && now < endDate
    }

    public func minutesUntilStart(at now: Date = Date()) -> Int {
        Int(ceil(startDate.timeIntervalSince(now) / 60.0))
    }

    /// 开会前 15 分钟内或进行中视作「即将/正在开会」，高亮一键入会
    public func isImminent(at now: Date = Date()) -> Bool {
        isOngoing(at: now) || (startDate > now && startDate.timeIntervalSince(now) <= 900)
    }
}

/// 日程链接与常见会议平台提取器（纯函数逻辑，完整可单测）
public enum OmniMeetingLinkParser: Sendable {
    public static func extract(
        url: URL? = nil,
        location: String? = nil,
        notes: String? = nil
    ) -> (url: URL, platform: OmniMeetingPlatform)? {
        var candidates: [URL] = []
        if let url, isSupportedWebURL(url) {
            candidates.append(url)
        }
        for field in [location, notes] {
            guard let field, !field.isEmpty else { continue }
            candidates.append(contentsOf: extractURLs(from: field))
        }
        guard !candidates.isEmpty else { return nil }
        for candidate in candidates {
            if let platform = detectKnownPlatform(for: candidate) {
                return (candidate, platform)
            }
        }
        return (candidates[0], .generic)
    }

    public static func detectKnownPlatform(for url: URL) -> OmniMeetingPlatform? {
        let host = (url.host ?? "").lowercased()
        let full = url.absoluteString.lowercased()
        if host.contains("zoom.us") || host.contains("zoom.com.cn") || full.contains("zoommtg://") {
            return .zoom
        }
        if host.contains("meeting.tencent.com") || host.contains("voovmeeting.com") {
            return .tencentMeeting
        }
        if host.contains("feishu.cn") || host.contains("larksuite.com") || host.contains("vc.feishu.cn") {
            return .feishu
        }
        if host.contains("teams.microsoft.com") || host.contains("teams.live.com") {
            return .teams
        }
        if host.contains("meet.google.com") {
            return .googleMeet
        }
        if host.contains("webex.com") {
            return .webex
        }
        if host.contains("dingtalk.com") {
            return .dingTalk
        }
        return nil
    }

    private static func isSupportedWebURL(_ url: URL) -> Bool {
        let scheme = (url.scheme ?? "").lowercased()
        return scheme == "https" || scheme == "http" || scheme == "zoommtg"
    }

    private static func extractURLs(from text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var urls: [URL] = []
        for match in detector.matches(in: text, options: [], range: range) {
            if let url = match.url, isSupportedWebURL(url) {
                urls.append(url)
            }
        }
        return urls
    }
}
