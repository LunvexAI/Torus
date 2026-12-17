import Foundation
#if canImport(AppKit)
import AppKit
#endif
#if canImport(ApplicationServices)
import ApplicationServices
#endif

/// 系统媒体快捷键控制命令
public enum OmniMediaControlCommand: String, Sendable, Equatable {
    case previous
    case playPause
    case next
}

/// 当前正在播放曲目与状态快照（包含标题、歌手、专辑、时长、进度与封面数据）
public struct OmniNowPlayingSnapshot: Sendable, Equatable, Hashable {
    public static let empty = OmniNowPlayingSnapshot()

    public var isPlaying: Bool
    public var title: String
    public var artist: String
    public var album: String
    public var playerName: String
    public var durationSeconds: Double?
    public var positionSeconds: Double?
    public var artworkData: Data?
    public var sourceBundleID: String?
    public var sampleDate: Date

    public init(
        isPlaying: Bool = false,
        title: String = "",
        artist: String = "",
        album: String = "",
        playerName: String = "",
        durationSeconds: Double? = nil,
        positionSeconds: Double? = nil,
        artworkData: Data? = nil,
        sourceBundleID: String? = nil,
        sampleDate: Date = Date()
    ) {
        self.isPlaying = isPlaying
        self.title = title
        self.artist = artist
        self.album = album
        self.playerName = playerName
        self.durationSeconds = durationSeconds
        self.positionSeconds = positionSeconds
        self.artworkData = artworkData
        self.sourceBundleID = sourceBundleID
        self.sampleDate = sampleDate
    }

    public var hasMetadata: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 比较面向 UI 展示的实质内容是否一致（忽略 sampleDate 轮询时间戳，进度按整秒粒度比对）
    public func hasSameDisplayState(as other: OmniNowPlayingSnapshot) -> Bool {
        let posA = positionSeconds.map { Int($0.rounded(.towardZero)) }
        let posB = other.positionSeconds.map { Int($0.rounded(.towardZero)) }
        let durA = durationSeconds.map { Int($0.rounded(.towardZero)) }
        let durB = other.durationSeconds.map { Int($0.rounded(.towardZero)) }
        return isPlaying == other.isPlaying
            && title == other.title
            && artist == other.artist
            && album == other.album
            && playerName == other.playerName
            && durA == durB
            && posA == posB
            && artworkData == other.artworkData
            && sourceBundleID == other.sourceBundleID
    }

    /// 区分视频/直播平台与音乐/播客源，用于在菜单栏胶囊匹配合适徽标
    public var isVideoPlatform: Bool {
        let lower = playerName.lowercased()
        if lower == "youtube music" { return false }
        return lower.contains("bilibili")
            || lower.contains("youtube")
            || lower == "douyin"
            || lower == "xigua"
            || lower == "iqiyi"
            || lower == "tencent video"
            || lower == "youku"
            || lower == "mango tv"
            || lower == "twitch"
            || lower == "netflix"
            || lower == "vimeo"
            || lower == "disney+"
            || lower == "iina"
            || lower == "vlc"
            || lower == "quicktime"
            || lower == "xiaohongshu"
            || lower == "weibo"
            || lower == "zhihu"
            || lower == "x"
            || lower == "twitter"
            || lower == "tiktok"
            || lower == "huya live"
            || lower == "douyu live"
            || lower == "acfun"
            || lower == "cctv"
            || lower == "coursera"
            || lower == "udemy"
            || lower == "baidu netdisk"
            || lower == "aliyun drive"
            || lower == "quark"
            || lower == "plex"
    }

    public var subtitleText: String {
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedArtist.isEmpty && !trimmedAlbum.isEmpty && trimmedAlbum != trimmedArtist {
            return "\(trimmedArtist) · \(trimmedAlbum)"
        }
        return !trimmedArtist.isEmpty ? trimmedArtist : trimmedAlbum
    }

    public var compactMenuBarLabel: String {
        guard hasMetadata else {
            return playerName.isEmpty ? "Music" : playerName
        }
        return title
    }

    /// 菜单栏跑马灯完整展示文本：优先展示「曲名 · 歌手」，无曲目时回落至播放器名
    public var marqueeMenuBarLabel: String {
        guard hasMetadata else {
            return compactMenuBarLabel
        }
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedArtist.isEmpty ? title : "\(title) · \(trimmedArtist)"
    }

    public var progressFraction: Double {
        guard let dur = durationSeconds, dur > 0.5, let pos = positionSeconds else {
            return 0.0
        }
        return max(0.0, min(1.0, pos / dur))
    }

    public static func formatTimestamp(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds.rounded(.towardZero))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }

    public var formattedPosition: String {
        Self.formatTimestamp(positionSeconds)
    }

    public var formattedDuration: String {
        Self.formatTimestamp(durationSeconds)
    }
}

/// CoreAudio 活跃音频进程归属解析器（纯函数，支持单元测试注入运行应用与父进程链）
public enum OmniAudioProcessAttribution: Sendable {
    public struct RunningAppInfo: Sendable, Equatable, Hashable {
        public let bundleID: String
        public let localizedName: String
        public let pid: pid_t

        public init(bundleID: String, localizedName: String, pid: pid_t) {
            self.bundleID = bundleID
            self.localizedName = localizedName
            self.pid = pid
        }
    }

    public struct AudibleHost: Sendable, Equatable, Hashable {
        public let bundleID: String
        public let localizedName: String
        public let pid: pid_t

        public init(bundleID: String, localizedName: String, pid: pid_t) {
            self.bundleID = bundleID
            self.localizedName = localizedName
            self.pid = pid
        }
    }

    public struct Result: Sendable, Equatable {
        public let audibleHosts: [AudibleHost]
        public let audibleWebContentPIDs: Set<pid_t>
        private let lowercasedAudibleBundleIDs: Set<String>

        public init(audibleHosts: [AudibleHost], audibleWebContentPIDs: Set<pid_t>) {
            self.audibleHosts = audibleHosts
            self.audibleWebContentPIDs = audibleWebContentPIDs
            self.lowercasedAudibleBundleIDs = Set(audibleHosts.map { $0.bundleID.lowercased() })
        }

        public func isAudible(bundleID: String) -> Bool {
            lowercasedAudibleBundleIDs.contains(bundleID.lowercased())
        }
    }

    private static let ignoredSystemBundleIDs: Set<String> = [
        "com.torus.app",
        "com.apple.finder",
        "com.apple.systemuiserver",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.dock",
        "com.apple.loginwindow",
        "com.apple.siri",
        "com.apple.audio.corespeechd",
        "com.apple.coreaudiod",
        "com.apple.terminal",
        "com.googlecode.iterm2",
        "com.apple.dt.xcode",
        "com.apple.mail",
        "com.apple.mobilesms",
        "com.apple.systempreferences",
        "com.apple.preview",
        "com.apple.notes",
        "com.apple.ical",
        "com.apple.reminders",
        "com.microsoft.vscode",
        "com.todesktop.230313mzl4w4u92",
        "com.tencent.xinwechat",
        "com.alibaba.dingtalkmac",
        "com.electron.lark",
        "com.bytedance.feishu",
        "com.tinyspeck.slackmacgap",
        "ru.keepcoder.telegram",
        "org.telegram.desktop",
        "us.zoom.xos",
        "com.tencent.meeting",
        "com.raycast.macos",
        "com.apple.screencaptureui",
        "com.apple.quicklook.ui.helper",
        "com.exafunction.windsurf",
        "com.google.antigravity"
    ]

    public static func attribute(
        processes: [OmniActiveAudioProcess],
        runningApps: [RunningAppInfo],
        parentPIDProvider: (pid_t) -> pid_t?
    ) -> Result {
        var appByPID: [pid_t: RunningAppInfo] = [:]
        var runningAppsLower: [(lowerID: String, app: RunningAppInfo)] = []
        for app in runningApps where !app.bundleID.isEmpty {
            appByPID[app.pid] = app
            runningAppsLower.append((app.bundleID.lowercased(), app))
        }
        // 长 BundleID 优先做前缀匹配，避免同一品牌套件碰撞
        runningAppsLower.sort { $0.lowerID.count > $1.lowerID.count }

        var hosts: [AudibleHost] = []
        var seenHostBundleLower = Set<String>()
        var webContentPIDs = Set<pid_t>()

        func appendHost(_ app: RunningAppInfo) {
            let lower = app.bundleID.lowercased()
            guard !ignoredSystemBundleIDs.contains(lower),
                  seenHostBundleLower.insert(lower).inserted else {
                return
            }
            hosts.append(AudibleHost(bundleID: app.bundleID, localizedName: app.localizedName, pid: app.pid))
        }

        for proc in processes where proc.isRunningOutput {
            let lowerProcBundle = proc.bundleID.lowercased()
            if ignoredSystemBundleIDs.contains(lowerProcBundle) {
                continue
            }

            if lowerProcBundle.hasPrefix("com.apple.webkit.") {
                webContentPIDs.insert(proc.pid)
            }

            if let direct = appByPID[proc.pid] {
                appendHost(direct)
                continue
            }

            var matchedHost: RunningAppInfo? = nil
            var curPID = proc.pid
            for _ in 0..<6 {
                guard let ppid = parentPIDProvider(curPID), ppid > 1 else { break }
                if let host = appByPID[ppid] {
                    matchedHost = host
                    break
                }
                curPID = ppid
            }
            if let matchedHost {
                appendHost(matchedHost)
                continue
            }

            // Safari / Safari Technology Preview 的 WebContent 进程常由 launchd 托管，关联到正在运行的 Safari
            if lowerProcBundle.hasPrefix("com.apple.webkit.") {
                webContentPIDs.insert(proc.pid)
                for candidateID in ["com.apple.safari", "com.apple.safaritechnologypreview"] {
                    if let safari = runningAppsLower.first(where: { $0.lowerID == candidateID })?.app {
                        appendHost(safari)
                    }
                }
                continue
            }

            // Helper / Extension 子进程前缀归属（如 com.google.Chrome.helper -> com.google.Chrome）
            if !lowerProcBundle.isEmpty,
               let prefixHost = runningAppsLower.first(where: {
                   lowerProcBundle == $0.lowerID || lowerProcBundle.hasPrefix($0.lowerID + ".")
               })?.app {
                appendHost(prefixHost)
            } else if !proc.bundleID.isEmpty, !lowerProcBundle.hasPrefix("com.apple.xpc.") {
                let fallbackName = proc.bundleID.split(separator: ".").last.map(String.init) ?? proc.bundleID
                appendHost(RunningAppInfo(bundleID: proc.bundleID, localizedName: fallbackName, pid: proc.pid))
            }
        }

        return Result(audibleHosts: hosts, audibleWebContentPIDs: webContentPIDs)
    }
}

