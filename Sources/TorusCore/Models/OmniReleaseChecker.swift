import Foundation

/// 语义化版本号解析与比较器（兼容 "v1.0.0"、"1.2.3-beta.1"、"1.2.3+build.5"）
public struct OmniSemanticVersion: Sendable, Equatable, Comparable, Hashable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: [String]

    public init?(parsing raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        if let plusIdx = trimmed.firstIndex(of: "+") {
            trimmed = String(trimmed[..<plusIdx])
        }
        guard !trimmed.isEmpty else { return nil }

        let mainPart: String
        let prereleasePart: [String]
        if let dashIdx = trimmed.firstIndex(of: "-") {
            mainPart = String(trimmed[..<dashIdx])
            let rawPre = String(trimmed[trimmed.index(after: dashIdx)...])
            prereleasePart = rawPre.split(separator: ".").map(String.init)
        } else {
            mainPart = trimmed
            prereleasePart = []
        }

        let segments = mainPart.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count >= 2, segments.count <= 3,
              let major = Int(segments[0]), major >= 0,
              let minor = Int(segments[1]), minor >= 0 else {
            return nil
        }
        let patch: Int
        if segments.count == 3 {
            guard let parsedPatch = Int(segments[2]), parsedPatch >= 0 else {
                return nil
            }
            patch = parsedPatch
        } else {
            patch = 0
        }

        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prereleasePart
    }

    public init(major: Int, minor: Int, patch: Int, prerelease: [String] = []) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        self.prerelease = prerelease
    }

    public static func < (lhs: OmniSemanticVersion, rhs: OmniSemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        if lhs.prerelease.isEmpty && rhs.prerelease.isEmpty { return false }
        if lhs.prerelease.isEmpty { return false }
        if rhs.prerelease.isEmpty { return true }

        let count = max(lhs.prerelease.count, rhs.prerelease.count)
        for idx in 0..<count {
            if idx >= lhs.prerelease.count { return true }
            if idx >= rhs.prerelease.count { return false }
            let leftToken = lhs.prerelease[idx]
            let rightToken = rhs.prerelease[idx]
            if leftToken == rightToken { continue }
            switch (Int(leftToken), Int(rightToken)) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return leftToken < rightToken
            }
        }
        return false
    }
}

/// Release 下载线路选项（官方直连、Gitee 镜像与常用 GitHub 代理）
public enum OmniReleaseMirror: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case direct
    case gitee
    case ghProxy
    case ghFast

    public var id: String { rawValue }

    /// 仅对 GitHub 官方/资产下载链接转换线路；`.direct` 保持原样。
    public func transformedURL(_ rawURLString: String) -> String {
        let trimmed = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rawURLString }
        let isGitHubDownload = trimmed.hasPrefix("https://github.com/")
            || trimmed.hasPrefix("https://objects.githubusercontent.com/")
        guard isGitHubDownload else { return trimmed }

        switch self {
        case .direct:
            return trimmed
        case .gitee:
            if trimmed.hasPrefix("https://github.com/LunvexAI/Torus/") {
                return trimmed.replacingOccurrences(
                    of: "https://github.com/LunvexAI/Torus/",
                    with: "https://gitee.com/LunvexAI/Torus/"
                )
            }
            return trimmed
        case .ghProxy:
            return "https://gh-proxy.com/\(trimmed)"
        case .ghFast:
            return "https://ghfast.top/\(trimmed)"
        }
    }

    public func transformedURL(_ url: URL) -> URL {
        URL(string: transformedURL(url.absoluteString)) ?? url
    }
}

/// Sparkle Appcast 双源解析与 Ed25519 公钥格式校验器
public enum OmniAppcastFeedResolver: Sendable {
    public static let githubFeedURL = "https://github.com/LunvexAI/Torus/releases/latest/download/appcast.xml"
    public static let giteeFeedURL = "https://gitee.com/LunvexAI/Torus/releases/latest/download/appcast.xml"

    public static func feedURLString(for mirror: OmniReleaseMirror) -> String {
        switch mirror {
        case .direct:
            return githubFeedURL
        case .gitee:
            return giteeFeedURL
        case .ghProxy, .ghFast:
            return mirror.transformedURL(githubFeedURL)
        }
    }

    /// 校验 Info.plist 中的 `SUPublicEDKey` 是否为真实有效的 32 字节 Base64 Ed25519 公钥（拒绝空值与占位串）
    public static func isValidSparklePublicEDKey(_ rawKey: String?) -> Bool {
        guard let trimmed = rawKey?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.localizedCaseInsensitiveContains("EXAMPLE"),
              !trimmed.localizedCaseInsensitiveContains("PLACEHOLDER"),
              let decoded = Data(base64Encoded: trimmed) else {
            return false
        }
        return decoded.count == 32
    }
}

/// 版本更新检查状态
public enum OmniUpdateCheckState: Sendable, Equatable {
    case idle
    case checking
    case upToDate(currentVersion: String)
    case updateAvailable(latestVersion: String, releaseURL: URL, dmgDownloadURL: URL?, releaseNotes: String?)
    case noReleaseYet
    case failed(message: String)
}

/// GitHub Releases API 响应纯解析器（不执行网络 I/O，便于离线单元测试）
public enum OmniReleaseCheckEvaluator {
    private struct GitHubReleasePayload: Decodable {
        struct Asset: Decodable {
            let name: String?
            let browserDownloadURL: String?

            private enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String?
        let htmlURL: String?
        let body: String?
        let assets: [Asset]?

        private enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case body
            case assets
        }
    }

    public static func evaluate(
        currentVersion: String,
        statusCode: Int,
        data: Data?
    ) -> OmniUpdateCheckState {
        if statusCode == 404 {
            return .noReleaseYet
        }
        guard (200...299).contains(statusCode) else {
            return .failed(message: "HTTP \(statusCode)")
        }
        guard let data,
              let payload = try? JSONDecoder().decode(GitHubReleasePayload.self, from: data),
              let rawTag = payload.tagName,
              let remoteVersion = OmniSemanticVersion(parsing: rawTag),
              let localVersion = OmniSemanticVersion(parsing: currentVersion),
              let htmlURLString = payload.htmlURL,
              let releaseURL = URL(string: htmlURLString) else {
            return .failed(message: "Invalid release metadata")
        }

        guard remoteVersion > localVersion else {
            return .upToDate(currentVersion: currentVersion)
        }

        let normalizedLatest = rawTag.hasPrefix("v") || rawTag.hasPrefix("V")
            ? String(rawTag.dropFirst())
            : rawTag
        let dmgURL = payload.assets?
            .first(where: {
                let lowerName = ($0.name ?? "").lowercased()
                let lowerURL = ($0.browserDownloadURL ?? "").lowercased()
                return lowerName.hasSuffix(".dmg") || lowerURL.hasSuffix(".dmg")
            })
            .flatMap { $0.browserDownloadURL }
            .flatMap { URL(string: $0) }
        let notes = payload.body?.trimmingCharacters(in: .whitespacesAndNewlines)

        return .updateAvailable(
            latestVersion: normalizedLatest,
            releaseURL: releaseURL,
            dmgDownloadURL: dmgURL,
            releaseNotes: (notes?.isEmpty == false) ? notes : nil
        )
    }
}
