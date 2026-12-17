import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(AppKit)
import AppKit
#endif

/// 应用隔离属性（`com.apple.quarantine`）解析结果
public struct OmniQuarantineInspection: Sendable, Equatable, Hashable {
    public let targetPath: String
    public let appName: String
    public let hasQuarantineAttribute: Bool
    public let rawValue: String?
    public let flagsHex: String?
    public let timestamp: Date?
    public let agentName: String?

    public init(
        targetPath: String,
        appName: String,
        hasQuarantineAttribute: Bool,
        rawValue: String? = nil,
        flagsHex: String? = nil,
        timestamp: Date? = nil,
        agentName: String? = nil
    ) {
        self.targetPath = targetPath
        self.appName = appName
        self.hasQuarantineAttribute = hasQuarantineAttribute
        self.rawValue = rawValue
        self.flagsHex = flagsHex
        self.timestamp = timestamp
        self.agentName = agentName
    }
}

/// 废纸篓清空结果
public struct OmniTrashEmptyResult: Sendable, Equatable {
    public let removedItemCount: Int
    public let freedBytes: UInt64
    public let failedItemCount: Int

    public init(removedItemCount: Int, freedBytes: UInt64, failedItemCount: Int) {
        self.removedItemCount = removedItemCount
        self.freedBytes = freedBytes
        self.failedItemCount = failedItemCount
    }
}

/// 系统维护状态快照
public struct OmniSystemMaintenanceState: Sendable, Equatable {
    public var isStageManagerEnabled: Bool
    public var showsHiddenFiles: Bool
    public var isDockAutoHideEnabled: Bool
    public var trashByteSize: UInt64

    public init(
        isStageManagerEnabled: Bool = false,
        showsHiddenFiles: Bool = false,
        isDockAutoHideEnabled: Bool = false,
        trashByteSize: UInt64 = 0
    ) {
        self.isStageManagerEnabled = isStageManagerEnabled
        self.showsHiddenFiles = showsHiddenFiles
        self.isDockAutoHideEnabled = isDockAutoHideEnabled
        self.trashByteSize = trashByteSize
    }
}

/// 系统维护快捷工具提供者（台前调度 / 隐藏文件 / Dock 自动隐藏 / 清空废纸篓 / 批量退出应用 / Quarantine 检查修复）
public enum OmniSystemMaintenanceProvider: Sendable {
    public static let quarantineAttributeName = "com.apple.quarantine"