/// 纯函数解析器：解析 Music / Spotify AppleScript `||` 分隔输出（兼容 3 字段与 6 字段）
public enum OmniNowPlayingParser: Sendable {
    public static func parseAppleScriptOutput(
        _ output: String,
        playerName: String,
        sampleDate: Date = Date()
    ) -> OmniNowPlayingSnapshot? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.components(separatedBy: "||")
        guard parts.count >= 3 else { return nil }
        let stateToken = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let album = parts.count >= 4 ? parts[3].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let rawDuration = parts.count >= 5 ? parseLocalizedDouble(parts[4]) : nil
        let rawPosition = parts.count >= 6 ? parseLocalizedDouble(parts[5]) : nil
        let normalizedDuration: Double? = {
            guard let rawDuration, rawDuration > 0 else { return nil }
            // Spotify AppleScript `duration of current track` 单位为毫秒（通常 > 1000 且可能是几万到几十万）
            if playerName == "Spotify" && rawDuration > 1800 {
                return rawDuration / 1000.0
            }
            return rawDuration
        }()
        let normalizedPosition: Double? = {
            guard let rawPosition, rawPosition >= 0 else { return nil }
            return rawPosition
        }()

        let bundleID: String? = (playerName == "Spotify") ? "com.spotify.client" : (playerName == "Music" ? "com.apple.Music" : nil)

        return OmniNowPlayingSnapshot(
            isPlaying: stateToken == "playing",
            title: title,
            artist: artist,
            album: album,
            playerName: playerName,
            durationSeconds: normalizedDuration,
            positionSeconds: normalizedPosition,
            artworkData: nil,
            sourceBundleID: bundleID,
            sampleDate: sampleDate
        )
    }

    private static func parseLocalizedDouble(_ raw: String) -> Double? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else {
            return nil
        }
        return value
    }
}

/// 桌面影音播放器窗口标题纯函数解析器
public enum OmniDesktopPlayerTitleParser: Sendable {
    public struct SupportedApp: Sendable, Equatable {
        public let bundleID: String
        public let displayName: String
        public let splitsArtist: Bool

        public init(bundleID: String, displayName: String, splitsArtist: Bool = true) {
            self.bundleID = bundleID
            self.displayName = displayName
            self.splitsArtist = splitsArtist
        }
    }

    public static let supportedApps: [SupportedApp] = [
        SupportedApp(bundleID: "com.netease.163music", displayName: "NetEase Music", splitsArtist: true),
        SupportedApp(bundleID: "com.tencent.QQMusicMac", displayName: "QQ Music", splitsArtist: true),
        SupportedApp(bundleID: "com.luna.music", displayName: "Soda Music", splitsArtist: true),
        SupportedApp(bundleID: "com.bytedance.soda.music", displayName: "Soda Music", splitsArtist: true),
        SupportedApp(bundleID: "com.kugou.mac", displayName: "Kugou Music", splitsArtist: true),
        SupportedApp(bundleID: "com.colliderli.iina", displayName: "IINA", splitsArtist: false),
        SupportedApp(bundleID: "org.videolan.vlc", displayName: "VLC", splitsArtist: false),
        SupportedApp(bundleID: "com.apple.QuickTimePlayerX", displayName: "QuickTime", splitsArtist: false),
        SupportedApp(bundleID: "com.apple.podcasts", displayName: "Podcasts", splitsArtist: true),
        SupportedApp(bundleID: "com.bilibili.bilibili", displayName: "Bilibili", splitsArtist: false),
        SupportedApp(bundleID: "tv.danmaku.bili", displayName: "Bilibili", splitsArtist: false),
        SupportedApp(bundleID: "com.ximalaya.tingmac", displayName: "Himalaya", splitsArtist: true),
        SupportedApp(bundleID: "com.apple.TV", displayName: "Apple TV", splitsArtist: false),
        SupportedApp(bundleID: "com.firecore.infuse", displayName: "Infuse", splitsArtist: false),
        SupportedApp(bundleID: "io.mpv", displayName: "mpv", splitsArtist: false),
        SupportedApp(bundleID: "com.elmedia.player", displayName: "Elmedia", splitsArtist: false),
        SupportedApp(bundleID: "com.tidal.desktop", displayName: "TIDAL", splitsArtist: true)
    ]

    private static let ignoredTitles: Set<String> = [
        "网易云音乐", "qq音乐", "汽水音乐", "酷狗音乐", "登录", "设置", "偏好设置",
        "neteasecloudmusic", "qqmusic", "sodamusic", "kugoumusic", "preferences", "settings", "login", "miniplayer",
        "iina", "vlc", "vlc media player", "quicktime player", "podcasts", "播客",
        "bilibili", "哔哩哔哩", "喜马拉雅", "open file", "playlist", "播放列表", "桌面歌词", "open..."
    ]

    private static let removableSuffixes: [String] = [
        " - 网易云音乐", " - QQ音乐", " - 汽水音乐", " - 酷狗音乐",
        " - VLC media player", " — IINA", " - IINA", " - QuickTime Player",
        " - 哔哩哔哩", "_哔哩哔哩", " - 喜马拉雅", " - Podcasts"
    ]

