import Foundation
import CryptoKit
import TorusCore
#if canImport(AppKit)
import AppKit
#endif
#if canImport(Sparkle)
import Sparkle
#endif

/// 应用内可安装新版本元信息
public struct OmniAvailableUpdateInfo: Sendable, Equatable {
    public let latestVersion: String
    public let releaseURL: URL
    public let dmgDownloadURL: URL?
    public let sha256URL: URL?
    public let releaseNotes: String?

    public init(
        latestVersion: String,
        releaseURL: URL,
        dmgDownloadURL: URL?,
        sha256URL: URL?,
        releaseNotes: String?
    ) {
        self.latestVersion = latestVersion
        self.releaseURL = releaseURL
        self.dmgDownloadURL = dmgDownloadURL
        self.sha256URL = sha256URL
        self.releaseNotes = releaseNotes
    }
}

/// 应用内下载与覆盖安装进度状态
public enum OmniUpdateDownloadState: Sendable, Equatable {
    case idle
    case downloading(progress: Double, receivedBytes: Int64, totalBytes: Int64)
    case verifying
    case readyToInstall(localDMGPath: String, targetAppPath: String)
    case installing
    case failed(message: String)
}

/// Torus 版本检查与无缝更新控制器（支持后台每 24h 自动检查、SHA-256 校验、自动挂载覆盖及本机证书保权重签）。
@MainActor
public final class OmniUpdaterController: NSObject, ObservableObject {
    public static let shared = OmniUpdaterController()

    @Published public private(set) var currentVersion: String = "1.0.0"
    @Published public private(set) var buildNumber: String = "100"
    @Published public private(set) var updateCheckState: OmniUpdateCheckState = .idle
    @Published public private(set) var downloadState: OmniUpdateDownloadState = .idle
    @Published public private(set) var availableUpdate: OmniAvailableUpdateInfo?
    @Published public private(set) var lastAutoCheckDate: Date?
    @Published public private(set) var isSparkleConfigured: Bool = false
    @Published public private(set) var preferredMirror: OmniReleaseMirror = .direct

    private let releasePageURL = URL(string: "https://github.com/LunvexAI/Torus/releases/latest")!
    private let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/LunvexAI/Torus/releases/latest")!
    private let lastAutoCheckDefaultsKey = "com.torus.updater.lastAutoCheckTimestamp.v1"

    nonisolated private let mirrorLock = NSLock()
    nonisolated(unsafe) private var lockedPreferredMirror: OmniReleaseMirror = .direct

    #if canImport(Sparkle)
    private var sparkleController: SPUStandardUpdaterController?
    public var isSparkleEmbedded: Bool { true }
    #else
    public var isSparkleEmbedded: Bool { false }
    #endif

    private var hasDeferredFullScreenUpdateCheck: Bool = false
    private var pendingRelaunchInstallHandler: (() -> Void)?
    private var lastPromptedVersion: String?
    public var onNewUpdateAvailableForPrompt: (@MainActor (OmniAvailableUpdateInfo) -> Void)?
    nonisolated(unsafe) private var workspaceActivationObserver: NSObjectProtocol?

    private var autoCheckEnabled: Bool = true
    private var skippedVersion: String?
    private var schedulerTask: Task<Void, Never>?
    private var activeDownloadDelegate: OmniUpdateDownloadDelegate?
    private var activeDownloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?

    public var showsUpdateBanner: Bool {
        guard let availableUpdate else { return false }
        return OmniUpdateSchedulePolicy.shouldNotify(
            latestVersion: availableUpdate.latestVersion,
            skippedVersion: skippedVersion
        )
    }

    private override init() {
        super.init()
        loadVersionInfo()
        let savedTs = UserDefaults.standard.double(forKey: lastAutoCheckDefaultsKey)
        if savedTs > 0 {
            lastAutoCheckDate = Date(timeIntervalSince1970: savedTs)
        }
        configureSparkleIfKeysPresent()
        registerFullScreenExitObserver()
    }

    deinit {
        if let observer = workspaceActivationObserver {
            #if canImport(AppKit)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            #endif
        }
    }

