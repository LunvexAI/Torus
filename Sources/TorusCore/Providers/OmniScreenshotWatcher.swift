import Foundation

/// 截屏文件名与扩展名过滤纯函数（支持中英文、繁简、日韩德西语 macOS 原生截屏前缀）
public enum OmniScreenshotFileFilter: Sendable {
    public static let supportedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "tiff", "tif", "webp"
    ]

    public static let knownPrefixes: [String] = [
        "screenshot",
        "screen shot",
        "截屏",
        "螢幕截圖",
        "スクリーンショット",
        "스크린샷",
        "bildschirmfoto",
        "captura de pantalla",
        "capture d’écran",
        "capture d'écran",
        "schermata"
    ]

    /// 判断文件名是否为 macOS 新生成的截屏文件（排除隐藏文件、临时 `.` 前缀与非图片扩展名）
    public static func isScreenshotCandidate(fileName: String) -> Bool {
        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix(".") else { return false }
        let url = URL(fileURLWithPath: trimmed)
        let ext = url.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else { return false }

        let stem = url.deletingPathExtension().lastPathComponent.lowercased()
        if knownPrefixes.contains(where: { stem.hasPrefix($0) }) {
            return true
        }
        return false
    }
}

/// 解析系统 `com.apple.screencapture` 当前截屏存储目录，缺省回落 `~/Desktop`
public enum OmniScreenshotDirectoryResolver: Sendable {
    public static func resolveDirectory(
        defaultsSuite: String = "com.apple.screencapture",
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        if let domain = UserDefaults(suiteName: defaultsSuite),
           let rawLocation = domain.string(forKey: "location")?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !rawLocation.isEmpty {
            let expanded = (rawLocation as NSString).expandingTildeInPath
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue {
                return URL(fileURLWithPath: expanded, isDirectory: true)
            }
        }
        return homeDirectory.appendingPathComponent("Desktop", isDirectory: true)
    }
}

/// 零轮询系统截屏目录监听器（基于内核 `DispatchSource.makeFileSystemObjectSource` `.write` 事件）
@MainActor
public final class OmniScreenshotWatcher {
    private var directoryFD: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var debounceTask: Task<Void, Never>?
    private var knownFileKeys: Set<String> = []
    private var watchedDirectoryURL: URL?

    public var isWatching: Bool { source != nil }
    public var onNewScreenshotCaptured: (@MainActor (URL) -> Void)?

    public init() {}

    public func start(directory: URL? = nil) {
        let targetDir = directory ?? OmniScreenshotDirectoryResolver.resolveDirectory()
        if isWatching && watchedDirectoryURL == targetDir {
            return
        }
        stop()

        self.watchedDirectoryURL = targetDir
        // 在后台 utility 队列执行目录读取与 open()，避免 ~/Desktop 触发 TCC 权限弹窗时阻塞主线程与启动流程
        let snapshotter: @Sendable (URL) -> Set<String> = { url in
            let fm = FileManager.default
            guard let items = try? fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else {
                return []
            }
            var keys = Set<String>()
            for item in items where OmniScreenshotFileFilter.isScreenshotCandidate(fileName: item.lastPathComponent) {
                let vals = try? item.resourceValues(forKeys: [.creationDateKey])
                let stamp = Int((vals?.creationDate?.timeIntervalSince1970 ?? 0))
                keys.insert("\(item.lastPathComponent)#\(stamp)")
            }
            return keys
        }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let fm = FileManager.default
            guard fm.fileExists(atPath: targetDir.path) else { return }
            let initialKeys = snapshotter(targetDir)
            let fd = open(targetDir.path, O_EVTONLY)
            guard fd >= 0 else { return }

            Task { @MainActor [weak self] in
                guard let self, self.watchedDirectoryURL == targetDir, self.source == nil else {
                    close(fd)
                    return
                }
                self.knownFileKeys = initialKeys
                let src = DispatchSource.makeFileSystemObjectSource(
                    fileDescriptor: fd,
                    eventMask: [.write, .rename, .extend],
                    queue: DispatchQueue.global(qos: .utility)
                )
                src.setEventHandler { [weak self] in
                    Task { @MainActor [weak self] in
                        self?.scheduleDirectoryScan()
                    }
                }
                src.setCancelHandler {
                    close(fd)
                }
                self.directoryFD = fd
                self.source = src
                src.resume()
            }
        }
    }

    public func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        if let src = source {
            source = nil
            src.cancel()
        } else if directoryFD >= 0 {
            close(directoryFD)
        }
        directoryFD = -1
        watchedDirectoryURL = nil
        knownFileKeys.removeAll()
    }

    private func scheduleDirectoryScan() {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled, let self, let dir = self.watchedDirectoryURL else { return }
            self.scanForNewScreenshots(in: dir)
        }
    }

    private func scanForNewScreenshots(in directory: URL) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else {
            return
        }

        let cutoff = Date().addingTimeInterval(-30)
        var discovered: [(URL, Date)] = []
        var updatedKnown = knownFileKeys

        for url in entries {
            guard OmniScreenshotFileFilter.isScreenshotCandidate(fileName: url.lastPathComponent) else {
                continue
            }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey, .fileSizeKey])
            guard values?.isRegularFile == true else { continue }
            let size = values?.fileSize ?? 0
            guard size > 64 else { continue }
            let key = "\(url.path)#\(values?.creationDate?.timeIntervalSince1970 ?? 0)"
            if !knownFileKeys.contains(key) {
                updatedKnown.insert(key)
                let timestamp = values?.creationDate ?? values?.contentModificationDate ?? Date.distantPast
                if timestamp >= cutoff {
                    discovered.append((url, timestamp))
                }
            }
        }

        knownFileKeys = updatedKnown
        discovered.sort { $0.1 < $1.1 }
        for (url, _) in discovered {
            onNewScreenshotCaptured?(url)
        }
    }

    private func snapshotCandidateKeys(in directory: URL) -> Set<String> {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else {
            return []
        }
        var keys = Set<String>()
        for url in entries where OmniScreenshotFileFilter.isScreenshotCandidate(fileName: url.lastPathComponent) {
            let values = try? url.resourceValues(forKeys: [.creationDateKey])
            keys.insert("\(url.path)#\(values?.creationDate?.timeIntervalSince1970 ?? 0)")
        }
        return keys
    }
}
