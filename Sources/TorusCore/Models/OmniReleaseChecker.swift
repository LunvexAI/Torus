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
    case updateAvailable(latestVersion: String, releaseURL: URL, dmgDownloadURL: URL?, sha256URL: URL?, releaseNotes: String?)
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
        let sha256URL = payload.assets?
            .first(where: {
                let lowerName = ($0.name ?? "").lowercased()
                let lowerURL = ($0.browserDownloadURL ?? "").lowercased()
                return lowerName.hasSuffix(".dmg.sha256")
                    || lowerURL.hasSuffix(".dmg.sha256")
                    || lowerName.hasSuffix(".sha256")
                    || lowerURL.hasSuffix(".sha256")
            })
            .flatMap { $0.browserDownloadURL }
            .flatMap { URL(string: $0) }
        let notes = payload.body?.trimmingCharacters(in: .whitespacesAndNewlines)

        return .updateAvailable(
            latestVersion: normalizedLatest,
            releaseURL: releaseURL,
            dmgDownloadURL: dmgURL,
            sha256URL: sha256URL,
            releaseNotes: (notes?.isEmpty == false) ? notes : nil
        )
    }
}

/// 下载安装包 SHA-256 校验解析器（兼容标准 `shasum -a 256` 单行/多行清单）
public enum OmniUpdateChecksumVerifier: Sendable {
    public static func parseExpectedSHA256(
        from text: String,
        expectedFileName: String? = nil
    ) -> String? {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let expectedFileName, !expectedFileName.isEmpty {
            let targetBase = URL(fileURLWithPath: expectedFileName).lastPathComponent.lowercased()
            for line in lines {
                if let digest = extractHex64(from: line),
                   line.lowercased().contains(targetBase) {
                    return digest
                }
            }
        }
        for line in lines {
            if let digest = extractHex64(from: line) {
                return digest
            }
        }
        return nil
    }

    public static func verify(actualHex: String, expectedHex: String) -> Bool {
        let a = actualHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let e = expectedHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard a.count == 64, e.count == 64 else { return false }
        return a == e
    }

    private static func extractHex64(from line: String) -> String? {
        let firstToken = line.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
        let lower = firstToken.lowercased()
        guard lower.count == 64, lower.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) }) else {
            return nil
        }
        return lower
    }
}

/// 自动检查更新调度与版本忽略决策策略（纯函数）
public enum OmniUpdateSchedulePolicy: Sendable {
    public static let defaultIntervalSeconds: TimeInterval = 86_400

    public static func shouldAutoCheck(
        now: Date,
        lastCheckDate: Date?,
        intervalSeconds: TimeInterval = defaultIntervalSeconds,
        autoCheckEnabled: Bool,
        isFullScreen: Bool
    ) -> Bool {
        guard autoCheckEnabled, !isFullScreen else { return false }
        guard let lastCheckDate else { return true }
        return now.timeIntervalSince(lastCheckDate) >= max(60, intervalSeconds)
    }

    public static func shouldNotify(latestVersion: String, skippedVersion: String?) -> Bool {
        guard let skippedVersion, !skippedVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return true
        }
        if let latestSemVer = OmniSemanticVersion(parsing: latestVersion),
           let skippedSemVer = OmniSemanticVersion(parsing: skippedVersion) {
            return latestSemVer > skippedSemVer
        }
        return normalize(latestVersion) != normalize(skippedVersion)
    }

    /// 判断发现新版本后是否应主动弹出更新提示窗（手动检查必弹；后台检查避开全屏、跳过版本与同版本重复打扰）
    public static func shouldPresentUpdatePrompt(
        latestVersion: String,
        skippedVersion: String?,
        lastPromptedVersion: String?,
        userInitiated: Bool,
        isFullScreen: Bool
    ) -> Bool {
        if userInitiated {
            return true
        }
        guard !isFullScreen else {
            return false
        }
        guard shouldNotify(latestVersion: latestVersion, skippedVersion: skippedVersion) else {
            return false
        }
        if let lastPromptedVersion,
           !shouldNotify(latestVersion: latestVersion, skippedVersion: lastPromptedVersion) {
            return false
        }
        return true
    }

    private static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        return s.lowercased()
    }
}