    public static func supportedApp(for bundleID: String) -> SupportedApp? {
        supportedApps.first { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public static func parse(
        windowTitle: String,
        bundleID: String,
        sampleDate: Date = Date()
    ) -> OmniNowPlayingSnapshot? {
        guard let app = supportedApp(for: bundleID) else { return nil }
        var cleaned = stripLeadingPlaybackMarker(windowTitle)
        guard !cleaned.isEmpty, !ignoredTitles.contains(cleaned.lowercased()) else { return nil }

        for suffix in removableSuffixes.sorted(by: { $0.count > $1.count }) where cleaned.hasSuffix(suffix) {
            cleaned = String(cleaned.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        guard !cleaned.isEmpty, !ignoredTitles.contains(cleaned.lowercased()) else { return nil }

        let title: String
        let artist: String
        if app.splitsArtist {
            let split = splitTitleAndArtist(cleaned)
            title = split.title
            artist = split.artist
        } else {
            title = cleaned
            artist = ""
        }
        guard !title.isEmpty, !ignoredTitles.contains(title.lowercased()) else { return nil }

        return OmniNowPlayingSnapshot(
            isPlaying: true,
            title: title,
            artist: artist,
            album: "",
            playerName: app.displayName,
            durationSeconds: nil,
            positionSeconds: nil,
            artworkData: nil,
            sourceBundleID: app.bundleID,
            sampleDate: sampleDate
        )
    }

    fileprivate static func stripLeadingPlaybackMarker(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["▶ ", "▶︎ ", "🔊 "] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    fileprivate static func splitTitleAndArtist(_ raw: String) -> (title: String, artist: String) {
        for sep in [" - ", " · ", " — "] {
            if let range = raw.range(of: sep, options: .backwards) {
                let left = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let right = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !left.isEmpty && !right.isEmpty {
                    return (left, right)
                }
            }
        }
        return (raw, "")
    }
}

/// 主流浏览器媒体标签页与全站兜底纯函数解析器
public enum OmniWebMediaTabParser: Sendable {
    public static let batchFieldSeparator = "::TORUS::"

    public struct Rule: Sendable {
        public let hostKeywords: [String]
        public let requiredPathPrefixes: [String]
        public let requiredPathSubstrings: [String]
        public let requiresAudibleContext: Bool
        public let platform: String
        public let stripSuffixes: [String]
        public let splitsArtist: Bool
        public let genericTitles: [String]

        public init(
            hostKeywords: [String],
            requiredPathPrefixes: [String] = [],
            requiredPathSubstrings: [String] = [],
            requiresAudibleContext: Bool = false,
            platform: String,
            stripSuffixes: [String],
            splitsArtist: Bool,
            genericTitles: [String] = []
        ) {
            self.hostKeywords = hostKeywords
            self.requiredPathPrefixes = requiredPathPrefixes
            self.requiredPathSubstrings = requiredPathSubstrings
            self.requiresAudibleContext = requiresAudibleContext
            self.platform = platform
            self.stripSuffixes = stripSuffixes
            self.splitsArtist = splitsArtist
            self.genericTitles = genericTitles
        }
    }

    private static let rules: [Rule] = [
        Rule(
            hostKeywords: ["live.bilibili.com"],
            platform: "Bilibili Live",
            stripSuffixes: [" - 哔哩哔哩直播，二次元弹幕直播平台", "_哔哩哔哩直播", " - 哔哩哔哩直播", " - 哔哩哔哩"],
            splitsArtist: false,
            genericTitles: ["哔哩哔哩直播"]
        ),
        Rule(
            hostKeywords: ["bilibili.com"],
            requiredPathPrefixes: ["/video/", "/bangumi/", "/cheese/", "/list/", "/watchlater"],
            platform: "Bilibili",
            stripSuffixes: ["_哔哩哔哩 (゜-゜)つロ 干杯~-bilibili", "_哔哩哔哩_bilibili", " - 哔哩哔哩", "_bilibili"],
            splitsArtist: false,
            genericTitles: ["bilibili", "哔哩哔哩"]
        ),
        Rule(
            hostKeywords: ["music.youtube.com"],
            platform: "YouTube Music",
            stripSuffixes: [" - YouTube Music"],
            splitsArtist: true,
            genericTitles: ["youtube music"]
        ),
        Rule(
            hostKeywords: ["youtube.com", "youtu.be"],
            requiredPathPrefixes: ["/watch", "/shorts", "/live"],
            platform: "YouTube",
            stripSuffixes: [" - YouTube"],
            splitsArtist: false,
            genericTitles: ["youtube"]
        ),
        Rule(
            hostKeywords: ["douyin.com"],
            requiredPathPrefixes: ["/video/", "/jingxuan", "/live/"],
            platform: "Douyin",
            stripSuffixes: [" - 抖音网页版", " - 抖音"],
            splitsArtist: false,
            genericTitles: ["抖音", "抖音-记录美好生活"]
        ),
        Rule(
            hostKeywords: ["ixigua.com"],
            platform: "Xigua",
            stripSuffixes: [" - 西瓜视频"],
            splitsArtist: false,
            genericTitles: ["西瓜视频"]
        ),
        Rule(
            hostKeywords: ["iqiyi.com"],
            requiredPathPrefixes: ["/v_", "/w_", "/kszt_"],
            platform: "iQIYI",
            stripSuffixes: ["-高清正版视频在线观看-爱奇艺", " - 爱奇艺", "-爱奇艺"],
            splitsArtist: false,
            genericTitles: ["爱奇艺"]
        ),
        Rule(
            hostKeywords: ["v.qq.com"],
            requiredPathPrefixes: ["/x/cover/", "/x/page/"],
            platform: "Tencent Video",
            stripSuffixes: ["_1080P在线观看平台_腾讯视频", " - 腾讯视频", "_腾讯视频"],
            splitsArtist: false,
            genericTitles: ["腾讯视频"]
        ),
        Rule(
            hostKeywords: ["youku.com"],
            requiredPathPrefixes: ["/v_show/", "/video/"],
            platform: "Youku",
            stripSuffixes: ["-优酷视频", " - 优酷", "—优酷"],
            splitsArtist: false,
            genericTitles: ["优酷"]
        ),
        Rule(
            hostKeywords: ["mgtv.com"],
            requiredPathPrefixes: ["/b/", "/l/"],
            platform: "Mango TV",
            stripSuffixes: ["_芒果TV", " - 芒果TV"],
            splitsArtist: false,
            genericTitles: ["芒果tv"]
        ),
        Rule(
            hostKeywords: ["xiaohongshu.com"],
            requiredPathPrefixes: ["/explore/", "/discovery/item/"],
            requiresAudibleContext: true,
            platform: "Xiaohongshu",
            stripSuffixes: [" - 小红书", "_小红书"],
            splitsArtist: false,
            genericTitles: ["小红书", "小红书 - 你的生活兴趣社区"]
        ),
        Rule(
            hostKeywords: ["weibo.com"],
            requiredPathPrefixes: ["/tv/"],
            requiresAudibleContext: true,
            platform: "Weibo",
            stripSuffixes: [" 的微博视频", " - 微博"],
            splitsArtist: false,
            genericTitles: ["微博", "微博视频"]
        ),
        Rule(
            hostKeywords: ["zhihu.com"],
            requiredPathPrefixes: ["/zvideo/"],
            platform: "Zhihu",
            stripSuffixes: [" - 知乎"],
            splitsArtist: false,
            genericTitles: ["知乎", "有问题，就会有答案"]
        ),
        Rule(
            hostKeywords: ["x.com", "twitter.com"],
            requiredPathSubstrings: ["/status/", "/i/broadcasts/"],
            requiresAudibleContext: true,
            platform: "X",
            stripSuffixes: [" on X", " / X", " / Twitter"],
            splitsArtist: false,
            genericTitles: ["x", "twitter", "home", "explore"]
        ),
        Rule(
            hostKeywords: ["tiktok.com"],
            requiredPathPrefixes: ["/@", "/video/", "/live"],
            platform: "TikTok",
            stripSuffixes: [" | TikTok", " - TikTok"],
            splitsArtist: false,
            genericTitles: ["tiktok"]
        ),
        Rule(
            hostKeywords: ["huya.com"],
            platform: "Huya Live",
            stripSuffixes: [" - 虎牙直播", "-虎牙直播"],
            splitsArtist: false,
            genericTitles: ["虎牙直播"]
        ),
        Rule(
            hostKeywords: ["douyu.com"],
            platform: "Douyu Live",
            stripSuffixes: [" - 斗鱼直播", "_斗鱼直播", "-斗鱼"],
            splitsArtist: false,
            genericTitles: ["斗鱼", "斗鱼直播"]
        ),
        Rule(
            hostKeywords: ["acfun.cn"],
            requiredPathPrefixes: ["/v/", "/bangumi/"],
            platform: "AcFun",
            stripSuffixes: [" - AcFun弹幕视频网 - 认真你就输啦 (・ω・)ノ- ( ゜- ゜)つロ", " - AcFun弹幕视频网", " - AcFun"],
            splitsArtist: false,
            genericTitles: ["acfun"]
        ),
        Rule(
            hostKeywords: ["cctv.com"],
            platform: "CCTV",
            stripSuffixes: ["_视频_央视网", "_央视网", " - 央视网"],
            splitsArtist: false,
            genericTitles: ["央视网", "cctv"]
        ),
        Rule(
            hostKeywords: ["coursera.org"],
            requiredPathPrefixes: ["/learn/", "/lecture/"],
            requiresAudibleContext: true,
            platform: "Coursera",
            stripSuffixes: [" | Coursera", " - Coursera"],
            splitsArtist: false,
            genericTitles: ["coursera"]
        ),
        Rule(
            hostKeywords: ["udemy.com"],
            requiredPathPrefixes: ["/course/"],
            requiresAudibleContext: true,
            platform: "Udemy",
            stripSuffixes: [" | Udemy", " - Udemy"],
            splitsArtist: false,
            genericTitles: ["udemy"]
        ),
        Rule(
            hostKeywords: ["pan.baidu.com"],
            requiredPathPrefixes: ["/play/", "/mbox/"],
            requiresAudibleContext: true,
            platform: "Baidu Netdisk",
            stripSuffixes: ["_百度网盘", " - 百度网盘"],
            splitsArtist: false,
            genericTitles: ["百度网盘"]
        ),
        Rule(
            hostKeywords: ["alipan.com", "aliyundrive.com"],
            requiredPathPrefixes: ["/s/", "/drive/"],
            requiresAudibleContext: true,
            platform: "Aliyun Drive",
            stripSuffixes: [" - 阿里云盘", "_阿里云盘"],
            splitsArtist: false,
            genericTitles: ["阿里云盘"]
        ),
        Rule(
            hostKeywords: ["pan.quark.cn"],
            requiredPathPrefixes: ["/s/", "/list"],
            requiresAudibleContext: true,
            platform: "Quark",
            stripSuffixes: [" - 夸克网盘", "_夸克网盘"],
            splitsArtist: false,
            genericTitles: ["夸克网盘"]
        ),
        Rule(
            hostKeywords: ["app.plex.tv"],
            platform: "Plex",
            stripSuffixes: [" - Plex", " | Plex"],
            splitsArtist: false,
            genericTitles: ["plex"]
        ),
        Rule(
            hostKeywords: ["twitch.tv"],
            platform: "Twitch",
            stripSuffixes: [" - Twitch"],
            splitsArtist: false,
            genericTitles: ["twitch"]
        ),
        Rule(
            hostKeywords: ["netflix.com"],
            requiredPathPrefixes: ["/watch/"],
            platform: "Netflix",
            stripSuffixes: [" - Netflix", " | Netflix"],
            splitsArtist: false,
            genericTitles: ["netflix"]
        ),
        Rule(
            hostKeywords: ["vimeo.com"],
            platform: "Vimeo",
            stripSuffixes: [" on Vimeo", " - Vimeo"],
            splitsArtist: false,
            genericTitles: ["vimeo"]
        ),
        Rule(
            hostKeywords: ["disneyplus.com"],
            requiredPathPrefixes: ["/video/", "/play/"],
            platform: "Disney+",
            stripSuffixes: [" | Disney+", " - Disney+"],
            splitsArtist: false,
            genericTitles: ["disney+"]
        ),
        Rule(
            hostKeywords: ["music.163.com"],
            platform: "NetEase Web",
            stripSuffixes: [" - 单曲 - 网易云音乐", " - 歌单 - 网易云音乐", " - 网易云音乐"],
            splitsArtist: true,
            genericTitles: ["网易云音乐"]
        ),
        Rule(
            hostKeywords: ["y.qq.com"],
            platform: "QQ Music Web",
            stripSuffixes: [" - QQ音乐-千万正版音乐海量无损曲库新歌热歌天天畅听的高品质音乐平台！", " - QQ音乐"],
            splitsArtist: true,
            genericTitles: ["qq音乐"]
        ),
        Rule(
            hostKeywords: ["open.spotify.com"],
            requiredPathPrefixes: ["/track", "/album", "/playlist", "/episode"],
            platform: "Spotify Web",
            stripSuffixes: [" | Spotify", " - Spotify"],
            splitsArtist: true,
            genericTitles: ["spotify"]
        ),
        Rule(
            hostKeywords: ["music.apple.com"],
            platform: "Apple Music Web",
            stripSuffixes: [" - Apple Music (CN)", " - Apple Music (US)", " - Apple Music"],
            splitsArtist: true,
            genericTitles: ["apple music"]
        ),
        Rule(
            hostKeywords: ["soundcloud.com"],
            platform: "SoundCloud",
            stripSuffixes: [" | Listen online for free on SoundCloud", " | SoundCloud"],
            splitsArtist: true,
            genericTitles: ["soundcloud"]
        ),
        Rule(
            hostKeywords: ["kugou.com"],
            platform: "Kugou Web",
            stripSuffixes: ["_酷狗音乐", " - 酷狗音乐"],
            splitsArtist: true,
            genericTitles: ["酷狗音乐"]
        ),
        Rule(
            hostKeywords: ["kuwo.cn"],
            platform: "Kuwo Web",
            stripSuffixes: ["_酷我音乐", " - 酷我音乐"],
            splitsArtist: true,
            genericTitles: ["酷我音乐"]
        ),
        Rule(
            hostKeywords: ["ximalaya.com"],
            requiredPathPrefixes: ["/sound/", "/album/"],
            platform: "Himalaya Web",
            stripSuffixes: ["_喜马拉雅", " - 喜马拉雅"],
            splitsArtist: false,
            genericTitles: ["喜马拉雅"]
        ),
        Rule(
            hostKeywords: ["xiaoyuzhoufm.com"],
            requiredPathPrefixes: ["/episode/", "/podcast/"],
            platform: "Xiaoyuzhou",
            stripSuffixes: [" - 小宇宙", " | 小宇宙"],
            splitsArtist: true,
            genericTitles: ["小宇宙"]
        )
    ]

    private static let browserWindowSuffixes: [String] = [
        " - Safari Technology Preview",
        " - Chrome Canary",
        " - Chrome Beta",
        " - Google Chrome",
        " - Chromium",
        " — Mozilla Firefox",
        " - Mozilla Firefox",
        " — Firefox Developer Edition",
        " - Firefox Nightly",
        " — Zen Browser",
        " - Zen Browser",
        " - Microsoft Edge",
        " - Brave Browser",
        " - Brave",
        " - Vivaldi",
        " - Opera GX",
        " - Opera",
        " - QQ浏览器",
        " - QQBrowser",
        " - 夸克",
        " - Quark",
        " - Comet",
        " - Safari",
        " - Orion",
        " - Arc",
        " - Dia"
    ]

    private static let genericBrowserWindowTitles: Set<String> = [
        "", "new tab", "新标签页", "无标题", "untitled", "start page", "起始页",
        "google", "arc", "safari", "firefox", "zen browser", "chrome", "dia",
        "downloads", "下载", "settings", "设置", "extensions", "扩展程序", "history", "历史记录"
    ]

    private static let ignoredURLSchemes: Set<String> = [
        "about", "chrome", "chrome-extension", "arc", "edge", "brave",
        "vivaldi", "safari-extension", "moz-extension", "opera"
    ]

    private static let nonMediaHosts: Set<String> = [
        "localhost", "127.0.0.1", "0.0.0.0", "::1",
        "bing.com", "duckduckgo.com", "wikipedia.org",
        "github.com", "gitlab.com", "bitbucket.org", "stackoverflow.com",
        "developer.apple.com", "cloudflare.com", "dash.cloudflare.com",
        "vercel.com", "netlify.com", "supabase.com",
        "console.aws.amazon.com", "portal.azure.com", "console.cloud.google.com",
        "npmjs.com", "pypi.org",
        "chatgpt.com", "openai.com", "claude.ai", "gemini.google.com",
        "deepseek.com", "perplexity.ai",
        "notion.so", "figma.com", "linear.app", "atlassian.net",
        "mail.google.com", "outlook.live.com", "mail.qq.com", "mail.163.com",
        "docs.google.com", "sheets.google.com", "slides.google.com",
        "drive.google.com", "calendar.google.com",
        "feishu.cn", "larksuite.com", "dingtalk.com",
        "taobao.com", "tmall.com", "jd.com", "amazon.com", "amazon.cn"
    ]

    private static let nonMediaHostPrefixes: [String] = [
        "docs.", "doc.", "wiki.", "mail.", "admin.", "console.",
        "dashboard.", "status.", "auth.", "login.", "sso."
    ]

    private static let nonMediaWindowTitleKeywords: [String] = [
        " - github", " - google search", " - google 搜索",
        "chatgpt", "claude", "cloudflare", "stack overflow",
        "apple developer documentation",
        "| umami", " - umami", "settings |", "dashboard |",
        "analytics", "grafana", "kibana", "matomo", "plausible"
    ]

    /// 判断网页是否属于明显非音视频播放的日常办公/搜索/开发/混合信息流非媒体页面
    public static func isLikelyNonMediaWebPage(urlString: String, tabTitle: String) -> Bool {
        let trimmedTitle = tabTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["▶ ", "▶︎ ", "🔊 "].contains(where: { trimmedTitle.hasPrefix($0) }) {
            return false
        }
        let lowerTitle = trimmedTitle.lowercased()
        if ["| umami", " - umami", "settings |", "dashboard |", "admin |"].contains(where: { lowerTitle.contains($0) }) {
            return true
        }
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let rawHost = url.host?.lowercased() else {
            return true
        }
        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        let path = url.path.lowercased()

        let explicitMediaPathTokens = ["/watch", "/video/", "/play", "/live/", "/episode/", "/audio/", "/zvideo/"]
        if explicitMediaPathTokens.contains(where: { path.contains($0) }) {
            return false
        }

        if host.hasSuffix(".local") || host == "local" {
            return true
        }
        if nonMediaHosts.contains(host)
            || nonMediaHosts.contains(where: { host.hasSuffix("." + $0) }) {
            // mail.google.com / developer.apple.com 等及主站；注意仅 pan.baidu.com 可放行，主站/搜索 baidu.com 拦截
            if host == "baidu.com" { return true }
            return true
        }
        if host == "baidu.com" || host == "google.com" || host.hasPrefix("google.") || host.contains(".google.") {
            return true
        }
        if host.hasPrefix("jira.") || host.contains(".jira.") {
            return true
        }
        if nonMediaHostPrefixes.contains(where: { host.hasPrefix($0) }) {
            return true
        }

        // 混合内容站点的非媒体路径（首页、搜索页、文本问答、普通推文首页等）
        if host == "zhihu.com" || host.hasSuffix(".zhihu.com") {
            return !path.hasPrefix("/zvideo/")
        }
        if host == "weibo.com" || host.hasSuffix(".weibo.com") {
            return !path.hasPrefix("/tv/")
        }
        if host == "xiaohongshu.com" || host.hasSuffix(".xiaohongshu.com") {
            return !path.hasPrefix("/explore/") && !path.hasPrefix("/discovery/item/")
        }
        if host == "douyin.com" || host.hasSuffix(".douyin.com") {
            return !path.hasPrefix("/video/") && !path.hasPrefix("/jingxuan")
        }
        if host == "x.com" || host == "twitter.com" || host.hasSuffix(".x.com") || host.hasSuffix(".twitter.com") {
            return !path.contains("/status/") && !path.contains("/i/broadcasts/")
        }
        if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            if host == "music.youtube.com" { return false }
            return path.isEmpty || path == "/" || path.hasPrefix("/results")
        }
        if host == "bilibili.com" || host.hasSuffix(".bilibili.com") {
            if host == "live.bilibili.com" { return path.isEmpty || path == "/" }
            return path.isEmpty || path == "/" || path.hasPrefix("/search")
        }
        return false
    }

    private static let positiveMediaFileExtensions: [String] = [
        ".mp4", ".m3u8", ".mp3", ".flac", ".m4a", ".wav", ".webm", ".mkv", ".mov"
    ]

    private static let positiveMediaPathSegments: [String] = [
        "/watch", "/video/", "/videos/", "/play", "/player", "/live/", "/stream",
        "/movie", "/anime", "/bangumi", "/episode", "/podcast", "/lecture/",
        "/lesson/", "/course/", "/music", "/track/", "/album/", "/audio/",
        "/vod/", "/mv/", "/zvideo/"
    ]

    private static let positiveMediaHostLabels: Set<String> = [
        "music", "video", "videos", "tv", "live", "fm", "radio", "podcast",
        "vod", "play", "movie", "media", "stream", "course",
        "emby", "jellyfin", "plex", "navidrome", "subsonic"
    ]

    private static let positiveMediaTitleKeywords: [String] = [
        "lecture", "episode", "season", "podcast", "livestream",
        "official video", "music video", "soundtrack", "audiobook", "radio",
        "播放", "直播", "视频", "电影", "播客", "有声书",
        ".mp4", ".mkv", ".mp3", ".flac"
    ]

    /// 正向网页媒体信号门禁：排除普通论坛/博客/官网/文档页面被误认为正在播放
    public static func hasPositiveWebMediaSignal(urlString: String, tabTitle: String) -> Bool {
        let trimmedTitle = tabTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["▶ ", "▶︎ ", "🔊 "].contains(where: { trimmedTitle.hasPrefix($0) }) {
            return true
        }
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let rawHost = url.host?.lowercased(), !rawHost.isEmpty else {
            return false
        }
        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        let path = url.path.lowercased()

        if positiveMediaFileExtensions.contains(where: { path.hasSuffix($0) || path.contains($0 + "?") }) {
            return true
        }
        if positiveMediaPathSegments.contains(where: { path.contains($0) }) {
            return true
        }
        let hostLabels = host.split(separator: ".").map(String.init)
        if hostLabels.contains(where: { positiveMediaHostLabels.contains($0) }) {
            let isAuthOrAdmin = path.contains("login") || path.contains("auth") || path.contains("admin") || path.contains("settings")
            if !isAuthOrAdmin {
                return true
            }
        }
        return false
    }

    /// 浏览器窗口标题兜底的正向媒体关键词门禁（无 AppleScript 浏览器专用）
    public static func hasPositiveMediaWindowTitleSignal(_ rawTitle: String) -> Bool {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if ["▶ ", "▶︎ ", "🔊 "].contains(where: { trimmed.hasPrefix($0) }) {
            return true
        }
        let lower = trimmed.lowercased()
        if positiveMediaTitleKeywords.contains(where: { lower.contains($0) }) {
            return true
        }
        if lower.range(of: #"第\s*\d+\s*[讲集期章]"#, options: .regularExpression) != nil {
            return true
        }
        return false
    }

    public static func parse(
        urlString: String,
        tabTitle: String,
        browserBundleID: String = "",
        isBrowserAudible: Bool = false,
        sampleDate: Date = Date()
    ) -> OmniNowPlayingSnapshot? {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased() else {
            return nil
        }
        let path = url.path.lowercased()
        let rawTitle = OmniDesktopPlayerTitleParser.stripLeadingPlaybackMarker(tabTitle)
        guard !rawTitle.isEmpty else { return nil }

        for rule in rules {
            guard rule.hostKeywords.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else {
                continue
            }
            if rule.requiresAudibleContext && !isBrowserAudible {
                continue
            }
            if !rule.requiredPathPrefixes.isEmpty {
                let isShortYouTube = (rule.platform == "YouTube" && host == "youtu.be")
                if !isShortYouTube {
                    let matchesPath = rule.requiredPathPrefixes.contains { path.hasPrefix($0) }
                    if !matchesPath { continue }
                }
            }
            if !rule.requiredPathSubstrings.isEmpty {
                let matchesSub = rule.requiredPathSubstrings.contains { path.contains($0) }
                if !matchesSub { continue }
            }
            if rule.requiredPathPrefixes.isEmpty
                && rule.requiredPathSubstrings.isEmpty
                && ["Twitch", "Vimeo", "Xigua", "Huya Live", "Douyu Live", "CCTV", "SoundCloud", "Bilibili Live"].contains(rule.platform) {
                if path.isEmpty || path == "/" {
                    continue
                }
            }

            if let snap = buildSnapshot(
                rawTitle: rawTitle,
                rule: rule,
                browserBundleID: browserBundleID,
                requireSuffixMatch: false,
                sampleDate: sampleDate
            ) {
                return snap
            }
        }
        return nil
    }

    public struct BatchMatchResult: Sendable, Equatable {
        public let snapshot: OmniNowPlayingSnapshot
        public let isGenericFallback: Bool

        public init(snapshot: OmniNowPlayingSnapshot, isGenericFallback: Bool) {
            self.snapshot = snapshot
            self.isGenericFallback = isGenericFallback
        }
    }

    /// 批量解析浏览器标签页：优先匹配 Safari 真实发声 `WebContent PID`，其次区分专职媒体站点与仅在发声时匹配的混合站点
    public static func parseBrowserTabsBatch(
        _ rawOutput: String,
        browserBundleID: String = "",
        browserDisplayName: String? = nil,
        audibleWebContentPIDs: Set<pid_t> = [],
        allowGenericActiveTabFallback: Bool = false,
        isBrowserAudible: Bool = false,
        sampleDate: Date = Date()
    ) -> OmniNowPlayingSnapshot? {
        parseBrowserTabsBatchDetailed(
            rawOutput,
            browserBundleID: browserBundleID,
            browserDisplayName: browserDisplayName,
            audibleWebContentPIDs: audibleWebContentPIDs,
            allowGenericActiveTabFallback: allowGenericActiveTabFallback,
            isBrowserAudible: isBrowserAudible,
            sampleDate: sampleDate
        )?.snapshot
    }

    static func parseBrowserTabsBatchDetailed(
        _ rawOutput: String,
        browserBundleID: String = "",
        browserDisplayName: String? = nil,
        audibleWebContentPIDs: Set<pid_t> = [],
        allowGenericActiveTabFallback: Bool = false,
        isBrowserAudible: Bool = false,
        sampleDate: Date = Date()
    ) -> BatchMatchResult? {
        struct ParsedCandidate {
            let rank: Int
            let tabPID: pid_t
            let urlString: String
            let title: String
        }

        let lines = rawOutput.components(separatedBy: .newlines)
        var candidates: [ParsedCandidate] = []
        candidates.reserveCapacity(lines.count)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.components(separatedBy: batchFieldSeparator)
            guard parts.count >= 3 else { continue }

            let rank = Int(parts[0].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 2
            let tabPID: pid_t
            let urlStr: String
            let titleStr: String
            if parts.count >= 4,
               let parsedPID = pid_t(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) {
                tabPID = parsedPID
                urlStr = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
                titleStr = parts.dropFirst(3).joined(separator: batchFieldSeparator)
            } else {
                tabPID = 0
                urlStr = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                titleStr = parts.dropFirst(2).joined(separator: batchFieldSeparator)
            }
            candidates.append(ParsedCandidate(rank: rank, tabPID: tabPID, urlString: urlStr, title: titleStr))
        }

        candidates.sort { $0.rank < $1.rank }
        let effectiveAudible = isBrowserAudible || allowGenericActiveTabFallback || !audibleWebContentPIDs.isEmpty

        // 1. 若 Safari/WebKit 给出了真实发声的 WebContent PID，仅检查匹配该 PID 的标签页，未命中时直接返回 nil
        if !audibleWebContentPIDs.isEmpty {
            for item in candidates where item.tabPID > 0 && audibleWebContentPIDs.contains(item.tabPID) {
                if let ruleMatched = parse(
                    urlString: item.urlString,
                    tabTitle: item.title,
                    browserBundleID: browserBundleID,
                    isBrowserAudible: true,
                    sampleDate: sampleDate
                ) {
                    return BatchMatchResult(snapshot: ruleMatched, isGenericFallback: false)
                }
                if let generic = parseGenericWebTab(
                    urlString: item.urlString,
                    tabTitle: item.title,
                    browserBundleID: browserBundleID,
                    browserDisplayName: browserDisplayName,
                    sampleDate: sampleDate
                ) {
                    return BatchMatchResult(snapshot: generic, isGenericFallback: true)
                }
            }
            return nil
        }

        // 2. 优先匹配当前激活标签页（rank <= 1）的站点规则
        for item in candidates where item.rank <= 1 {
            if let snapshot = parse(
                urlString: item.urlString,
                tabTitle: item.title,
                browserBundleID: browserBundleID,
                isBrowserAudible: effectiveAudible,
                sampleDate: sampleDate
            ) {
                return BatchMatchResult(snapshot: snapshot, isGenericFallback: false)
            }
        }

        // 3. 匹配后台标签页（rank >= 2）中的专职音视频媒体站点（requiresAudibleContext == false）
        for item in candidates where item.rank >= 2 {
            if let snapshot = parse(
                urlString: item.urlString,
                tabTitle: item.title,
                browserBundleID: browserBundleID,
                isBrowserAudible: false,
                sampleDate: sampleDate
            ) {
                return BatchMatchResult(snapshot: snapshot, isGenericFallback: false)
            }
        }

        // 4. 若 CoreAudio 证实该浏览器当前正在发声，通吃激活标签页（过滤明显非媒体日常站点）
        if allowGenericActiveTabFallback {
            for item in candidates where item.rank <= 1 {
                if let generic = parseGenericWebTab(
                    urlString: item.urlString,
                    tabTitle: item.title,
                    browserBundleID: browserBundleID,
                    browserDisplayName: browserDisplayName,
                    sampleDate: sampleDate
                ) {
                    return BatchMatchResult(snapshot: generic, isGenericFallback: true)
                }
            }
        }

        // 5. 最后在确认浏览器发声时，匹配后台标签页中的混合内容站点规则
        if effectiveAudible {
            for item in candidates where item.rank >= 2 {
                if let snapshot = parse(
                    urlString: item.urlString,
                    tabTitle: item.title,
                    browserBundleID: browserBundleID,
                    isBrowserAudible: true,
                    sampleDate: sampleDate
                ) {
                    return BatchMatchResult(snapshot: snapshot, isGenericFallback: false)
                }
            }
        }
        return nil
    }

    /// 通用网页标签页提取（过滤浏览器内置页面、空白页与日常办公/搜索/开发网站，以站点域名或浏览器名作为来源名称）
    public static func parseGenericWebTab(
        urlString: String,
        tabTitle: String,
        browserBundleID: String = "",
        browserDisplayName: String? = nil,
        allowNonMediaCheck: Bool = true,
        sampleDate: Date = Date()
    ) -> OmniNowPlayingSnapshot? {
        let cleanedTitle = OmniDesktopPlayerTitleParser.stripLeadingPlaybackMarker(tabTitle)
        guard !cleanedTitle.isEmpty,
              !genericBrowserWindowTitles.contains(cleanedTitle.lowercased()) else {
            return nil
        }
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              !ignoredURLSchemes.contains(scheme) else {
            return nil
        }
        if allowNonMediaCheck && isLikelyNonMediaWebPage(urlString: urlString, tabTitle: tabTitle) {
            return nil
        }
        guard hasPositiveWebMediaSignal(urlString: urlString, tabTitle: tabTitle) else {
            return nil
        }

        let sourceLabel: String = {
            if let rawHost = url.host?.lowercased(), !rawHost.isEmpty {
                return rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
            }
            return browserDisplayName ?? "Browser"
        }()

        return OmniNowPlayingSnapshot(
            isPlaying: true,
            title: cleanedTitle,
            artist: "",
            album: "",
            playerName: sourceLabel,
            durationSeconds: nil,
            positionSeconds: nil,
            artworkData: nil,
            sourceBundleID: browserBundleID.isEmpty ? nil : browserBundleID,
            sampleDate: sampleDate
        )
    }

    /// 通过屏幕窗口标题识别网页媒体；当 `allowGenericFallback == true`（证实该浏览器正在出声）时可通吃任意未知网页标题
    public static func parseBrowserWindowTitle(
        windowTitle: String,
        browserBundleID: String = "",
        browserDisplayName: String? = nil,
        allowGenericFallback: Bool = false,
        sampleDate: Date = Date()
    ) -> OmniNowPlayingSnapshot? {
        var cleaned = OmniDesktopPlayerTitleParser.stripLeadingPlaybackMarker(windowTitle)
        for suffix in browserWindowSuffixes.sorted(by: { $0.count > $1.count }) where cleaned.hasSuffix(suffix) {
            cleaned = String(cleaned.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        guard !cleaned.isEmpty,
              !genericBrowserWindowTitles.contains(cleaned.lowercased()) else {
            return nil
        }

        for rule in rules {
            if let snap = buildSnapshot(
                rawTitle: cleaned,
                rule: rule,
                browserBundleID: browserBundleID,
                requireSuffixMatch: true,
                sampleDate: sampleDate
            ) {
                return snap
            }
        }

        if allowGenericFallback, cleaned.count >= 2 {
            let lowerCleaned = cleaned.lowercased()
            if nonMediaWindowTitleKeywords.contains(where: { lowerCleaned.contains($0) }) {
                return nil
            }
            guard hasPositiveMediaWindowTitleSignal(windowTitle) else {
                return nil
            }
            return OmniNowPlayingSnapshot(
                isPlaying: true,
                title: cleaned,
                artist: "",
                album: "",
                playerName: browserDisplayName ?? "Browser",
                durationSeconds: nil,
                positionSeconds: nil,
                artworkData: nil,
                sourceBundleID: browserBundleID.isEmpty ? nil : browserBundleID,
                sampleDate: sampleDate
            )
        }
        return nil
    }

    private static func buildSnapshot(
        rawTitle: String,
        rule: Rule,
        browserBundleID: String,
        requireSuffixMatch: Bool,
        sampleDate: Date
    ) -> OmniNowPlayingSnapshot? {
        var title = rawTitle
        var matchedSuffix = false
        for suffix in rule.stripSuffixes.sorted(by: { $0.count > $1.count }) where title.hasSuffix(suffix) {
            title = String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            matchedSuffix = true
            break
        }
        if requireSuffixMatch && !matchedSuffix {
            return nil
        }
        guard !title.isEmpty else { return nil }
        let lowerTitle = title.lowercased()
        if lowerTitle == rule.platform.lowercased() || rule.genericTitles.contains(lowerTitle) {
            return nil
        }

        let finalTitle: String
        let artist: String
        if rule.splitsArtist {
            let split = OmniDesktopPlayerTitleParser.splitTitleAndArtist(title)
            finalTitle = split.title
            artist = split.artist
        } else {
            finalTitle = title
            artist = ""
        }
        guard !finalTitle.isEmpty else { return nil }

        return OmniNowPlayingSnapshot(
            isPlaying: true,
            title: finalTitle,
            artist: artist,
            album: "",
            playerName: rule.platform,
            durationSeconds: nil,
            positionSeconds: nil,
            artworkData: nil,
            sourceBundleID: browserBundleID.isEmpty ? nil : browserBundleID,
            sampleDate: sampleDate
        )
    }
}

/// 媒体控制与多源正在播放采集器：基于 CoreAudio HAL 公开发声探测 + 浏览器前后台扫描 + 桌面影音标题兜底
public actor OmniNowPlayingProvider {
    private static let maxArtworkBytes = 2 * 1024 * 1024
    private static let automationCooldownSeconds: TimeInterval = 60.0
    private var cachedArtworkKey: String?
    private var cachedArtworkData: Data?
    private var automationDeniedUntilByBundleID: [String: Date] = [:]

    public init() {}

    /// 发送原生 macOS HID 媒体按键（无须自动化 TCC，兼容 Safari/Chrome/Bilibili 等网页媒体；实际投递可靠性取决于系统辅助功能权限）
    @MainActor
    public static func sendMediaCommand(_ command: OmniMediaControlCommand) {
        #if canImport(AppKit)
        let keyCode: Int32 = {
            switch command {
            case .playPause: return 16 // NX_KEYTYPE_PLAY
            case .next: return 17      // NX_KEYTYPE_NEXT
            case .previous: return 18  // NX_KEYTYPE_PREVIOUS
            }
        }()
        for isKeyDown in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: isKeyDown ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (isKeyDown ? 0xa00 : 0xb00))
            if let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ), let cgEvent = event.cgEvent {
                cgEvent.post(tap: .cghidEventTap)
            }
        }
        #endif
    }

    /// 优先通过 Apple Music / Spotify 原生 AppleScript 控制播放与切歌；其余播放器或网页媒体回退 HID 媒体键
    public func controlPlayback(
        _ command: OmniMediaControlCommand,
        preferredPlayer: String?,
        allowAutomation: Bool
    ) async -> Bool {
        #if canImport(AppKit)
        let targetBundle = await resolveActiveMediaPlayerBundle(preferredPlayer: preferredPlayer)
        if allowAutomation, let targetBundle, !isInAutomationCooldown(bundleID: targetBundle) {
            let verb: String = {
                switch command {
                case .previous: return "previous track"
                case .playPause: return "playpause"
                case .next: return "next track"
                }
            }()
            let appName = (targetBundle == "com.spotify.client") ? "Spotify" : "Music"
            let script = """
            tell application "\(appName)"
                \(verb)
            end tell
            """
            let res = await runOsascriptWithStatus(script)
            recordAutomationErrorIfNeeded(res.errorOutput, bundleID: targetBundle)
            if res.exitCode == 0 {
                return true
            }
        }
        await MainActor.run {
            Self.sendMediaCommand(command)
        }
        #if canImport(ApplicationServices)
        return AXIsProcessTrusted()
        #else
        return false
        #endif
        #else
        return false
        #endif
    }

    /// 拖动调整当前播放器进度（秒）
    public func seek(
        toSeconds seconds: Double,
        preferredPlayer: String?,
        allowAutomation: Bool
    ) async -> Bool {
        guard allowAutomation, seconds.isFinite else { return false }
        #if canImport(AppKit)
        guard let targetBundle = await resolveActiveMediaPlayerBundle(preferredPlayer: preferredPlayer),
              !isInAutomationCooldown(bundleID: targetBundle) else {
            return false
        }
        let appName = (targetBundle == "com.spotify.client") ? "Spotify" : "Music"
        let clamped = max(0.0, seconds)
        let script = String(format: """
        tell application "%@"
            set player position to %.2f
        end tell
        """, appName, clamped)
        let res = await runOsascriptWithStatus(script)
        recordAutomationErrorIfNeeded(res.errorOutput, bundleID: targetBundle)
        return res.exitCode == 0
        #else
        return false
        #endif
    }

    /// 打开或激活正在使用的播放器或浏览器（优先激活来源应用 BundleID）
    @MainActor
    public static func openActivePlayerApp(preferredPlayer: String?, sourceBundleID: String? = nil) {
        #if canImport(AppKit)
        let targetBundle: String = {
            if let sourceBundleID, !sourceBundleID.isEmpty {
                return sourceBundleID
            }
            return (preferredPlayer == "Spotify") ? "com.spotify.client" : "com.apple.Music"
        }()
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetBundle) {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: cfg)
        }
        #endif
    }

    /// 仅在用户显式启用 `readsRunningMediaTrackInfo` 时采集活跃影音内容（绝不冷启动任何未运行应用）
    public func queryRunningTrackIfAuthorized(allowQuery: Bool) async -> OmniNowPlayingSnapshot {
        guard allowQuery else { return .empty }
        #if canImport(AppKit)
        let appContext = await MainActor.run {
            let apps = NSWorkspace.shared.runningApplications.compactMap { app -> OmniAudioProcessAttribution.RunningAppInfo? in
                guard let id = app.bundleIdentifier else { return nil }
                let name = app.localizedName ?? id
                return OmniAudioProcessAttribution.RunningAppInfo(bundleID: id, localizedName: name, pid: app.processIdentifier)
            }
            let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            return (apps: apps, frontmostBundleID: frontmost)
        }
        let runningApps = appContext.apps
        let frontmostBundle = appContext.frontmostBundleID
        let runningBundles = Set(runningApps.map(\.bundleID))
        var pausedFallback: OmniNowPlayingSnapshot? = nil

        // 1. 正在播放的 Apple Music / Spotify（最高优先级）
        if runningBundles.contains("com.apple.Music"),
           !isInAutomationCooldown(bundleID: "com.apple.Music") {
            let script = """
            tell application "Music"
                if player state is playing or player state is paused then
                    set durVal to 0
                    set posVal to 0
                    set albVal to ""
                    try
                        set durVal to duration of current track
                    end try
                    try
                        set posVal to player position
                    end try
                    try
                        set albVal to album of current track
                    end try
                    return (player state as string) & "||" & (name of current track) & "||" & (artist of current track) & "||" & albVal & "||" & (durVal as string) & "||" & (posVal as string)
                end if
            end tell
            """
            let res = await runOsascriptWithStatus(script)
            recordAutomationErrorIfNeeded(res.errorOutput, bundleID: "com.apple.Music")
            if res.exitCode == 0,
               var parsed = OmniNowPlayingParser.parseAppleScriptOutput(res.output, playerName: "Music") {
                parsed.artworkData = await resolveMusicArtworkData(trackKey: "Music::\(parsed.title)::\(parsed.album)")
                if parsed.isPlaying {
                    return parsed
                }
                pausedFallback = parsed
            }
        }
        if runningBundles.contains("com.spotify.client"),
           !isInAutomationCooldown(bundleID: "com.spotify.client") {
            let script = """
            tell application "Spotify"
                if player state is playing or player state is paused then
                    set durVal to 0
                    set posVal to 0
                    set albVal to ""
                    set artUrl to ""
                    try
                        set durVal to duration of current track
                    end try
                    try
                        set posVal to player position
                    end try
                    try
                        set albVal to album of current track
                    end try
                    try
                        set artUrl to artwork url of current track
                    end try
                    return (player state as string) & "||" & (name of current track) & "||" & (artist of current track) & "||" & albVal & "||" & (durVal as string) & "||" & (posVal as string) & "||" & artUrl
                end if
            end tell
            """
            let res = await runOsascriptWithStatus(script)
            recordAutomationErrorIfNeeded(res.errorOutput, bundleID: "com.spotify.client")
            if res.exitCode == 0,
               var parsed = OmniNowPlayingParser.parseAppleScriptOutput(res.output, playerName: "Spotify") {
                let parts = res.output.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "||")
                let artUrlString = parts.count >= 7 ? parts[6].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                parsed.artworkData = await resolveSpotifyArtworkData(
                    trackKey: "Spotify::\(parsed.title)::\(parsed.album)::\(artUrlString)",
                    urlString: artUrlString
                )
                if parsed.isPlaying {
                    return parsed
                }
                if pausedFallback == nil {
                    pausedFallback = parsed
                }
            }
        }

        // 2. 枚举 macOS 14.2+ CoreAudio 公开音频输出进程并归属到宿主 App
        let activeAudioProcesses = OmniSystemHardwareBridge.enumerateActiveAudioOutputProcesses()
        let audioResult = OmniAudioProcessAttribution.attribute(
            processes: activeAudioProcesses,
            runningApps: runningApps,
            parentPIDProvider: { OmniSystemHardwareBridge.parentProcessID(of: $0) }
        )
        let hasCoreAudioSupport: Bool = {
            if #available(macOS 14.2, *) { return true }
            return false
        }()
        let orderedWindows = collectOrderedStandardWindows()

        // 3. 优先检查 CoreAudio 证实正在发声的浏览器（前台浏览器优先，所有匹配均做 450ms 持续发声复核过滤短暂提示音）
        let audibleBrowsersOrdered = orderedBrowsers(
            runningBundles: runningBundles,
            frontmostBundle: frontmostBundle,
            audioResult: audioResult,
            audibleOnly: true
        )
        for browser in audibleBrowsersOrdered {
            if let match = await querySingleBrowserMedia(
                browser: browser,
                runningApps: runningApps,
                orderedWindows: orderedWindows,
                audioResult: audioResult,
                isAudible: true
            ) {
                let sustained = await confirmSustainedAudioOutput(
                    forBundleID: browser.bundleID,
                    runningApps: runningApps
                )
                guard sustained else { continue }
                return match.snapshot
            }
        }

        // 4. 检查 CoreAudio 证实正在发声的桌面播放器及任意发声桌面应用（如微信视频号 / 飞书 / Discord / Infuse）
        for host in audioResult.audibleHosts {
            if isSupportedBrowserBundle(host.bundleID) { continue }
            if host.bundleID.caseInsensitiveCompare("com.apple.Music") == .orderedSame
                || host.bundleID.caseInsensitiveCompare("com.spotify.client") == .orderedSame {
                continue
            }
            if OmniDesktopPlayerTitleParser.supportedApp(for: host.bundleID) != nil,
               let parsed = queryDesktopPlayers(
                    runningApps: runningApps,
                    orderedWindows: orderedWindows,
                    onlyBundleID: host.bundleID,
                    isAudible: true
               ) {
                return parsed
            }
            if let genericSnap = queryAnyAudibleDesktopApp(
                host: host,
                runningApps: runningApps,
                orderedWindows: orderedWindows
            ) {
                let sustained = await confirmSustainedAudioOutput(
                    forBundleID: host.bundleID,
                    runningApps: runningApps
                )
                guard sustained else { continue }
                return genericSnap
            }
        }

        // 5. 低耗电兜底：仅在缺少 CoreAudio HAL 支持的旧系统（< 14.2）降级扫描无声浏览与桌面播放器
        if !hasCoreAudioSupport {
            if let frontmostBundle {
                if let frontBrowser = browserDescriptor(for: frontmostBundle),
                   !audioResult.isAudible(bundleID: frontBrowser.bundleID),
                   let webFront = await querySingleBrowserMedia(
                        browser: frontBrowser,
                        runningApps: runningApps,
                        orderedWindows: orderedWindows,
                        audioResult: audioResult,
                        isAudible: false
                   ) {
                    return webFront.snapshot
                }
                if OmniDesktopPlayerTitleParser.supportedApp(for: frontmostBundle) != nil,
                   let desktopFront = queryDesktopPlayers(
                        runningApps: runningApps,
                        orderedWindows: orderedWindows,
                        onlyBundleID: frontmostBundle,
                        isAudible: true
                   ) {
                    return desktopFront
                }
            }

            let fallbackBrowsers = orderedBrowsers(
                runningBundles: runningBundles,
                frontmostBundle: frontmostBundle,
                audioResult: audioResult,
                audibleOnly: false
            )
            for browser in fallbackBrowsers where browser.bundleID.caseInsensitiveCompare(frontmostBundle ?? "") != .orderedSame {
                if let match = await querySingleBrowserMedia(
                    browser: browser,
                    runningApps: runningApps,
                    orderedWindows: orderedWindows,
                    audioResult: audioResult,
                    isAudible: false
                ) {
                    return match.snapshot
                }
            }

            if let bgDesktop = queryDesktopPlayers(
                runningApps: runningApps,
                orderedWindows: orderedWindows,
                onlyBundleID: nil,
                isAudible: true
            ) {
                return bgDesktop
            }
        }

        if let pausedFallback {
            return pausedFallback
        }
        #endif
        return .empty
    }