    private func registerFullScreenExitObserver() {
        #if canImport(AppKit)
        workspaceActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.flushDeferredUpdateIfSafe()
            }
        }
        #endif
    }

    private func flushDeferredUpdateIfSafe() {
        guard hasDeferredFullScreenUpdateCheck || pendingRelaunchInstallHandler != nil else { return }
        guard !OmniFullScreenActivityDetector.isAnotherAppInFullScreen() else { return }

        if let relaunchHandler = pendingRelaunchInstallHandler {
            pendingRelaunchInstallHandler = nil
            hasDeferredFullScreenUpdateCheck = false
            relaunchHandler()
            return
        }

        hasDeferredFullScreenUpdateCheck = false
        #if canImport(Sparkle)
        if isSparkleConfigured {
            sparkleController?.updater.checkForUpdatesInBackground()
            return
        }
        #endif
        if autoCheckEnabled {
            performGitHubUpdateCheck(userInitiated: false)
        }
    }

    private func loadVersionInfo() {
        if let info = Bundle.main.infoDictionary {
            if let ver = info["CFBundleShortVersionString"] as? String {
                currentVersion = ver
            }
            if let build = info["CFBundleVersion"] as? String {
                buildNumber = build
            }
        }
    }

    private func configureSparkleIfKeysPresent() {
        #if canImport(Sparkle)
        let info = Bundle.main.infoDictionary
        let publicKey = info?["SUPublicEDKey"] as? String
        let feedURL = (info?["SUFeedURL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard OmniAppcastFeedResolver.isValidSparklePublicEDKey(publicKey),
              let feedURL,
              let parsedURL = URL(string: feedURL),
              parsedURL.scheme?.lowercased() == "https" else {
            isSparkleConfigured = false
            sparkleController = nil
            return
        }
        isSparkleConfigured = true
        sparkleController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        #else
        isSparkleConfigured = false
        #endif
    }

    public func syncPreferredMirror(_ mirror: OmniReleaseMirror) {
        preferredMirror = mirror
        mirrorLock.lock()
        lockedPreferredMirror = mirror
        mirrorLock.unlock()
    }

    public func syncPreferences(
        autoCheckEnabled: Bool,
        mirror: OmniReleaseMirror,
        skippedVersion: String?
    ) {
        self.autoCheckEnabled = autoCheckEnabled
        self.skippedVersion = skippedVersion
        syncPreferredMirror(mirror)
        restartSchedulerIfNeeded()
    }

    public func startAutomaticChecks(
        enabled: Bool,
        mirror: OmniReleaseMirror,
        skippedVersion: String?
    ) {
        syncPreferences(autoCheckEnabled: enabled, mirror: mirror, skippedVersion: skippedVersion)
    }

    private func restartSchedulerIfNeeded() {
        schedulerTask?.cancel()
        schedulerTask = nil
        guard autoCheckEnabled, !isSparkleConfigured else { return }

        schedulerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            while !Task.isCancelled {
                guard let self else { return }
                let now = Date()
                let isFullScreen = OmniFullScreenActivityDetector.isAnotherAppInFullScreen()
                if isFullScreen {
                    self.hasDeferredFullScreenUpdateCheck = true
                } else if OmniUpdateSchedulePolicy.shouldAutoCheck(
                    now: now,
                    lastCheckDate: self.lastAutoCheckDate,
                    autoCheckEnabled: self.autoCheckEnabled,
                    isFullScreen: false
                ) {
                    self.performGitHubUpdateCheck(userInitiated: false)
                }
                try? await Task.sleep(nanoseconds: 3_600_000_000_000)
            }
        }
    }

    /// 检查更新：已配置真实 EdDSA 公钥与 Appcast 时唤起 Sparkle 原生检查窗口，否则执行真实 GitHub Releases API 语义化版本比对。
    public func checkForUpdates(mirror: OmniReleaseMirror = .direct) {
        hasDeferredFullScreenUpdateCheck = false
        syncPreferredMirror(mirror)
        #if canImport(Sparkle)
        if isSparkleConfigured, let sparkleController {
            sparkleController.checkForUpdates(nil)
            return
        }
        #endif
        performGitHubUpdateCheck(userInitiated: true)
    }

    private func performGitHubUpdateCheck(userInitiated: Bool) {
        if case .checking = updateCheckState {
            return
        }
        if userInitiated {
            updateCheckState = .checking
        }
        let versionSnapshot = currentVersion
        let apiURL = latestReleaseAPIURL
        Task { [weak self] in
            var request = URLRequest(url: apiURL)
            request.httpMethod = "GET"
            request.timeoutInterval = 8
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("Torus/\(versionSnapshot)", forHTTPHeaderField: "User-Agent")

            let resultState: OmniUpdateCheckState
            do {
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 8
                config.timeoutIntervalForResource = 12
                let session = URLSession(configuration: config)
                let (data, response) = try await session.data(for: request)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
                resultState = OmniReleaseCheckEvaluator.evaluate(
                    currentVersion: versionSnapshot,
                    statusCode: statusCode,
                    data: data
                )
            } catch {
                resultState = .failed(message: error.localizedDescription)
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                let now = Date()
                if case .failed = resultState {
                    if userInitiated {
                        self.updateCheckState = resultState
                    }
                    return
                }
                self.lastAutoCheckDate = now
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: self.lastAutoCheckDefaultsKey)
                self.updateCheckState = resultState

                if case let .updateAvailable(latest, releaseURL, dmgURL, sha256URL, notes) = resultState {
                    let info = OmniAvailableUpdateInfo(
                        latestVersion: latest,
                        releaseURL: releaseURL,
                        dmgDownloadURL: dmgURL,
                        sha256URL: sha256URL,
                        releaseNotes: notes
                    )
                    self.availableUpdate = info
                    self.objectWillChange.send()
                    let isFullScreen = OmniFullScreenActivityDetector.isAnotherAppInFullScreen()
                    if !userInitiated && isFullScreen {
                        self.hasDeferredFullScreenUpdateCheck = true
                    }
                    if OmniUpdateSchedulePolicy.shouldPresentUpdatePrompt(
                        latestVersion: latest,
                        skippedVersion: self.skippedVersion,
                        lastPromptedVersion: self.lastPromptedVersion,
                        userInitiated: userInitiated,
                        isFullScreen: isFullScreen
                    ) {
                        self.lastPromptedVersion = latest
                        self.onNewUpdateAvailableForPrompt?(info)
                    }
                } else if case .upToDate = resultState {
                    self.availableUpdate = nil
                }
            }
        }
    }

    public func skipCurrentAvailableUpdate() -> String? {
        guard let version = availableUpdate?.latestVersion else { return nil }
        skippedVersion = version
        objectWillChange.send()
        return version
    }

    public func cancelInAppDownload() {
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadSession = nil
        activeDownloadDelegate = nil
        if case let .readyToInstall(localDMGPath, _) = downloadState {
            try? FileManager.default.removeItem(atPath: localDMGPath)
        }
        downloadState = .idle
    }

    public func startInAppDownloadAndInstall(mirror: OmniReleaseMirror) {
        guard let update = availableUpdate else { return }
        guard let dmgURL = update.dmgDownloadURL else {
            openDownload(url: update.releaseURL, mirror: .direct)
            return
        }
        switch downloadState {
        case .readyToInstall:
            installPreparedUpdateAndRelaunch()
            return
        case .downloading, .verifying, .installing:
            return
        case .idle, .failed:
            break
        }

        let resolvedDMGURL = mirror.transformedURL(dmgURL)
        let resolvedSHAURL = update.sha256URL.map { mirror.transformedURL($0) }
        downloadState = .downloading(progress: 0, receivedBytes: 0, totalBytes: 0)

        let delegate = OmniUpdateDownloadDelegate(
            targetFileName: dmgURL.lastPathComponent,
            onProgress: { [weak self] received, expected in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let progress: Double = expected > 0
                        ? min(1.0, max(0.0, Double(received) / Double(expected)))
                        : 0.0
                    self.downloadState = .downloading(
                        progress: progress,
                        receivedBytes: received,
                        totalBytes: expected
                    )
                }
            },
            onCompletion: { [weak self] result in
                Task { @MainActor [weak self] in
                    await self?.handleDMGDownloadFinished(
                        result: result,
                        expectedSHAURL: resolvedSHAURL,
                        originalDMGFileName: dmgURL.lastPathComponent
                    )
                }
            }
        )

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        let task = session.downloadTask(with: resolvedDMGURL)
        activeDownloadDelegate = delegate
        activeDownloadSession = session
        activeDownloadTask = task
        task.resume()
    }

    private func handleDMGDownloadFinished(
        result: Result<URL, Error>,
        expectedSHAURL: URL?,
        originalDMGFileName: String
    ) async {
        activeDownloadTask = nil
        activeDownloadSession?.finishTasksAndInvalidate()
        activeDownloadSession = nil
        activeDownloadDelegate = nil

        switch result {
        case .failure(let err):
            downloadState = .failed(message: err.localizedDescription)
        case .success(let localDMGURL):
            downloadState = .verifying
            if let expectedSHAURL {
                let verified = await verifyDownloadedDMG(
                    localDMGURL: localDMGURL,
                    shaURL: expectedSHAURL,
                    originalFileName: originalDMGFileName
                )
                guard verified else {
                    try? FileManager.default.removeItem(at: localDMGURL)
                    downloadState = .failed(message: OmniL10n.tr("updater.error.checksumMismatch"))
                    return
                }
            }

            guard let targetAppURL = resolveWritableTargetAppURL() else {
                #if canImport(AppKit)
                NSWorkspace.shared.activateFileViewerSelecting([localDMGURL])
                #endif
                downloadState = .failed(message: OmniL10n.tr("updater.error.targetNotWritable"))
                return
            }

            downloadState = .readyToInstall(
                localDMGPath: localDMGURL.path,
                targetAppPath: targetAppURL.path
            )
        }
    }

    /// 阶段三触发：下载与校验均已完成，由用户点击「安装并重启应用」后执行替换与重启
    public func installPreparedUpdateAndRelaunch() {
        guard case let .readyToInstall(localDMGPath, targetAppPath) = downloadState else { return }
        downloadState = .installing
        let targetAppURL = URL(fileURLWithPath: targetAppPath)
        Task { @MainActor [weak self] in
            guard let self else { return }
            let localSigner = await self.detectLocalSigningIdentity(for: targetAppURL)
            let scriptText = OmniUpdateInstallScriptBuilder.buildScript(
                parentPID: ProcessInfo.processInfo.processIdentifier,
                dmgPath: localDMGPath,
                targetAppPath: targetAppPath,
                expectedBundleID: Bundle.main.bundleIdentifier ?? "com.torus.app",
                localSignIdentity: localSigner
            )

            let scriptURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("torus-update-\(UUID().uuidString.prefix(8)).sh")
            do {
                try scriptText.write(to: scriptURL, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = [scriptURL.path]
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                try process.run()

                #if canImport(AppKit)
                NSApp.terminate(nil)
                #endif
            } catch {
                self.downloadState = .failed(message: error.localizedDescription)
            }
        }
    }

    private func verifyDownloadedDMG(
        localDMGURL: URL,
        shaURL: URL,
        originalFileName: String
    ) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            do {
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 10
                config.timeoutIntervalForResource = 15
                let session = URLSession(configuration: config)
                let (data, response) = try await session.data(from: shaURL)
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                guard (200...299).contains(status),
                      let text = String(data: data, encoding: .utf8),
                      let expected = OmniUpdateChecksumVerifier.parseExpectedSHA256(
                        from: text,
                        expectedFileName: originalFileName
                      ) else {
                    return false
                }
                let actual = try Self.computeFileSHA256(url: localDMGURL)
                return OmniUpdateChecksumVerifier.verify(actualHex: actual, expectedHex: expected)
            } catch {
                return false
            }
        }.value
    }

    nonisolated private static func computeFileSHA256(url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 512 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func resolveWritableTargetAppURL() -> URL? {
        let fm = FileManager.default
        let currentBundle = Bundle.main.bundleURL
        if currentBundle.pathExtension == "app",
           !currentBundle.path.hasPrefix("/Volumes/"),
           !currentBundle.path.contains("/AppTranslocation/"),
           fm.isWritableFile(atPath: currentBundle.deletingLastPathComponent().path) {
            return currentBundle
        }
        let applicationsURL = URL(fileURLWithPath: "/Applications/Torus.app")
        if fm.fileExists(atPath: applicationsURL.path),
           fm.isWritableFile(atPath: applicationsURL.deletingLastPathComponent().path) {
            return applicationsURL
        }
        return nil
    }

    private func detectLocalSigningIdentity(for targetAppURL: URL) async -> String? {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
            process.arguments = ["find-identity", "-v", "-p", "codesigning"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if let text = String(data: data, encoding: .utf8),
                   text.contains("\"Torus Local Signer\"") {
                    return "Torus Local Signer"
                }
            } catch {}

            let cs = Process()
            cs.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            cs.arguments = ["-dvv", targetAppURL.path]
            let errPipe = Pipe()
            cs.standardOutput = Pipe()
            cs.standardError = errPipe
            do {
                try cs.run()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                cs.waitUntilExit()
                if let text = String(data: errData, encoding: .utf8),
                   text.contains("Torus Local Signer") {
                    return "Torus Local Signer"
                }
            } catch {}
            return nil
        }.value
    }

    public func openReleasePage() {
        #if canImport(AppKit)
        NSWorkspace.shared.open(releasePageURL)
        #endif
    }

    public func openDownload(url: URL, mirror: OmniReleaseMirror) {
        #if canImport(AppKit)
        NSWorkspace.shared.open(mirror.transformedURL(url))
        #endif
    }
}

