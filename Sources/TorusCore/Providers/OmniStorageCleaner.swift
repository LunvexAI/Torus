import Foundation

/// 存储安全清理分类
public enum OmniStorageCleanupCategory: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case xcodeDerivedData
    case xcodeArchives
    case xcodeDeviceSupport
    case homebrewCache
    case swiftPMCache
    case npmCache
    case pipCache
    case userLogs
    case downloadsLargeFiles

    public var id: String { rawValue }
}

/// 待清理缓存或大文件条目
public struct OmniStorageCleanupEntry: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let category: OmniStorageCleanupCategory
    public let name: String
    public let path: String
    public let byteSize: UInt64
    public let modifiedAt: Date?

    public init(
        category: OmniStorageCleanupCategory,
        name: String,
        path: String,
        byteSize: UInt64,
        modifiedAt: Date? = nil
    ) {
        self.id = path
        self.category = category
        self.name = name
        self.path = path
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
    }
}

/// 安全移入废纸篓结果报告（绝不执行不可逆直接删除）
public struct OmniStorageTrashReport: Sendable, Equatable {
    public let trashedCount: Int
    public let freedBytes: UInt64
    public let failures: [(path: String, reason: String)]

    public init(trashedCount: Int, freedBytes: UInt64, failures: [(path: String, reason: String)]) {
        self.trashedCount = trashedCount
        self.freedBytes = freedBytes
        self.failures = failures
    }

    public static func == (lhs: OmniStorageTrashReport, rhs: OmniStorageTrashReport) -> Bool {
        lhs.trashedCount == rhs.trashedCount
            && lhs.freedBytes == rhs.freedBytes
            && lhs.failures.count == rhs.failures.count
    }
}

/// 开发缓存与下载大文件异步安全扫描器（所有删除默认调用 `FileManager.trashItem`）
public enum OmniStorageCleaner: Sendable {
    public static let defaultLargeDownloadThresholdBytes: UInt64 = 50 * 1024 * 1024

    public static func rootURL(for category: OmniStorageCleanupCategory, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        let library = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        switch category {
        case .xcodeDerivedData:
            return library.appendingPathComponent("Developer/Xcode/DerivedData", isDirectory: true)
        case .xcodeArchives:
            return library.appendingPathComponent("Developer/Xcode/Archives", isDirectory: true)
        case .xcodeDeviceSupport:
            return library.appendingPathComponent("Developer/Xcode/iOS DeviceSupport", isDirectory: true)
        case .homebrewCache:
            return library.appendingPathComponent("Caches/Homebrew", isDirectory: true)
        case .swiftPMCache:
            return library.appendingPathComponent("Caches/org.swift.swiftpm", isDirectory: true)
        case .npmCache:
            return homeDirectory.appendingPathComponent(".npm/_cacache", isDirectory: true)
        case .pipCache:
            return library.appendingPathComponent("Caches/pip", isDirectory: true)
        case .userLogs:
            return library.appendingPathComponent("Logs", isDirectory: true)
        case .downloadsLargeFiles:
            return homeDirectory.appendingPathComponent("Downloads", isDirectory: true)
        }
    }

    public static func scan(
        categories: [OmniStorageCleanupCategory] = OmniStorageCleanupCategory.allCases,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        largeDownloadMinBytes: UInt64 = defaultLargeDownloadThresholdBytes
    ) -> [OmniStorageCleanupEntry] {
        let fm = FileManager.default
        var results: [OmniStorageCleanupEntry] = []

        for category in categories {
            if Task.isCancelled { break }
            let dir = rootURL(for: category, homeDirectory: homeDirectory)
            guard fm.fileExists(atPath: dir.path),
                  let children = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey, .isSymbolicLinkKey],
                    options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for child in children {
                if Task.isCancelled { break }
                let rv = try? child.resourceValues(forKeys: [.contentModificationDateKey, .isSymbolicLinkKey])
                if rv?.isSymbolicLink == true { continue }
                let size = OmniSystemMaintenanceProvider.itemAllocatedSize(url: child)
                if category == .downloadsLargeFiles {
                    guard size >= largeDownloadMinBytes else { continue }
                } else {
                    guard size > 0 else { continue }
                }
                results.append(
                    OmniStorageCleanupEntry(
                        category: category,
                        name: child.lastPathComponent,
                        path: child.path,
                        byteSize: size,
                        modifiedAt: rv?.contentModificationDate
                    )
                )
            }
        }

        return results.sorted { lhs, rhs in
            if lhs.byteSize != rhs.byteSize { return lhs.byteSize > rhs.byteSize }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    /// 安全将选中条目移至废纸篓，不直接永久删除磁盘文件
    public static func moveToTrash(_ entries: [OmniStorageCleanupEntry]) -> OmniStorageTrashReport {
        let fm = FileManager.default
        var count = 0
        var freed: UInt64 = 0
        var failures: [(path: String, reason: String)] = []

        for entry in entries {
            let url = URL(fileURLWithPath: entry.path)
            guard fm.fileExists(atPath: url.path) else {
                continue
            }
            do {
                try fm.trashItem(at: url, resultingItemURL: nil)
                count += 1
                freed &+= entry.byteSize
            } catch {
                failures.append((path: entry.path, reason: error.localizedDescription))
            }
        }
        return OmniStorageTrashReport(trashedCount: count, freedBytes: freed, failures: failures)
    }
}