    #if canImport(AppKit)
    private struct BrowserDescriptor {
        let bundleID: String
        let appName: String
        let isSafari: Bool
        let supportsAppleScript: Bool
    }

    private static let supportedBrowsers: [BrowserDescriptor] = [
        BrowserDescriptor(bundleID: "com.google.Chrome", appName: "Google Chrome", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.google.Chrome.canary", appName: "Google Chrome Canary", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.google.Chrome.beta", appName: "Google Chrome Beta", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "company.thebrowser.Browser", appName: "Arc", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "company.thebrowser.dia", appName: "Dia", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "ai.perplexity.comet", appName: "Comet", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.microsoft.edgemac", appName: "Microsoft Edge", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.brave.Browser", appName: "Brave Browser", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.apple.Safari", appName: "Safari", isSafari: true, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.apple.SafariTechnologyPreview", appName: "Safari Technology Preview", isSafari: true, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.vivaldi.Vivaldi", appName: "Vivaldi", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.operasoftware.Opera", appName: "Opera", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.operasoftware.OperaGX", appName: "Opera GX", isSafari: false, supportsAppleScript: true),
        BrowserDescriptor(bundleID: "com.tencent.QQBrowser", appName: "QQBrowser", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "com.quark.browser", appName: "Quark", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "org.mozilla.firefox", appName: "Firefox", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "org.mozilla.firefoxdeveloperedition", appName: "Firefox Developer Edition", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "org.mozilla.nightly", appName: "Firefox Nightly", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "app.zen-browser.zen", appName: "Zen", isSafari: false, supportsAppleScript: false),
        BrowserDescriptor(bundleID: "com.kagi.kagimacOS", appName: "Orion", isSafari: false, supportsAppleScript: false)
    ]

    private func browserDescriptor(for bundleID: String) -> BrowserDescriptor? {
        Self.supportedBrowsers.first { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    private func isSupportedBrowserBundle(_ bundleID: String) -> Bool {
        browserDescriptor(for: bundleID) != nil
    }

    private func orderedBrowsers(
        runningBundles: Set<String>,
        frontmostBundle: String?,
        audioResult: OmniAudioProcessAttribution.Result,
        audibleOnly: Bool
    ) -> [BrowserDescriptor] {
        var matched = Self.supportedBrowsers.filter { browser in
            let isRunning = runningBundles.contains { $0.caseInsensitiveCompare(browser.bundleID) == .orderedSame }
            guard isRunning else { return false }
            return audibleOnly ? audioResult.isAudible(bundleID: browser.bundleID) : true
        }
        if let frontmostBundle {
            matched.sort { lhs, rhs in
                let lFront = lhs.bundleID.caseInsensitiveCompare(frontmostBundle) == .orderedSame
                let rFront = rhs.bundleID.caseInsensitiveCompare(frontmostBundle) == .orderedSame
                if lFront != rFront { return lFront }
                return false
            }
        }
        return matched
    }

    private func collectOrderedStandardWindows() -> [(pid: pid_t, title: String)] {
        let onScreen = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        let allWins = (CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []

        var seenKeys = Set<String>()
        var result: [(pid: pid_t, title: String)] = []

        func appendFrom(_ list: [[String: Any]]) {
            for win in list {
                let layer = (win[kCGWindowLayer as String] as? Int) ?? 0
                guard layer == 0,
                      let pid = win[kCGWindowOwnerPID as String] as? pid_t,
                      let rawTitle = win[kCGWindowName as String] as? String else {
                    continue
                }
                let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { continue }
                let dedupeKey = "\(pid)::\(title)"
                if seenKeys.insert(dedupeKey).inserted {
                    result.append((pid: pid, title: title))
                }
            }
        }

        appendFrom(onScreen)
        appendFrom(allWins)
        return result
    }

    private func queryDesktopPlayers(
        runningApps: [OmniAudioProcessAttribution.RunningAppInfo],
        orderedWindows: [(pid: pid_t, title: String)],
        onlyBundleID: String?,
        isAudible: Bool
    ) -> OmniNowPlayingSnapshot? {
        let candidates = runningApps.filter { app in
            if let onlyBundleID, app.bundleID.caseInsensitiveCompare(onlyBundleID) != .orderedSame {
                return false
            }
            return OmniDesktopPlayerTitleParser.supportedApp(for: app.bundleID) != nil
        }
        guard !candidates.isEmpty else { return nil }
        for candidate in candidates {
            for win in orderedWindows where win.pid == candidate.pid {
                if var parsed = OmniDesktopPlayerTitleParser.parse(windowTitle: win.title, bundleID: candidate.bundleID) {
                    parsed.isPlaying = isAudible
                    return parsed
                }
            }
        }
        return nil
    }

    private func queryAnyAudibleDesktopApp(
        host: OmniAudioProcessAttribution.AudibleHost,
        runningApps: [OmniAudioProcessAttribution.RunningAppInfo],
        orderedWindows: [(pid: pid_t, title: String)]
    ) -> OmniNowPlayingSnapshot? {
        let targetPIDs = Set(
            runningApps
                .filter { $0.bundleID.caseInsensitiveCompare(host.bundleID) == .orderedSame }
                .map(\.pid)
        )
        let candidateTitle = orderedWindows.first { win in
            targetPIDs.contains(win.pid)
                && win.title.caseInsensitiveCompare(host.localizedName) != .orderedSame
        }?.title

        let displayTitle = (candidateTitle?.isEmpty == false) ? candidateTitle! : host.localizedName
        return OmniNowPlayingSnapshot(
            isPlaying: true,
            title: displayTitle,
            artist: candidateTitle != nil ? host.localizedName : "",
            album: "",
            playerName: host.localizedName,
            durationSeconds: nil,
            positionSeconds: nil,
            artworkData: nil,
            sourceBundleID: host.bundleID,
            sampleDate: Date()
        )
    }

    private func confirmSustainedAudioOutput(
        forBundleID bundleID: String,
        runningApps: [OmniAudioProcessAttribution.RunningAppInfo]
    ) async -> Bool {
        try? await Task.sleep(nanoseconds: 450_000_000)
        let activeAudioProcesses = OmniSystemHardwareBridge.enumerateActiveAudioOutputProcesses()
        let recheck = OmniAudioProcessAttribution.attribute(
            processes: activeAudioProcesses,
            runningApps: runningApps,
            parentPIDProvider: { OmniSystemHardwareBridge.parentProcessID(of: $0) }
        )
        return recheck.isAudible(bundleID: bundleID)
    }

    private func querySingleBrowserMedia(
        browser: BrowserDescriptor,
        runningApps: [OmniAudioProcessAttribution.RunningAppInfo],
        orderedWindows: [(pid: pid_t, title: String)],
        audioResult: OmniAudioProcessAttribution.Result,
        isAudible: Bool
    ) async -> OmniWebMediaTabParser.BatchMatchResult? {
        if browser.supportsAppleScript && !isInAutomationCooldown(bundleID: browser.bundleID) {
            let script = buildBrowserBatchAppleScript(for: browser)
            let res = await runOsascriptWithStatus(script)
            recordAutomationErrorIfNeeded(res.errorOutput, bundleID: browser.bundleID)
            if res.exitCode == 0 {
                // AppleScript 已成功枚举全部分页；若无媒体标签页命中，直接返回 nil，绝不跌落窗口标题猜谜
                guard let result = OmniWebMediaTabParser.parseBrowserTabsBatchDetailed(
                    res.output,
                    browserBundleID: browser.bundleID,
                    browserDisplayName: browser.appName,
                    audibleWebContentPIDs: browser.isSafari ? audioResult.audibleWebContentPIDs : [],
                    allowGenericActiveTabFallback: isAudible,
                    isBrowserAudible: isAudible
                ) else {
                    return nil
                }
                var snap = result.snapshot
                snap.isPlaying = isAudible
                return OmniWebMediaTabParser.BatchMatchResult(
                    snapshot: snap,
                    isGenericFallback: result.isGenericFallback
                )
            }
        }

        let targetPIDs = Set(
            runningApps
                .filter { $0.bundleID.caseInsensitiveCompare(browser.bundleID) == .orderedSame }
                .map(\.pid)
        )
        guard !targetPIDs.isEmpty else { return nil }
        for win in orderedWindows where targetPIDs.contains(win.pid) {
            let strictMatched = OmniWebMediaTabParser.parseBrowserWindowTitle(
                windowTitle: win.title,
                browserBundleID: browser.bundleID,
                browserDisplayName: browser.appName,
                allowGenericFallback: false
            )
            if var parsed = strictMatched {
                parsed.isPlaying = isAudible
                return OmniWebMediaTabParser.BatchMatchResult(snapshot: parsed, isGenericFallback: false)
            }
            if isAudible,
               var genericParsed = OmniWebMediaTabParser.parseBrowserWindowTitle(
                    windowTitle: win.title,
                    browserBundleID: browser.bundleID,
                    browserDisplayName: browser.appName,
                    allowGenericFallback: true
               ) {
                genericParsed.isPlaying = true
                return OmniWebMediaTabParser.BatchMatchResult(snapshot: genericParsed, isGenericFallback: true)
            }
        }
        return nil
    }

    private func buildBrowserBatchAppleScript(for browser: BrowserDescriptor) -> String {
        let sep = OmniWebMediaTabParser.batchFieldSeparator
        if browser.isSafari {
            return """
            tell application "\(browser.appName)"
                if (count of windows) > 0 then
                    set outLines to ""
                    set tabCount to 0
                    set winList to every window
                    repeat with wIdx from 1 to count of winList
                        set wObj to item wIdx of winList
                        set curURL to ""
                        try
                            set cTab to current tab of wObj
                            set curURL to URL of cTab
                            set curTitle to name of cTab
                            set cPID to "0"
                            try
                                set cPID to (pid of cTab) as string
                            end try
                            if wIdx is 1 then
                                set outLines to outLines & "0\(sep)" & cPID & "\(sep)" & curURL & "\(sep)" & curTitle & linefeed
                            else
                                set outLines to outLines & "1\(sep)" & cPID & "\(sep)" & curURL & "\(sep)" & curTitle & linefeed
                            end if
                        end try
                        try
                            repeat with tObj in (tabs of wObj)
                                set tabCount to tabCount + 1
                                if tabCount > 40 then exit repeat
                                try
                                    set tURL to URL of tObj
                                    set tTitle to name of tObj
                                    set tPID to "0"
                                    try
                                        set tPID to (pid of tObj) as string
                                    end try
                                    if tURL is not curURL then
                                        set outLines to outLines & "2\(sep)" & tPID & "\(sep)" & tURL & "\(sep)" & tTitle & linefeed
                                    end if
                                end try
                            end repeat
                        end try
                        if tabCount > 40 then exit repeat
                    end repeat
                    return outLines
                end if
            end tell
            """
        }
        return """
        tell application "\(browser.appName)"
            if (count of windows) > 0 then
                set outLines to ""
                set tabCount to 0
                set winList to every window
                repeat with wIdx from 1 to count of winList
                    set wObj to item wIdx of winList
                    set actURL to ""
                    try
                        set aTab to active tab of wObj
                        set actURL to URL of aTab
                        set actTitle to title of aTab
                        if wIdx is 1 then
                            set outLines to outLines & "0\(sep)0\(sep)" & actURL & "\(sep)" & actTitle & linefeed
                        else
                            set outLines to outLines & "1\(sep)0\(sep)" & actURL & "\(sep)" & actTitle & linefeed
                        end if
                    end try
                    try
                        repeat with tObj in (tabs of wObj)
                            set tabCount to tabCount + 1
                            if tabCount > 40 then exit repeat
                            try
                                set tURL to URL of tObj
                                set tTitle to title of tObj
                                if tURL is not actURL then
                                    set outLines to outLines & "2\(sep)0\(sep)" & tURL & "\(sep)" & tTitle & linefeed
                                end if
                            end try
                        end repeat
                    end try
                    if tabCount > 40 then exit repeat
                end repeat
                return outLines
            end if
        end tell
        """
    }

    private func resolveActiveMediaPlayerBundle(preferredPlayer: String?) async -> String? {
        let running = await MainActor.run {
            Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        }
        if preferredPlayer == "Spotify", running.contains("com.spotify.client") {
            return "com.spotify.client"
        }
        if preferredPlayer == "Music", running.contains("com.apple.Music") {
            return "com.apple.Music"
        }
        if let preferredPlayer, !preferredPlayer.isEmpty,
           preferredPlayer != "Music", preferredPlayer != "Spotify" {
            return nil
        }
        if running.contains("com.apple.Music") {
            return "com.apple.Music"
        }
        if running.contains("com.spotify.client") {
            return "com.spotify.client"
        }
        return nil
    }

    private func isInAutomationCooldown(bundleID: String) -> Bool {
        guard let until = automationDeniedUntilByBundleID[bundleID] else { return false }
        if Date() < until {
            return true
        }
        automationDeniedUntilByBundleID.removeValue(forKey: bundleID)
        return false
    }

    private func recordAutomationErrorIfNeeded(_ errorOutput: String, bundleID: String) {
        let lower = errorOutput.lowercased()
        if lower.contains("-1743") || lower.contains("not authorized") || lower.contains("not authorised") {
            automationDeniedUntilByBundleID[bundleID] = Date().addingTimeInterval(Self.automationCooldownSeconds)
        }
    }

    private func resolveMusicArtworkData(trackKey: String) async -> Data? {
        if cachedArtworkKey == trackKey {
            return cachedArtworkData
        }
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("torus-music-art-\(UUID().uuidString).img")
        let escapedPath = tempURL.path.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Music"
            if (count of artworks of current track) > 0 then
                set rawArt to raw data of artwork 1 of current track
                set outFile to open for access (POSIX file "\(escapedPath)") with write permission
                set eof outFile to 0
                write rawArt to outFile
                close access outFile
                return "ok"
            end if
        end tell
        """
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let res = await runOsascriptWithStatus(script)
        recordAutomationErrorIfNeeded(res.errorOutput, bundleID: "com.apple.Music")
        var loaded: Data? = nil
        if res.exitCode == 0,
           let attrs = try? FileManager.default.attributesOfItem(atPath: tempURL.path),
           let size = attrs[.size] as? Int,
           size > 0,
           size <= Self.maxArtworkBytes,
           let data = try? Data(contentsOf: tempURL),
           NSImage(data: data) != nil {
            loaded = data
        }
        cachedArtworkKey = trackKey
        cachedArtworkData = loaded
        return loaded
    }

    private func resolveSpotifyArtworkData(trackKey: String, urlString: String) async -> Data? {
        if cachedArtworkKey == trackKey {
            return cachedArtworkData
        }
        var loaded: Data? = nil
        if let url = URL(string: urlString), url.scheme == "https" || url.scheme == "http" {
            var req = URLRequest(url: url)
            req.timeoutInterval = 2.5
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               http.statusCode == 200,
               data.count <= Self.maxArtworkBytes,
               NSImage(data: data) != nil {
                loaded = data
            }
        }
        cachedArtworkKey = trackKey
        cachedArtworkData = loaded
        return loaded
    }
    #endif

    private final class OsascriptCompletionBox: @unchecked Sendable {
        private let lock = NSLock()
        private var finished = false
        private let continuation: CheckedContinuation<(exitCode: Int32, output: String, errorOutput: String), Never>

        init(_ continuation: CheckedContinuation<(exitCode: Int32, output: String, errorOutput: String), Never>) {
            self.continuation = continuation
        }

        func finish(_ result: (exitCode: Int32, output: String, errorOutput: String)) {
            lock.lock()
            let shouldResume = !finished
            if shouldResume {
                finished = true
            }
            lock.unlock()
            if shouldResume {
                continuation.resume(returning: result)
            }
        }
    }

    private final class PipeDataBox: @unchecked Sendable {
        var outData = Data()
        var errData = Data()
    }

    private func runOsascriptWithStatus(
        _ script: String,
        timeoutSeconds: Double = 2.5
    ) async -> (exitCode: Int32, output: String, errorOutput: String) {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            let outHandle = outPipe.fileHandleForReading
            let errHandle = errPipe.fileHandleForReading
            let box = OsascriptCompletionBox(continuation)
            let dataBox = PipeDataBox()
            let exitSignal = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in exitSignal.signal() }

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try process.run()
                } catch {
                    box.finish((-1, "", error.localizedDescription))
                    return
                }

                // 先行在并发队列排空 stdout/stderr 管道，防止超过 64KB 发生写满死锁
                let readGroup = DispatchGroup()
                readGroup.enter()
                DispatchQueue.global(qos: .utility).async {
                    dataBox.outData = outHandle.readDataToEndOfFile()
                    readGroup.leave()
                }
                readGroup.enter()
                DispatchQueue.global(qos: .utility).async {
                    dataBox.errData = errHandle.readDataToEndOfFile()
                    readGroup.leave()
                }

                if exitSignal.wait(timeout: .now() + max(0.2, timeoutSeconds)) == .timedOut {
                    if process.isRunning {
                        process.terminate()
                    }
                    try? outHandle.close()
                    try? errHandle.close()
                    _ = readGroup.wait(timeout: .now() + 0.25)
                    box.finish((-1, "", "timeout"))
                    return
                }

                _ = readGroup.wait(timeout: .now() + 0.5)
                let output = String(data: dataBox.outData, encoding: .utf8) ?? ""
                let errOut = String(data: dataBox.errData, encoding: .utf8) ?? ""
                box.finish((process.terminationStatus, output, errOut))
            }
        }
    }
}