private final class OmniUpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let targetFileName: String
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private let onCompletion: @Sendable (Result<URL, Error>) -> Void
    private let lock = NSLock()
    private var didFinish = false

    init(
        targetFileName: String,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void,
        onCompletion: @escaping @Sendable (Result<URL, Error>) -> Void
    ) {
        self.targetFileName = targetFileName
        self.onProgress = onProgress
        self.onCompletion = onCompletion
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            finishOnce(.failure(NSError(
                domain: "com.torus.updater",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"]
            )))
            return
        }
        let cleanName = targetFileName.isEmpty ? "Torus-Update.dmg" : targetFileName
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("torus-dl-\(UUID().uuidString.prefix(8))-\(cleanName)")
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: location, to: dest)
            finishOnce(.success(dest))
        } catch {
            finishOnce(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finishOnce(.failure(error))
        }
    }

    private func finishOnce(_ result: Result<URL, Error>) {
        lock.lock()
        let already = didFinish
        didFinish = true
        lock.unlock()
        guard !already else { return }
        onCompletion(result)
    }
}

#if canImport(Sparkle)
extension OmniUpdaterController: SPUUpdaterDelegate {
    nonisolated public func feedURLString(for updater: SPUUpdater) -> String? {
        mirrorLock.lock()
        let mirror = lockedPreferredMirror
        mirrorLock.unlock()
        return OmniAppcastFeedResolver.feedURLString(for: mirror)
    }

    public func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        // 用户主动点击检查更新时绝不拦截；仅抑制全屏应用运行期间的后台静默更新检查
        guard updateCheck != .updates else { return }
        if OmniFullScreenActivityDetector.isAnotherAppInFullScreen() {
            hasDeferredFullScreenUpdateCheck = true
            throw NSError(
                domain: "com.torus.updater",
                code: 423,
                userInfo: [NSLocalizedDescriptionKey: "Deferred while another application is in full screen"]
            )
        }
    }

    public func updater(
        _ updater: SPUUpdater,
        shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        if OmniFullScreenActivityDetector.isAnotherAppInFullScreen() {
            hasDeferredFullScreenUpdateCheck = true
            pendingRelaunchInstallHandler = installHandler
            return true
        }
        return false
    }
}
#endif
