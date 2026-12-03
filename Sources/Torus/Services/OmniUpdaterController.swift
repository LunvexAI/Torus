import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit
#endif
#if canImport(Sparkle)
import Sparkle
#endif

/// Torus 版本与更新检查控制器（诚实双源双模接入点）。
///
/// - `Package.swift` 已链接 Sparkle 2.x；运行期会进一步核验 `Info.plist` 中的真实 `SUPublicEDKey`
///   （32 字节 Base64 Ed25519 公钥）与有效 `SUFeedURL`：
///   - 正式发布注入真实密钥与 appcast URL 后，`isSparkleConfigured == true`，由 `SPUStandardUpdaterController`
///     结合 `SPUUpdaterDelegate.feedURLString(for:)` 提供 GitHub / Gitee / 代理双源应用内自动更新；
///   - 本地调试构建未注入密钥时，`isSparkleConfigured == false`，诚实降级为仅在用户主动点击后通过
///     GitHub Releases API 只读比对语义化版本（绝不写入虚假占位密钥也不触发未签名自覆盖）。
@MainActor
public final class OmniUpdaterController: NSObject, ObservableObject {
    public static let shared = OmniUpdaterController()

    @Published public private(set) var currentVersion: String = "1.0.0"
    @Published public private(set) var buildNumber: String = "100"
    @Published public private(set) var updateCheckState: OmniUpdateCheckState = .idle
    @Published public private(set) var isSparkleConfigured: Bool = false
    @Published public private(set) var preferredMirror: OmniReleaseMirror = .direct

    private let releasePageURL = URL(string: "https://github.com/LunvexAI/Torus/releases/latest")!
    private let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/LunvexAI/Torus/releases/latest")!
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
    nonisolated(unsafe) private var workspaceActivationObserver: NSObjectProtocol?

    private override init() {
        super.init()
        loadVersionInfo()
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
        }
        #endif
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
        if case .checking = updateCheckState {
            return
        }
        updateCheckState = .checking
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
                self?.updateCheckState = resultState
            }
        }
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