/// 应用内无缝升级安装脚本生成器：负责等待退出、挂载 DMG、校验 Bundle ID、安全替换、清理隔离、本机保权重签与重启
public enum OmniUpdateInstallScriptBuilder: Sendable {
    public static func buildScript(
        parentPID: Int32,
        dmgPath: String,
        targetAppPath: String,
        expectedBundleID: String = "com.torus.app",
        localSignIdentity: String? = nil
    ) -> String {
        let quotedDMG = shellQuoted(dmgPath)
        let quotedTarget = shellQuoted(targetAppPath)
        let quotedBundleID = shellQuoted(expectedBundleID)
        let quotedIdentity = shellQuoted(localSignIdentity ?? "")

        return """
        #!/bin/sh
        set -eu

        PARENT_PID=\(parentPID)
        DMG_PATH=\(quotedDMG)
        TARGET_APP=\(quotedTarget)
        EXPECTED_BUNDLE_ID=\(quotedBundleID)
        LOCAL_SIGN_IDENTITY=\(quotedIdentity)
        MOUNT_POINT=""

        cleanup() {
            if [ -n "$MOUNT_POINT" ] && [ -d "$MOUNT_POINT" ]; then
                /usr/bin/hdiutil detach "$MOUNT_POINT" -quiet || /usr/bin/hdiutil detach "$MOUNT_POINT" -force -quiet || true
            fi
        }
        trap cleanup EXIT

        ATTEMPTS=0
        while /bin/kill -0 "$PARENT_PID" 2>/dev/null; do
            ATTEMPTS=$((ATTEMPTS + 1))
            if [ "$ATTEMPTS" -ge 150 ]; then
                break
            fi
            /bin/sleep 0.1
        done

        ATTACH_OUTPUT="$(/usr/bin/hdiutil attach -nobrowse -readonly "$DMG_PATH")"
        MOUNT_POINT="$(printf '%s\\n' "$ATTACH_OUTPUT" | /usr/bin/awk -F'\\t' '/\\/Volumes\\// {print $NF; exit}')"
        [ -n "$MOUNT_POINT" ] && [ -d "$MOUNT_POINT" ]

        SOURCE_APP="$(/usr/bin/find "$MOUNT_POINT" -maxdepth 2 -name "*.app" -print | /usr/bin/head -n 1)"
        [ -n "$SOURCE_APP" ] && [ -d "$SOURCE_APP" ]

        ACTUAL_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$SOURCE_APP/Contents/Info.plist" 2>/dev/null || true)"
        [ "$ACTUAL_ID" = "$EXPECTED_BUNDLE_ID" ]

        STAGED_APP="${TARGET_APP}.new"
        BACKUP_APP="${TARGET_APP}.backup"
        /bin/rm -rf "$STAGED_APP" "$BACKUP_APP"
        /usr/bin/ditto "$SOURCE_APP" "$STAGED_APP"

        if [ -d "$TARGET_APP" ]; then
            /bin/mv "$TARGET_APP" "$BACKUP_APP"
        fi
        if /bin/mv "$STAGED_APP" "$TARGET_APP"; then
            /bin/rm -rf "$BACKUP_APP"
        else
            if [ -d "$BACKUP_APP" ] && [ ! -d "$TARGET_APP" ]; then
                /bin/mv "$BACKUP_APP" "$TARGET_APP" || true
            fi
            exit 1
        fi

        /usr/bin/xattr -cr "$TARGET_APP" || true

        if [ -n "$LOCAL_SIGN_IDENTITY" ] && /usr/bin/security find-identity -v -p codesigning 2>/dev/null | /usr/bin/grep -Fq "\\"$LOCAL_SIGN_IDENTITY\\""; then
            SPARKLE_DIR="$TARGET_APP/Contents/Frameworks/Sparkle.framework"
            if [ -d "$SPARKLE_DIR" ]; then
                /usr/bin/find "$SPARKLE_DIR" -type d \\( -name "*.xpc" -o -name "*.app" \\) | /usr/bin/sort -r | while IFS= read -r nested; do
                    [ -n "$nested" ] && /usr/bin/codesign --force --sign "$LOCAL_SIGN_IDENTITY" "$nested" || true
                done
                if [ -f "$SPARKLE_DIR/Versions/B/Autoupdate" ]; then
                    /usr/bin/codesign --force --sign "$LOCAL_SIGN_IDENTITY" "$SPARKLE_DIR/Versions/B/Autoupdate" || true
                fi
                /usr/bin/codesign --force --sign "$LOCAL_SIGN_IDENTITY" "$SPARKLE_DIR" || true
            fi
            HELPER_BIN="$TARGET_APP/Contents/Library/LaunchServices/TorusPowerHelper"
            if [ -f "$HELPER_BIN" ]; then
                /usr/bin/codesign --force --sign "$LOCAL_SIGN_IDENTITY" "$HELPER_BIN" || true
            fi
            /usr/bin/codesign --force --preserve-metadata=entitlements --sign "$LOCAL_SIGN_IDENTITY" "$TARGET_APP" || true
        fi

        cleanup
        MOUNT_POINT=""
        /bin/rm -f "$DMG_PATH" || true
        /usr/bin/open "$TARGET_APP"
        /bin/rm -f "$0" || true
        """
    }

    private static func shellQuoted(_ raw: String) -> String {
        let escaped = raw.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }
}