    /// 解析 `com.apple.quarantine` 扩展属性格式（`flagsHex;timestampHex;agentName;uuid`）
    public static func parseQuarantineValue(
        _ rawValue: String,
        targetPath: String,
        appName: String
    ) -> OmniQuarantineInspection {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return OmniQuarantineInspection(targetPath: targetPath, appName: appName, hasQuarantineAttribute: false)
        }
        let parts = trimmed.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        let flagsHex = parts.count > 0 && !parts[0].isEmpty ? parts[0] : nil
        let date: Date? = {
            guard parts.count > 1, let epoch = UInt64(parts[1], radix: 16), epoch > 0 else { return nil }
            return Date(timeIntervalSince1970: TimeInterval(epoch))
        }()
        let agent = (parts.count > 2 && !parts[2].isEmpty) ? parts[2] : nil
        return OmniQuarantineInspection(
            targetPath: targetPath,
            appName: appName,
            hasQuarantineAttribute: true,
            rawValue: trimmed,
            flagsHex: flagsHex,
            timestamp: date,
            agentName: agent
        )
    }

    /// 过滤允许批量退出的普通前台应用（严格排除自身与系统关键应用）
    public static func filterQuitCandidateBundleIDs(
        candidates: [(bundleID: String, isRegularActivationPolicy: Bool)],
        selfBundleID: String?,
        additionalProtectedBundleIDs: Set<String> = []
    ) -> [String] {
        var protected: Set<String> = [
            "com.apple.finder",
            "com.apple.dock",
            "com.apple.systemuiserver",
            "com.apple.loginwindow",
            "com.torus.app"
        ]
        if let selfBundleID, !selfBundleID.isEmpty {
            protected.insert(selfBundleID.lowercased())
        }
        for id in additionalProtectedBundleIDs {
            protected.insert(id.lowercased())
        }
        var result: [String] = []
        var seen = Set<String>()
        for entry in candidates where entry.isRegularActivationPolicy {
            let lower = entry.bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !lower.isEmpty, !protected.contains(lower), seen.insert(lower).inserted else {
                continue
            }
            result.append(entry.bundleID)
        }
        return result
    }

    // MARK: - 实时状态读取

    public static func readCurrentState() -> OmniSystemMaintenanceState {
        OmniSystemMaintenanceState(
            isStageManagerEnabled: isStageManagerEnabled(),
            showsHiddenFiles: showsHiddenFiles(),
            isDockAutoHideEnabled: isDockAutoHideEnabled(),
            trashByteSize: calculateDirectorySize(at: trashDirectoryURL())
        )
    }

    public static func isStageManagerEnabled() -> Bool {
        UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "GloballyEnabled") ?? false
    }

    public static func showsHiddenFiles() -> Bool {
        let finderDefaults = UserDefaults(suiteName: "com.apple.finder")
        if let boolVal = finderDefaults?.object(forKey: "AppleShowAllFiles") as? Bool {
            return boolVal
        }
        if let strVal = finderDefaults?.string(forKey: "AppleShowAllFiles") {
            return ["true", "yes", "1"].contains(strVal.lowercased())
        }
        return false
    }

    public static func isDockAutoHideEnabled() -> Bool {
        UserDefaults(suiteName: "com.apple.dock")?.bool(forKey: "autohide") ?? false
    }

    // MARK: - 写入与执行

    @discardableResult
    public static func setStageManagerEnabled(_ enabled: Bool) -> Bool {
        let res = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/defaults",
            arguments: ["write", "com.apple.WindowManager", "GloballyEnabled", "-bool", enabled ? "true" : "false"],
            timeout: 3.0
        )
        return !res.timedOut && res.exitCode == 0
    }

    @discardableResult
    public static func setShowsHiddenFiles(_ enabled: Bool) -> Bool {
        let res = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/defaults",
            arguments: ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", enabled ? "true" : "false"],
            timeout: 3.0
        )
        guard !res.timedOut && res.exitCode == 0 else { return false }
        _ = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/killall",
            arguments: ["Finder"],
            timeout: 2.0
        )
        return true
    }

    @discardableResult
    public static func setDockAutoHideEnabled(_ enabled: Bool) -> Bool {
        let res = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/defaults",
            arguments: ["write", "com.apple.dock", "autohide", "-bool", enabled ? "true" : "false"],
            timeout: 3.0
        )
        guard !res.timedOut && res.exitCode == 0 else { return false }
        _ = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/killall",
            arguments: ["Dock"],
            timeout: 2.0
        )
        return true
    }

    public static func trashDirectoryURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
    }

    public static func emptyTrash(in directoryURL: URL? = nil) -> OmniTrashEmptyResult {
        let targetDir = directoryURL ?? trashDirectoryURL()
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: targetDir,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey],
            options: []
        ) else {
            return OmniTrashEmptyResult(removedItemCount: 0, freedBytes: 0, failedItemCount: 0)
        }
        var removed = 0
        var failed = 0
        var freed: UInt64 = 0
        for item in items {
            let itemSize = itemAllocatedSize(url: item)
            do {
                try fm.removeItem(at: item)
                removed += 1
                freed &+= itemSize
            } catch {
                failed += 1
            }
        }
        return OmniTrashEmptyResult(removedItemCount: removed, freedBytes: freed, failedItemCount: failed)
    }

    #if canImport(AppKit)
    @MainActor
    public static func quitAllRegularApps() -> Int {
        let running = NSWorkspace.shared.runningApplications
        let candidates = running.compactMap { app -> (bundleID: String, isRegularActivationPolicy: Bool)? in
            guard let bundleID = app.bundleIdentifier else { return nil }
            return (bundleID, app.activationPolicy == .regular)
        }
        let targetIDs = Set(
            filterQuitCandidateBundleIDs(
                candidates: candidates,
                selfBundleID: Bundle.main.bundleIdentifier
            ).map { $0.lowercased() }
        )
        var requested = 0
        for app in running {
            guard let bid = app.bundleIdentifier?.lowercased(), targetIDs.contains(bid) else { continue }
            if app.terminate() {
                requested += 1
            }
        }
        return requested
    }
    #endif

    // MARK: - com.apple.quarantine 读取与移除

    public static func inspectQuarantine(at url: URL) -> OmniQuarantineInspection {
        let appName = url.deletingPathExtension().lastPathComponent
        #if canImport(Darwin)
        let size = getxattr(url.path, quarantineAttributeName, nil, 0, 0, XATTR_NOFOLLOW)
        guard size > 0, size < 8192 else {
            return OmniQuarantineInspection(
                targetPath: url.path,
                appName: appName,
                hasQuarantineAttribute: false
            )
        }
        var buffer = [CChar](repeating: 0, count: size + 1)
        let readLen = getxattr(url.path, quarantineAttributeName, &buffer, size, 0, XATTR_NOFOLLOW)
        guard readLen > 0 else {
            return OmniQuarantineInspection(targetPath: url.path, appName: appName, hasQuarantineAttribute: false)
        }
        let bytes = buffer.prefix(readLen).map { UInt8(bitPattern: $0) }
        let raw = String(decoding: bytes, as: UTF8.self)
        return parseQuarantineValue(raw, targetPath: url.path, appName: appName)
        #else
        return OmniQuarantineInspection(targetPath: url.path, appName: appName, hasQuarantineAttribute: false)
        #endif
    }

    /// 显式由用户确认后，安全移除目标应用包（含内部非符号链接文件）的 `com.apple.quarantine` 扩展属性
    @discardableResult
    public static func removeQuarantineAttribute(at url: URL) -> Int {
        #if canImport(Darwin)
        var clearedCount = 0
        if removexattr(url.path, quarantineAttributeName, XATTR_NOFOLLOW) == 0 {
            clearedCount += 1
        }
        let fm = FileManager.default
        if let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) {
            for case let childURL as URL in enumerator {
                let isSymlink = (try? childURL.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
                if isSymlink {
                    enumerator.skipDescendants()
                    continue
                }
                if removexattr(childURL.path, quarantineAttributeName, XATTR_NOFOLLOW) == 0 {
                    clearedCount += 1
                }
            }
        }
        return clearedCount
        #else
        return 0
        #endif
    }

    // MARK: - 目录体积估算

    public static func calculateDirectorySize(at url: URL) -> UInt64 {
        itemAllocatedSize(url: url)
    }

    public static func itemAllocatedSize(url: URL) -> UInt64 {
        let fm = FileManager.default
        let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey])
        if vals?.isSymbolicLink == true {
            return 0
        }
        if vals?.isDirectory != true {
            return UInt64(max(0, vals?.totalFileAllocatedSize ?? vals?.fileSize ?? 0))
        }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return 0
        }
        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            let rv = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey, .isSymbolicLinkKey])
            if rv?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if rv?.isDirectory == true { continue }
            total &+= UInt64(max(0, rv?.totalFileAllocatedSize ?? rv?.fileSize ?? 0))
        }
        return total
    }
}
