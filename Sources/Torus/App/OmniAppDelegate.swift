import Foundation
import TorusCore
import Combine
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#if canImport(ApplicationServices)
import ApplicationServices
#endif

@MainActor
final class OmniAppDelegate: NSObject, NSApplicationDelegate {
    var panel: OmniAnchoredPanel?
    var clipboardPanel: OmniClipboardFloatingPanel?
    var statusController: OmniStatusItemController?
    var settingsWindowController: OmniSettingsWindowController?
    var previousFrontmostApp: NSRunningApplication?
    let viewModel = OmniConsoleViewModel()
    let demandCoordinator = OmniDemandCoordinator()
    let awakeProvider = OmniAwakeProvider()
    let audioProvider = OmniAudioProvider()
    let batteryProvider = OmniBatteryProvider()
    let systemVitalsProvider = OmniSystemVitalsProvider()
    lazy var clipboardMonitor = OmniClipboardMonitor()
    let coreAudioMonitor = OmniCoreAudioHardwareMonitor()
    let powerSourceMonitor = OmniPowerSourceRunLoopMonitor()
    let displayObserver = OmniDisplayReconfigurationObserver()
    let networkProvider = OmniNetworkProvider()
    let ddcController = OmniDDCController()
    let preferencesStore = OmniPreferencesStore()
    let locationAuthorizer = OmniWiFiLocationAuthorizer()
    let bluetoothAuthorizer = OmniBluetoothAuthorizer()
    let scanWorker = OmniWiFiScanWorker()
    let lowBatteryAlertCoordinator = OmniLowBatteryAlertCoordinator()
    let chargeTargetAlertCoordinator = OmniChargeTargetAlertCoordinator()
    var updateWindowController: NSWindowController?
    let pinnedOverlayController = OmniPinnedOverlayController()
    let screenshotWatcher = OmniScreenshotWatcher()
    let startupItemsProvider = OmniStartupItemsProvider()
    let nowPlayingProvider = OmniNowPlayingProvider()
    let liveHUDController = OmniLiveHUDController()
    let privacyIndicatorMonitor = OmniPrivacyIndicatorMonitor()
    let fileShelfStore = OmniFileShelfStore()
    let calendarProvider = OmniCalendarMeetingProvider()
    let syncedLyricsProvider = OmniSyncedLyricsProvider()
    var lastSyncedLyricsTrackKey: String?
    var activeWorkflowTasks: [UUID: Task<Void, Never>] = [:]
    var lastLaunchedAppNameForWorkflow: String?
    var lastHUDPushDedupToken: String?
    var lastLiveHUDVolumeDate: Date = .distantPast
    var lastLiveHUDBrightnessDate: Date = .distantPast
    var nowPlayingTimer: Timer?

    let pathChangeCoalescer = OmniCoalescer<UInt64>(windowMilliseconds: 150)
    let displayChangeCoalescer = OmniCoalescer<UInt64>(windowMilliseconds: 150)

    var panelDemandToken: OmniDemandToken?
    var panelVisibilityGeneration: UInt64 = 0
    var backgroundSlotToken: OmniDemandToken?
    var currentScene = OmniSceneState()
    /// 上次已落盘的外观快照：让 refreshUI() 只在外观真变时才写 UserDefaults
    var lastPersistedAppearance: OmniPreferencesStore.AppearancePreferences?
    /// 磁盘偏好是否已完成首次异步加载（加载完成前禁止 refreshUI() 覆盖写盘，防止首次引导标志竞态丢失）
    var hasLoadedInitialPreferences = false
    /// 已从磁盘同步或异步确认的首次引导完成状态
    var hasPersistedOnboardingCompletion = false
    /// 本次运行会话内用户是否已主动完成或跳过引导（仅对本次生命周期生效）
    var hasDismissedOnboardingInCurrentSession = false
    /// 面板是否已经首次展开过：启动期绝不允许触达任何受 TCC 保护的蓝牙 API
    var hasPanelEverBeenPresented = false
    /// 记录上次面板是否由非主图标胶囊打开，防止开启「记住上次页面」时污染主图标回源
    private var lastOpenedViaNonPrimaryCapsule = false
    /// 用户是否已在引导页或显式蓝牙操作中同意读取蓝牙
    var bluetoothAccessUnlocked = false

    // 状态栏实时渲染缓存：仅命令式传递给 AppKit 状态栏图标，不触发 SwiftUI 整面板重算
    var liveBytesInPerSec: UInt64 = 0
    var liveBytesOutPerSec: UInt64 = 0
    var liveChargingAnimationPhase: Double = 0
    var liveNowPlayingMarqueeOffsetPt: Double = 0
    var marqueeTrackKey: String = ""
    var marqueeStartTime: Date = Date()
    var lastNonZeroOutputVolume: Double = 0.25
    var lastNonZeroInputVolume: Double = 0.50

    var streamTasks: [Task<Void, Never>] = []
    var lastHighEnergySampleTime: Date = .distantPast
    var lastDDCUnverifiedToastDate: Date = .distantPast
    var ddcWriteGeneration: UInt64 = 0
    var smcPowerFlowGeneration: UInt64 = 0
    var bluetoothProbeGeneration: UInt64 = 0
    var bluetoothScanGeneration: UInt64 = 0
    var audioProbeGeneration: UInt64 = 0
    var builtinDisplayProbeGeneration: UInt64 = 0
    var networkMetaGeneration: UInt64 = 0
    var pathCoalesceSeq: UInt64 = 0
    var displayCoalesceSeq: UInt64 = 0
    var lastPhysicalIPv4ByInterface: [String: String] = [:]
    var lastEthernetLinkDetails: OmniNetworkLinkDetails?
    var lastPrimaryEthernetIFName: String?
    var lastWiFiLinkDetails: OmniNetworkLinkDetails?
    var wifiInterfaceName: String?

    let smcIOGate = OmniHardwareIOGate(label: "com.torus.smc.hardwareIO", timeout: 1.0)
    let bluetoothProbeGate = OmniHardwareIOGate(label: "com.torus.bluetoothProbe", timeout: 2.0)
    let bluetoothScanGate = OmniHardwareIOGate(label: "com.torus.bluetoothScan", timeout: 6.5)
    let bluetoothActionGate = OmniHardwareIOGate(label: "com.torus.bluetoothAction", timeout: 6.0)
    let audioProbeGate = OmniHardwareIOGate(label: "com.torus.audioProbe", timeout: 1.5)
    let networkMetaGate = OmniHardwareIOGate(label: "com.torus.netMeta", timeout: 1.5)

    var lastAutomaticScanDate: Date?
    var activeScanToken: UInt64 = 0
    var scanTimeoutTask: Task<Void, Never>?
    var periodicRefreshTask: Task<Void, Never>?
    var hardwareSnapshotTask: Task<Void, Never>?
    var builtinBrightnessSyncTask: Task<Void, Never>?
    var localPluginTimer: Timer?
    var activeCustomListeningModes: [UInt32: OmniPeripheralInfo.ListeningMode] = [:]
    var isDisplayAsleep = false
    var chargingAnimationTask: Task<Void, Never>?
    var focusTimerTask: Task<Void, Never>?
    var lastKnownPluggedInState: Bool?
    var nowPlayingMarqueeTask: Task<Void, Never>?
    var appActivateNowPlayingTask: Task<Void, Never>?
    var panelSizeCancellables: Set<AnyCancellable> = []
    var inputSourceObserver: NSObjectProtocol?
    var globalFlagsMonitor: Any?
    var localFlagsMonitor: Any?
    var activeBackgroundServices: Set<OmniBackgroundServiceKind> = Set(OmniBackgroundServiceKind.allCases)
    var lastCapsLockState: Bool = OmniSystemHardwareBridge.isCapsLockEnabled()
    var pendingImportDocument: OmniSettingsTransferDocument?
    var undoImportPreferencesSnapshot: OmniPreferencesStore.Preferences?
    var lastAutomationContext: OmniAutomationContext?
    var isEvaluatingAutomationRules = false
    var workspaceAutomationObservers: [NSObjectProtocol] = []
    var lastDeskDisplaySignature: String?
    var isEvaluatingDeskProfileAutoApply = false
    /// 上一次实际渲染至状态栏胶囊的状态快照（避免把高频遥测全量推给后台未打开的主面板 viewModel）
    var lastRenderedStatusScene: OmniSceneState?

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if let route = OmniURLRouteParser.parse(url) {
                handleURLRoute(route)
            }
        }
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 补齐标准 AppKit 主菜单，保证设置窗口 / 浮窗内 ⌘W 关闭与 ⌘C/⌘V/⌘X/⌘A/⌘Z 编辑快捷键可用
        installStandardMainMenu()
        // 绝不覆写 NSApp.appearance，保证菜单栏与 Dock 图标严格跟随 macOS 系统外观
        OmniSystemAppearance.current().apply()

        privacyIndicatorMonitor.start { [weak self] nextPrivacy in
            guard let self else { return }
            let prev = self.currentScene.privacyState
            self.currentScene.privacyState = nextPrivacy
            if !prev.isCameraInUse && nextPrivacy.isCameraInUse {
                self.presentLiveHUD(
                    OmniLiveHUDNotice(
                        symbolName: "video.fill",
                        title: OmniL10n.tr("hud.privacy.cameraInUse"),
                        detail: nextPrivacy.activeCameraName,
                        tint: .green
                    )
                )
            } else if !prev.isMicrophoneInUse && nextPrivacy.isMicrophoneInUse {
                self.presentLiveHUD(
                    OmniLiveHUDNotice(
                        symbolName: "mic.fill",
                        title: OmniL10n.tr("hud.privacy.micInUse"),
                        detail: nextPrivacy.activeMicrophoneName,
                        tint: .orange
                    )
                )
            }
            self.refreshUI()
        }

        startPeriodicHardwareSnapshotRefresh()

        NotificationCenter.default.addObserver(
            forName: .omniWiFiPathDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pathCoalesceSeq &+= 1
                let seq = self.pathCoalesceSeq
                let coalescer = self.pathChangeCoalescer
                Task { [weak self] in
                    await coalescer.submit(seq) { [weak self] _ in
                        await MainActor.run { [weak self] in
                            self?.refreshNetworkMetadata()
                            self?.refreshHardwareProbes()
                        }
                    }
                }
            }
        }

        powerSourceMonitor.onPowerSourceChanged = { [weak self] in
            self?.refreshBatteryHardwareSnapshot()
        }

        displayObserver.onDisplayTopologyChanged = { [weak self] in
            guard let self else { return }
            self.displayCoalesceSeq &+= 1
            let seq = self.displayCoalesceSeq
            let coalescer = self.displayChangeCoalescer
            let ddc = self.ddcController
            Task { [weak self] in
                await coalescer.submit(seq) { [weak self] _ in
                    let genAtReq = await MainActor.run { [weak self] () -> UInt64 in
                        guard let self else { return 0 }
                        self.ddcWriteGeneration &+= 1
                        return self.ddcWriteGeneration
                    }
                    let displays = await ddc.handleDisplayTopologyChanged()
                    await MainActor.run { [weak self] in
                        guard let self, self.ddcWriteGeneration == genAtReq else { return }
                        self.currentScene.ddcDisplays = displays
                        self.refreshDisplayCompanionAndBuiltinBrightness()
                        self.evaluateAutoSceneProfileIfEnabled()
                        self.refreshUI()
                    }
                }
            }
        }

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.viewModel.isSystemDarkMode = OmniSystemHardwareBridge.isSystemDarkModeEnabled()
                self.syncPanelNativeGlassBackdrop()
                if OmniWidgetRenderer.shouldUseNativeStaticAppIcon(for: self.currentScene) {
                    NSApp.applicationIconImage = nil
                } else {
                    NSApp.applicationIconImage = OmniWidgetRenderer.renderDockIcon(scene: self.currentScene, pixelSize: 128)
                }
                NSApp.dockTile.display()
            }
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.syncPanelNativeGlassBackdrop()
                self.refreshUI()
            }
        }
        NotificationCenter.default.addObserver(
            forName: OmniSystemAppearance.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncPanelNativeGlassBackdrop()
            }
        }
        workspace.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isDisplayAsleep = true
                self.localPluginTimer?.invalidate()
                self.localPluginTimer = nil
                self.nowPlayingTimer?.invalidate()
                self.nowPlayingTimer = nil
                self.nowPlayingMarqueeTask?.cancel()
                self.nowPlayingMarqueeTask = nil
                self.liveNowPlayingMarqueeOffsetPt = 0
                self.focusTimerTask?.cancel()
                self.focusTimerTask = nil
                self.liveHUDController.dismissImmediately()
                self.syncChargingAnimationState()
                let vitals = self.systemVitalsProvider
                let coordinator = self.demandCoordinator
                Task {
                    await vitals.setDisplayAsleep(true)
                    await coordinator.setDisplayAsleep(true)
                }
            }
        }
        workspace.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isDisplayAsleep = false
                let vitals = self.systemVitalsProvider
                let coordinator = self.demandCoordinator
                Task { @MainActor [weak self] in
                    await vitals.setDisplayAsleep(false)
                    await coordinator.setDisplayAsleep(false)
                    guard let self else { return }
                    self.syncVitalsAndClipboardActivation()
                    self.refreshLocalIconPluginNow()
                    self.syncNowPlayingPolling()
                }
                self.refreshBatteryHardwareSnapshot()
                self.refreshDisplayCompanionAndBuiltinBrightness()
                self.syncChargingAnimationState()
                self.syncNowPlayingMarqueeAnimationState()
                self.syncFocusTimerTicker()
                self.refreshUI()
            }
        }

        let anchoredPanel = OmniAnchoredPanel()
        let standaloneClipboardPanel = OmniClipboardFloatingPanel(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: OmniClipboardPreferences.defaultWindowWidth,
                height: OmniClipboardPreferences.defaultWindowHeight
            )
        )
        let controller = OmniStatusItemController(panel: anchoredPanel, clipboardPanel: standaloneClipboardPanel)
        let settingsController = OmniSettingsWindowController(viewModel: viewModel)
        OmniSystemAppearance.current().apply(to: [anchoredPanel, standaloneClipboardPanel])
        self.panel = anchoredPanel
        self.clipboardPanel = standaloneClipboardPanel
        self.statusController = controller
        self.settingsWindowController = settingsController
        syncPanelNativeGlassBackdrop(for: anchoredPanel)
        controller.onNotchCollapsedCountChanged = { [weak self] collapsedCount in
            guard let self, self.viewModel.notchCollapsedCapsuleCount != collapsedCount else { return }
            self.viewModel.notchCollapsedCapsuleCount = collapsedCount
        }

        bindViewModelCallbacks()
        bindStageTwoCallbacks()
        bindStageThreeCallbacks()
        bindAppIntentsBridge()
        pinnedOverlayController.onToastMessage = { [weak self] message in
            self?.viewModel.showToast(message)
        }
        screenshotWatcher.onNewScreenshotCaptured = { [weak self] url in
            self?.handleAutoCollectedScreenshot(url: url)
        }
        refreshAccessibilityTrustStatus()
        bluetoothAuthorizer.refreshFromSystem()
        currentScene.bluetoothAuthorization = bluetoothAuthorizer.authorization
        currentScene.wifiScanState = OmniWiFiScanState(
            status: .idle,
            locationAuthorization: locationAuthorizer.authorization,
            locationServicesEnabled: locationAuthorizer.locationServicesEnabled
        )

        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
                self.bluetoothAuthorizer.refreshFromSystem()
                self.currentScene.bluetoothAuthorization = self.bluetoothAuthorizer.authorization
                self.currentScene.wifiScanState.locationAuthorization = self.locationAuthorizer.authorization
                self.currentScene.wifiScanState.locationServicesEnabled = self.locationAuthorizer.locationServicesEnabled
                if self.bluetoothAuthorizer.authorization.isGranted {
                    self.bluetoothAccessUnlocked = true
                }
                self.refreshAccessibilityTrustStatus()
                self.viewModel.isSystemDarkMode = OmniSystemHardwareBridge.isSystemDarkModeEnabled()
                self.viewModel.isNightShiftEnabled = OmniSystemHardwareBridge.isNightShiftEnabled()
                self.viewModel.isTrueToneSupported = OmniSystemHardwareBridge.isTrueToneSupported()
                self.viewModel.isTrueToneEnabled = OmniSystemHardwareBridge.isTrueToneEnabled()
                self.currentScene.privilegedHelperStatus = OmniPrivilegedHelperManager.shared.refreshStatus()
                self.refreshUI()
                self.settingsWindowController?.resurfaceIfVisible()
            }
        }

        // 零轮询监听应用启动/激活/退出，驱动「会议软件自动化规则」边沿评估
        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ] {
            let isActivate = (name == NSWorkspace.didActivateApplicationNotification)
            let isLaunch = (name == NSWorkspace.didLaunchApplicationNotification)
            let obs = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                let activatedApp = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let activatedBundleID = activatedApp?.bundleIdentifier
                let activatedAppName = activatedApp?.localizedName
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if isLaunch {
                        self.lastLaunchedAppNameForWorkflow = activatedAppName ?? activatedBundleID
                    }
                    self.evaluateAutomationRulesIfNeeded()
                    self.lastLaunchedAppNameForWorkflow = nil
                    if isActivate {
                        if let bundleID = activatedBundleID,
                           bundleID != Bundle.main.bundleIdentifier {
                            let appName = activatedAppName ?? bundleID
                            self.viewModel.lastActiveExternalApp = (bundleID: bundleID, name: appName)
                            self.applyAppInputSourceRuleIfNeeded(forBundleID: bundleID)
                        }
                        if self.activeBackgroundServices.contains(.nowPlaying) {
                            self.appActivateNowPlayingTask?.cancel()
                            self.appActivateNowPlayingTask = Task { @MainActor [weak self] in
                                try? await Task.sleep(nanoseconds: 250_000_000)
                                guard !Task.isCancelled else { return }
                                self?.refreshNowPlayingMetadata()
                            }
                        }
                    }
                }
            }
            workspaceAutomationObservers.append(obs)
        }

        let initialPrefs = OmniPreferencesStore.loadSynchronously()
        hasPersistedOnboardingCompletion = initialPrefs.hasCompletedOnboarding
        let shouldEnterOnboarding = OmniOnboardingGate.shouldPresentOnboarding(
            hasCompletedOnboarding: hasPersistedOnboardingCompletion,
            bluetoothGranted: bluetoothAuthorizer.authorization.isGranted,
            wifiLocationGranted: locationAuthorizer.authorization.isUsableForWiFiScan,
            hasReceivedLocationStatus: locationAuthorizer.hasReceivedInitialAuthorization,
            dismissedInCurrentSession: hasDismissedOnboardingInCurrentSession
        )
        viewModel.showsOnboarding = shouldEnterOnboarding
        bluetoothAccessUnlocked = hasPersistedOnboardingCompletion && bluetoothAuthorizer.authorization.isGranted

        anchoredPanel.onEffectiveSizeResolved = { [weak self] effectiveSize in
            guard let self else { return }
            if self.viewModel.panelWidth != effectiveSize.width {
                self.viewModel.panelWidth = effectiveSize.width
            }
            if self.viewModel.panelHeight != effectiveSize.height {
                self.viewModel.panelHeight = effectiveSize.height
            }
        }
        anchoredPanel.onEffectiveHeightResolved = { [weak self] effectiveHeight in
            guard let self, self.viewModel.panelHeight != effectiveHeight else { return }
            self.viewModel.panelHeight = effectiveHeight
        }
        let consoleHostingView = OmniFirstMouseHostingView(rootView: OmniConsoleView(viewModel: viewModel))
        consoleHostingView.autoresizingMask = [.width, .height]
        anchoredPanel.installRootContent(consoleHostingView)
        syncPanelNativeGlassBackdrop(for: anchoredPanel)
        anchoredPanel.syncContentSizeToDesign()
        anchoredPanel.applyRoundedContentMask()
        setupPanelRouteSizeObservers()

        viewModel.fileShelfItems = fileShelfStore.items
        viewModel.calendarAuthState = calendarProvider.currentAuthorizationState()
        if currentScene.showsUpcomingMeetings && viewModel.calendarAuthState == .authorized {
            currentScene.upcomingMeetings = calendarProvider.fetchUpcomingMeetings()
        }

        standaloneClipboardPanel.setRootContent(OmniClipboardPanelView(viewModel: viewModel))
        standaloneClipboardPanel.onVisibilityChanged = { [weak self] isVisible in
            guard let self else { return }
            self.viewModel.isClipboardPanelVisible = isVisible
            if !isVisible {
                self.viewModel.clipboardSlideoutExpanded = false
                self.viewModel.clipboardEditingEntry = nil
                self.statusController?.clearHoverPreviewStateIfPanelsHidden()
            }
        }
        standaloneClipboardPanel.onMainColumnWidthChanged = { [weak self] width in
            guard let self else { return }
            let resolved = max(320, width)
            if abs(self.viewModel.clipboardMainColumnWidth - resolved) > 0.5 {
                self.viewModel.clipboardMainColumnWidth = resolved
            }
        }
        standaloneClipboardPanel.onPointerMovedInPanel = { [weak self] windowPoint, screenPoint in
            self?.viewModel.onClipboardPointerMoved(windowPoint, screenPoint)
        }
        standaloneClipboardPanel.onSlideoutPlacementChanged = { [weak self] placement in
            self?.viewModel.clipboardSlideoutPlacement = placement
        }
        standaloneClipboardPanel.onGeometryPersisted = { [weak self] width, height, relX, relY, previewWidth in
            guard let self else { return }
            var prefs = self.currentScene.clipboardPreferences
            let nextW = Double(width)
            let nextH = Double(height)
            let nextPW = Double(previewWidth)
            let nextRX = Double(relX)
            let nextRY = Double(relY)
            guard abs(prefs.windowWidth - nextW) > 0.5
                || abs(prefs.windowHeight - nextH) > 0.5
                || abs(prefs.previewWidth - nextPW) > 0.5
                || abs(prefs.savedRelativeWindowX - nextRX) > 0.002
                || abs(prefs.savedRelativeWindowY - nextRY) > 0.002 else {
                return
            }
            prefs.windowWidth = nextW
            prefs.windowHeight = nextH
            prefs.previewWidth = nextPW
            prefs.savedRelativeWindowX = nextRX
            prefs.savedRelativeWindowY = nextRY
            self.currentScene.clipboardPreferences = prefs
            self.viewModel.clipboardPreviewWidth = CGFloat(prefs.previewWidth)
            self.refreshUI()
        }
        standaloneClipboardPanel.onCycleStepRequested = { [weak self] in
            self?.advanceClipboardHotKeyCycleSelection()
        }
        standaloneClipboardPanel.onCycleCommitRequested = { [weak self] modifiers in
            guard let self else { return }
            if let selectedID = self.viewModel.clipboardSelectedID ?? self.viewModel.clipboardEntries.first?.id {
                self.performClipboardEntriesSelection(ids: [selectedID], modifiers: modifiers)
            } else {
                self.clipboardPanel?.dismissPanel()
            }
        }

        let netProvider = self.networkProvider
        let audProvider = self.audioProvider
        let awkProvider = self.awakeProvider
        let batProvider = self.batteryProvider
        let vitalsProvider = self.systemVitalsProvider
        let ddc = self.ddcController
        let coordinator = self.demandCoordinator
        let prefStore = self.preferencesStore
        let alertCoord = self.lowBatteryAlertCoordinator

        viewModel.clipboardEntries = clipboardMonitor.entries
        viewModel.clipboardSnippets = clipboardMonitor.snippets
        viewModel.isClipboardPaused = clipboardMonitor.isPaused
        viewModel.clipboardIgnoresOnlyNextEvent = clipboardMonitor.ignoresOnlyNextEvent
        viewModel.clipboardPasteStack = clipboardMonitor.pasteStack
        viewModel.clipboardStorageByteSize = clipboardMonitor.storageByteSize
        clipboardMonitor.onSnippetsChanged = { [weak self] items in
            self?.viewModel.clipboardSnippets = items
        }
        clipboardMonitor.onEntriesChanged = { [weak self] items in
            guard let self else { return }
            self.viewModel.clipboardEntries = items
            self.viewModel.clipboardStorageByteSize = self.clipboardMonitor.storageByteSize
            if self.currentScene.showsClipboardCapsule && self.currentScene.clipboardPreferences.showRecentCopyInMenuBar {
                self.renderStatusbarWithLiveState(skipDockUpdate: true)
            }
        }
        clipboardMonitor.onPauseStateChanged = { [weak self] paused, ignoresNext in
            guard let self else { return }
            self.viewModel.isClipboardPaused = paused
            self.viewModel.clipboardIgnoresOnlyNextEvent = ignoresNext
            self.renderStatusbarWithLiveState(skipDockUpdate: true)
        }
        clipboardMonitor.onPasteStackChanged = { [weak self] snapshot in
            self?.viewModel.clipboardPasteStack = snapshot
        }
        clipboardMonitor.onPreferencesMutated = { [weak self] updatedPrefs in
            guard let self, self.currentScene.clipboardPreferences != updatedPrefs else { return }
            self.currentScene.clipboardPreferences = updatedPrefs
            self.refreshUI()
        }

        OmniGlobalHotKeyManager.shared.onActionTriggered = { [weak self] action in
            guard let self else { return }
            switch action {
            case .togglePanel:
                self.statusController?.toggleMainPanelFromHotKey()
            case .toggleAwake:
                self.toggleAwake(mode: self.currentScene.awakeMode, duration: self.currentScene.awakeSelectedDuration)
            case .toggleMicMute:
                self.viewModel.onToggleInputMute()
            case .toggleClipboard:
                self.statusController?.toggleClipboardPanelFromHotKey(combo: self.viewModel.hotKeys[.toggleClipboard])
            case .captureRegionToPin:
                self.captureInteractiveScreenshot(mode: .pinToScreen)
            case .captureRegionToOCR:
                self.captureInteractiveScreenshot(mode: .ocrToClipboard)
            }
        }

        Task {
            var loadedPrefs = await prefStore.load()
            let topGapMigrationKey = "com.torus.app.migratedTopGapDefaultStatus.v1"
            if !UserDefaults.standard.bool(forKey: topGapMigrationKey) {
                UserDefaults.standard.set(true, forKey: topGapMigrationKey)
                if !loadedPrefs.appearance.showsBatteryPercentageInTopGap || !loadedPrefs.appearance.showsChargingBoltInTopGap {
                    loadedPrefs.appearance.showsBatteryPercentageInTopGap = true
                    loadedPrefs.appearance.showsChargingBoltInTopGap = true
                    await prefStore.save(loadedPrefs)
                }
            }
            let previewDelayMigrationKey = "com.torus.app.migratedClipboardPreviewDelay.v1"
            if !UserDefaults.standard.bool(forKey: previewDelayMigrationKey) {
                UserDefaults.standard.set(true, forKey: previewDelayMigrationKey)
                if loadedPrefs.appearance.clipboardPreferences.previewDelayMilliseconds == 1200 {
                    loadedPrefs.appearance.clipboardPreferences.previewDelayMilliseconds = 250
                    await prefStore.save(loadedPrefs)
                }
            }
            let clipboardHeightMigrationKey = "com.torus.app.migratedClipboardWindowHeight.v1"
            if !UserDefaults.standard.bool(forKey: clipboardHeightMigrationKey) {
                UserDefaults.standard.set(true, forKey: clipboardHeightMigrationKey)
                if abs(loadedPrefs.appearance.clipboardPreferences.windowHeight - 560.0) < 1.0 {
                    loadedPrefs.appearance.clipboardPreferences.windowHeight = OmniClipboardPreferences.defaultWindowHeight
                    await prefStore.save(loadedPrefs)
                }
            }
            let scrollVolumeMigrationKey = OmniPreferencesStore.scrollWheelVolumeDefaultOffMigrationKey
            let scrollVolumeAlreadyMigrated = UserDefaults.standard.bool(forKey: scrollVolumeMigrationKey)
            if !scrollVolumeAlreadyMigrated {
                UserDefaults.standard.set(true, forKey: scrollVolumeMigrationKey)
                if OmniPreferencesStore.migrateLegacyScrollWheelVolumeDefaultIfNeeded(&loadedPrefs, alreadyMigrated: false) {
                    await prefStore.save(loadedPrefs)
                }
            }
            let dockBgMigrationKey = OmniPreferencesStore.dockBackgroundBrandDefaultMigrationKey
            if !UserDefaults.standard.bool(forKey: dockBgMigrationKey) {
                UserDefaults.standard.set(true, forKey: dockBgMigrationKey)
                if OmniPreferencesStore.migrateLegacyDockBackgroundDefaultIfNeeded(&loadedPrefs, alreadyMigrated: false) {
                    await prefStore.save(loadedPrefs)
                }
            }
            await awkProvider.setFailsafeThreshold(percent: loadedPrefs.failsafeBatteryThresholdPercent)
            let initialPeripheralThreshold = loadedPrefs.appearance.peripheralLowBatteryThresholdPercent != 15
                ? loadedPrefs.appearance.peripheralLowBatteryThresholdPercent
                : loadedPrefs.lowBatteryPeripheralAlertThresholdPercent
            await alertCoord.updateThreshold(initialPeripheralThreshold)
            await ddc.setExternalDisplayBackendMode(loadedPrefs.appearance.externalDisplayBackendMode)
            let helperStatus = OmniPrivilegedHelperManager.shared.refreshStatus()
            let powerModes = await OmniPrivilegedHelperManager.shared.refreshPowerModesViaXPC()
            let chargeLimitStatus = await OmniPrivilegedHelperManager.shared.refreshChargeLimitStatusViaXPC()

            await MainActor.run {
                self.currentScene.privilegedHelperStatus = helperStatus
                self.currentScene.highPowerModeSupported = powerModes.highPowerModeSupported
                self.currentScene.isLowPowerModeEnabled = powerModes.lowPowerMode
                self.currentScene.isHighPowerModeEnabled = powerModes.highPowerMode
                self.currentScene.isClamshellSleepDisabled = powerModes.supported ? powerModes.disableSleep : false
                self.currentScene.hardwareChargeLimitStatus = chargeLimitStatus
                self.viewModel.powerHelperLastError = OmniPrivilegedHelperManager.shared.lastErrorMessage
                self.currentScene.slotMapping = loadedPrefs.slotMapping
                self.currentScene.failsafeThresholdPercent = loadedPrefs.failsafeBatteryThresholdPercent
                OmniL10n.overrideLanguage = loadedPrefs.preferredLanguage
                loadedPrefs.appearance.apply(to: &self.currentScene)
                self.currentScene.peripheralLowBatteryThresholdPercent = initialPeripheralThreshold
                self.hasPersistedOnboardingCompletion = loadedPrefs.hasCompletedOnboarding
                self.lastPersistedAppearance = loadedPrefs.appearance
                self.hasLoadedInitialPreferences = true
                self.lastAutomationContext = self.buildAutomationContext()
                self.lastDeskDisplaySignature = OmniDeskProfileMatcher.displaySignature(
                    for: self.currentScene.ddcDisplays,
                    builtinDisplayID: self.currentScene.builtinDisplayID
                )
                self.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
                OmniUpdaterController.shared.startAutomaticChecks(
                    enabled: self.currentScene.autoCheckUpdatesEnabled,
                    mirror: self.currentScene.preferredReleaseMirror,
                    skippedVersion: self.currentScene.skippedUpdateVersion
                )
                self.applyPanelSizePreset(self.currentScene.panelSizePreset)
                self.currentScene.popupSectionOrder = OmniPopupSectionOrder.normalized(loadedPrefs.popupSectionOrderRawValues)
                if loadedPrefs.enabledPopupSectionRawValues.isEmpty {
                    self.currentScene.enabledPopupSections = OmniPopupSection.defaultEnabledSections
                } else {
                    var seen = Set<OmniPopupSection>()
                    let restored = loadedPrefs.enabledPopupSectionRawValues
                        .compactMap { OmniPopupSection(rawValue: $0) }
                        .filter { seen.insert($0).inserted }
                    self.currentScene.enabledPopupSections = restored.isEmpty ? OmniPopupSection.defaultEnabledSections : restored
                }
                self.bluetoothAccessUnlocked = self.hasPersistedOnboardingCompletion && self.bluetoothAuthorizer.authorization.isGranted
                self.applyHotKeysFromPreferences(loadedPrefs)
                self.syncVitalsAndClipboardActivation()
                self.startPeriodicHardwareSnapshotRefresh()
                self.refreshUI()
                if !self.presentOnboardingIfNeeded() {
                    self.applyActivationPolicyForCurrentState(needsOnboarding: self.viewModel.showsOnboarding)
                }
            }

            _ = await coordinator.onDemandChanged { [weak self] level in
                let active = await MainActor.run {
                    self?.activeBackgroundServices ?? Set(OmniBackgroundServiceKind.allCases)
                }
                if active.contains(.network) { await netProvider.activate(demand: level) } else { await netProvider.deactivate() }
                if active.contains(.audio) { await audProvider.activate(demand: level) } else { await audProvider.deactivate() }
                if active.contains(.battery) { await batProvider.activate(demand: level) } else { await batProvider.deactivate() }
                if active.contains(.awake) { await awkProvider.activate(demand: level) } else { await awkProvider.deactivate() }
                if active.contains(.displayDDC) { await ddc.activate(demand: level) } else { await ddc.deactivate() }
                if active.contains(.systemVitals) { await vitalsProvider.activate(demand: level) } else { await vitalsProvider.deactivate() }
            }
            let slotToken = await coordinator.syncSlotMapping(
                loadedPrefs.slotMapping,
                requiresNetworkCapsule: loadedPrefs.appearance.showsNetworkCapsule,
                existingSlotToken: nil
            )
            let initialActiveServices = await MainActor.run { self.activeBackgroundServices }
            let hwAudio = initialActiveServices.contains(.audio) ? await audProvider.syncFromHardware() : nil
            let displays = initialActiveServices.contains(.displayDDC) ? await ddc.refreshTopology() : []
            let ddcGenerationAtRequest = await MainActor.run { self.ddcWriteGeneration }
            await MainActor.run {
                self.backgroundSlotToken = slotToken
                if let hwAudio {
                    if hwAudio.volume > 0.01 && !hwAudio.isMuted {
                        self.lastNonZeroOutputVolume = hwAudio.volume
                    }
                    self.currentScene.masterVolume = hwAudio.volume
                    self.currentScene.isMuted = hwAudio.isMuted
                    self.currentScene.currentOutputDeviceName = hwAudio.outputDeviceName
                    self.currentScene.isBluetoothAudioOutputActive = hwAudio.isBluetoothOutput
                }
                if self.ddcWriteGeneration == ddcGenerationAtRequest {
                    self.currentScene.ddcDisplays = displays
                }
                self.refreshNetworkMetadata()
                self.refreshBatteryHardwareSnapshot()
                self.refreshHardwareProbes()
                self.refreshUI()
            }
        }

        // 实时网络吞吐流：仅在中心槽位或备用槽位配置为实时网速时命令式刷新状态栏，保持零多余绘制；面板可见时同步驱动 Hero Strip
        let netTask = Task { [weak self] in
            guard let self else { return }
            for await snap in netProvider.stateStream() {
                await MainActor.run {
                    self.liveBytesInPerSec = snap.bytesInPerSec
                    self.liveBytesOutPerSec = snap.bytesOutPerSec
                    if self.statusController?.panel.isVisible == true {
                        self.viewModel.liveBytesInPerSec = snap.bytesInPerSec
                        self.viewModel.liveBytesOutPerSec = snap.bytesOutPerSec
                    }
                    if self.currentScene.slotMapping.requiresBackgroundThroughputSampling || self.currentScene.showsNetworkCapsule {
                        self.renderStatusbarWithLiveState(skipDockUpdate: true)
                    }
                }
            }
        }
        streamTasks.append(netTask)

        // 防休眠倒计时流
        let awakeTask = Task { [weak self] in
            guard let self else { return }
            for await snap in awkProvider.stateStream() {
                await MainActor.run {
                    self.currentScene.isAwakeEngaged = snap.isEngaged
                    self.currentScene.awakeMode = snap.mode
                    self.currentScene.awakeRemainingSeconds = snap.secondsRemaining
                    self.currentScene.awakeTotalSeconds = snap.totalDurationSeconds
                    if snap.didExpireNaturally && self.currentScene.awakeCompletionReminderEnabled {
                        NSSound(named: "Glass")?.play()
                        let title = OmniL10n.tr("notification.awakeExpired.title")
                        let body = OmniL10n.tr("notification.awakeExpired.body")
                        self.viewModel.showToast(body)
                        self.postLocalNotification(
                            identifier: "torus.awake.expired",
                            title: title,
                            body: body
                        )
                    }
                    self.refreshUI()
                }
            }
        }
        streamTasks.append(awakeTask)

        // CoreAudio 音频流与属性监听器
        let audioTask = Task { [weak self] in
            guard let self else { return }
            for await snap in audProvider.stateStream() {
                await MainActor.run {
                    if snap.volume > 0.01 && !snap.isMuted {
                        self.lastNonZeroOutputVolume = snap.volume
                    }
                    self.currentScene.masterVolume = snap.volume
                    self.currentScene.isMuted = snap.isMuted
                    self.currentScene.currentOutputDeviceName = snap.outputDeviceName
                    self.currentScene.isBluetoothAudioOutputActive = snap.isBluetoothOutput
                    self.refreshUI()
                }
            }
        }
        streamTasks.append(audioTask)

        // 设备性能监控流 (CPU / 内存压力 / GPU / 温度风扇 / 磁盘容量与 I/O)
        let vitalsTask = Task { [weak self] in
            guard let self else { return }
            for await snap in systemVitalsProvider.stateStream() {
                await MainActor.run {
                    self.currentScene.systemVitals = snap
                    self.refreshUI()
                }
            }
        }
        streamTasks.append(vitalsTask)

        // 外接显示器 DDC / 软件调光状态流
        let ddcTask = Task { [weak self] in
            guard let self else { return }
            for await displays in ddc.stateStream() {
                await MainActor.run {
                    self.currentScene.ddcDisplays = displays
                    self.refreshUI()
                }
            }
        }
        streamTasks.append(ddcTask)

        coreAudioMonitor.onAudioSnapshotChanged = { [weak self] snap in
            guard let self else { return }
            if snap.volume > 0.01 && !snap.isMuted {
                self.lastNonZeroOutputVolume = snap.volume
            }
            self.currentScene.masterVolume = snap.volume
            self.currentScene.isMuted = snap.isMuted
            self.currentScene.currentOutputDeviceName = snap.outputDeviceName
            self.currentScene.isBluetoothAudioOutputActive = snap.isBluetoothOutput
            self.refreshUI()
            let provider = self.audioProvider
            Task {
                _ = await provider.updateAudioState(
                    volume: snap.volume,
                    isMuted: snap.isMuted,
                    outputDeviceName: snap.outputDeviceName,
                    isBluetoothOutput: snap.isBluetoothOutput,
                    writeToHardware: false
                )
            }
        }
        coreAudioMonitor.onDeviceTopologyChanged = { [weak self] in
            guard let self else { return }
            self.refreshAudioDevicesSnapshot()
            self.refreshUI()
        }

        // 面板展开/收起生命周期与按需采样令牌联动
        anchoredPanel.onPanelVisibilityChanged = { [weak self] isVisible in
            guard let self else { return }
            self.panelVisibilityGeneration &+= 1
            let gen = self.panelVisibilityGeneration
            Task { @MainActor in
                if isVisible {
                    self.hasPanelEverBeenPresented = true
                    self.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
                    self.viewModel.liveBytesInPerSec = self.liveBytesInPerSec
                    self.viewModel.liveBytesOutPerSec = self.liveBytesOutPerSec
                    if self.viewModel.scene != self.currentScene {
                        self.viewModel.scene = self.currentScene
                    }
                    let token = await self.demandCoordinator.acquire(
                        source: "OmniAnchoredPanel.visible",
                        level: .panelActive
                    )
                    guard self.panelVisibilityGeneration == gen,
                          self.statusController?.panel.isVisible == true else {
                        await self.demandCoordinator.release(token)
                        return
                    }
                    if let staleToken = self.panelDemandToken {
                        await self.demandCoordinator.release(staleToken)
                    }
                    self.panelDemandToken = token
                    self.refreshNetworkMetadata()
                    self.refreshBatteryHardwareSnapshot()
                    self.refreshHardwareProbes()
                    self.triggerBluetoothScan()
                    self.startBuiltinBrightnessLiveSyncIfNeeded()
                    if self.currentScene.readsRunningMediaTrackInfo || self.currentScene.showsNowPlayingCapsule {
                        self.refreshNowPlayingMetadata()
                    }
                    if !self.currentScene.systemVitals.isSupported,
                       let cached = await self.systemVitalsProvider.cachedRecentSnapshot(maxAge: 300.0) {
                        guard self.panelVisibilityGeneration == gen,
                              self.statusController?.panel.isVisible == true else {
                            return
                        }
                        if !self.currentScene.systemVitals.isSupported {
                            self.currentScene.systemVitals = cached
                        }
                    }
                    self.refreshUI()
                } else {
                    self.statusController?.clearHoverPreviewStateIfPanelsHidden()
                    self.stopBuiltinBrightnessLiveSync()
                    let existing = self.panelDemandToken
                    self.panelDemandToken = nil
                    if let existing {
                        await self.demandCoordinator.release(existing)
                    }
                    self.viewModel.liveBytesInPerSec = 0
                    self.viewModel.liveBytesOutPerSec = 0
                }
            }
        }

        // 菜单栏悬停滚轮调节音量（支持方向反转）
        controller.dualLayerView.onScrollWheelDelta = { [weak self] deltaY, precise in
            guard let self, self.currentScene.enablesScrollWheelVolumeControl else { return }
            let directedDelta = self.currentScene.invertsScrollWheelVolumeDirection ? -deltaY : deltaY
            Task { @MainActor in
                let snap = await self.audioProvider.applyScrollWheelDelta(
                    scrollingDeltaY: directedDelta,
                    hasPreciseScrollingDeltas: precise,
                    writeToHardware: true,
                    stepScalar: OmniAudioProvider.clampedStepScalar(
                        percent: self.currentScene.scrollWheelStepPercent
                    )
                )
                if snap.volume > 0.01 && !snap.isMuted {
                    self.lastNonZeroOutputVolume = snap.volume
                }
                self.currentScene.masterVolume = snap.volume
                self.currentScene.isMuted = snap.isMuted
                if self.currentScene.playsScrollWheelFeedbackSound {
                    OmniSystemHardwareBridge.playVolumeFeedbackTick()
                }
                self.presentVolumeLiveHUDIfNeeded(volume: snap.volume, isMuted: snap.isMuted)
                self.refreshUI()
            }
        }

        controller.onShouldInterceptLeftClick = { [weak self] in
            guard let self else { return false }
            if self.viewModel.showsOnboarding {
                self.statusController?.panel.dismissPanel()
                self.settingsWindowController?.showOnboarding()
                return true
            }
            return false
        }

        controller.onToggleAwakeQuickAction = { [weak self] in
            guard let self else { return }
            self.toggleAwake(mode: self.currentScene.awakeMode, duration: self.currentScene.awakeSelectedDuration)
        }
        controller.onToggleMicMuteQuickAction = { [weak self] in
            self?.viewModel.onToggleInputMute()
        }
        controller.onToggleOutputMuteQuickAction = { [weak self] in
            self?.viewModel.onToggleMute()
        }
        controller.onToggleWiFiQuickAction = { [weak self] in
            guard let self else { return }
            let target = !self.currentScene.wifiPowerOn
            self.viewModel.onToggleWiFiPower(target)
        }
        controller.onRefreshAllQuickAction = { [weak self] in
            guard let self else { return }
            self.refreshNetworkMetadata()
            self.refreshBatteryHardwareSnapshot()
            self.refreshHardwareProbes()
            self.viewModel.onRefreshSystemVitals()
            self.viewModel.showToast(OmniL10n.tr("toast.refreshedAll"))
        }
        controller.onPresentVitalsDetailsRequested = { [weak self] in
            guard let self else { return }
            self.lastOpenedViaNonPrimaryCapsule = true
            self.viewModel.vitalsFocusSection = .cpu
            self.viewModel.vitalsFocusToken = UUID()
            self.viewModel.route = .systemVitalsDetails
            self.syncPanelDesignSize(
                for: self.viewModel.route,
                resizeIfVisible: self.statusController?.panel.isVisible == true
            )
            self.viewModel.onRefreshSystemVitals()
        }
        controller.onPresentAudioDetailsRequested = { [weak self] in
            guard let self else { return }
            self.lastOpenedViaNonPrimaryCapsule = true
            self.viewModel.route = .audioDetails
            self.syncPanelDesignSize(
                for: self.viewModel.route,
                resizeIfVisible: self.statusController?.panel.isVisible == true
            )
        }
        controller.onShouldDismissVitalsIfAlreadyActive = { [weak self] in
            self?.viewModel.route == .systemVitalsDetails
        }
        controller.onCapsuleActivated = { [weak self] kind in
            guard let self else { return }
            self.lastOpenedViaNonPrimaryCapsule = true
            switch kind {
            case .cpu, .vitals:
                self.viewModel.vitalsFocusSection = .cpu
                self.viewModel.vitalsFocusToken = UUID()
                self.viewModel.route = .systemVitalsDetails
                self.viewModel.onRefreshSystemVitals()
            case .gpu, .fps:
                self.viewModel.vitalsFocusSection = .gpu
                self.viewModel.vitalsFocusToken = UUID()
                self.viewModel.route = .systemVitalsDetails
                self.viewModel.onRefreshSystemVitals()
            case .memory:
                self.viewModel.vitalsFocusSection = .memory
                self.viewModel.vitalsFocusToken = UUID()
                self.viewModel.route = .systemVitalsDetails
                self.viewModel.onRefreshSystemVitals()
            case .temperature:
                self.viewModel.vitalsFocusSection = .temperature
                self.viewModel.vitalsFocusToken = UUID()
                self.viewModel.route = .systemVitalsDetails
                self.viewModel.onRefreshSystemVitals()
            case .disk:
                self.viewModel.vitalsFocusSection = .disk
                self.viewModel.vitalsFocusToken = UUID()
                self.viewModel.route = .systemVitalsDetails
                self.viewModel.onRefreshSystemVitals()
            case .network:
                self.viewModel.route = (self.currentScene.activeInterfaceType == .ethernet) ? .ethernetDetails : .wifiDetails
                self.refreshNetworkMetadata()
            case .power:
                self.viewModel.route = .batteryDetails
                self.viewModel.onRefreshBatteryDetails()
            case .nowPlaying:
                if !self.currentScene.readsRunningMediaTrackInfo {
                    self.currentScene.readsRunningMediaTrackInfo = true
                    self.syncVitalsAndClipboardActivation()
                }
                self.viewModel.selectedTab = .dashboard
                self.viewModel.route = .nowPlayingDetails
                self.refreshNowPlayingMetadata()
            case .plugin:
                self.viewModel.selectedTab = .dashboard
                self.viewModel.route = .pluginDetails
                self.refreshLocalIconPluginNow(showToast: false)
            case .workBreak:
                self.viewModel.selectedTab = .dashboard
                self.viewModel.route = .workBreakDetails
                break
            case .clipboard, .focusMic, .primary:
                return
            }
            self.syncPanelDesignSize(
                for: self.viewModel.route,
                resizeIfVisible: self.statusController?.panel.isVisible == true
            )
        }
        controller.onShouldDismissForCapsule = { [weak self] kind in
            guard let self else { return false }
            switch kind {
            case .cpu, .vitals:
                return self.viewModel.route == .systemVitalsDetails && self.viewModel.vitalsFocusSection == .cpu
            case .gpu, .fps:
                return self.viewModel.route == .systemVitalsDetails && self.viewModel.vitalsFocusSection == .gpu
            case .memory:
                return self.viewModel.route == .systemVitalsDetails && self.viewModel.vitalsFocusSection == .memory
            case .temperature:
                return self.viewModel.route == .systemVitalsDetails && self.viewModel.vitalsFocusSection == .temperature
            case .disk:
                return self.viewModel.route == .systemVitalsDetails && self.viewModel.vitalsFocusSection == .disk
            case .network:
                return self.viewModel.route == .wifiDetails || self.viewModel.route == .ethernetDetails
            case .power:
                return self.viewModel.route == .batteryDetails
            case .nowPlaying:
                return self.viewModel.route == .nowPlayingDetails
            case .plugin:
                return self.viewModel.route == .pluginDetails
            case .workBreak:
                return self.viewModel.route == .workBreakDetails
            case .clipboard, .focusMic, .primary:
                return false
            }
        }
        controller.onIsSummaryRouteActive = { [weak self] in
            self?.viewModel.route == .summary
        }
        controller.onPresentSummaryRequested = { [weak self] in
            guard let self else { return }
            let panelWasVisible = (self.statusController?.panel.isVisible == true)
            if !self.currentScene.remembersLastPanelRoute || self.lastOpenedViaNonPrimaryCapsule || panelWasVisible {
                if !panelWasVisible || self.viewModel.route != .summary {
                    self.viewModel.route = .summary
                }
            }
            self.lastOpenedViaNonPrimaryCapsule = false
            self.syncPanelDesignSize(
                for: self.viewModel.route,
                resizeIfVisible: panelWasVisible
            )
        }
        controller.onOpenSettingsRequested = { [weak self] in
            self?.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
            self?.triggerAutoAppleIntelligenceProbeIfNeeded()
            self?.settingsWindowController?.showSettings(initialTab: nil)
        }
        controller.onOpenIconGuideRequested = { [weak self] in
            self?.settingsWindowController?.showIconGuide()
        }
        controller.onClipboardPanelWillOpen = { [weak self] in
            guard let self else { return }
            self.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
            if let frontmost = NSWorkspace.shared.frontmostApplication,
               frontmost.bundleIdentifier != Bundle.main.bundleIdentifier {
                self.previousFrontmostApp = frontmost
            }
            self.clipboardMonitor.setEnabled(true)
            self.refreshAccessibilityTrustStatus()
        }
        controller.onToggleClipboardPauseQuickAction = { [weak self] ignoreNextOnly in
            guard let self else { return }
            self.clipboardMonitor.togglePause(ignoreOnlyNextEvent: ignoreNextOnly)
            let key: String
            if !self.clipboardMonitor.isPaused {
                key = "toast.clipboardResumed"
            } else {
                key = ignoreNextOnly ? "toast.clipboardIgnoreNext" : "toast.clipboardPaused"
            }
            self.viewModel.showToast(OmniL10n.tr(key))
        }
        controller.onResolveFrontmostWindowFrame = { [weak self] in
            self?.resolveFrontmostApplicationWindowFrame()
        }

        refreshNetworkMetadata()
        refreshBatteryHardwareSnapshot()
        refreshHardwareProbes()
        refreshUI()

        _ = presentOnboardingIfNeeded()
        NSLog("Torus (环枢状态台) v1.1.0 已就绪")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if viewModel.showsOnboarding {
            statusController?.panel.dismissPanel()
            settingsWindowController?.showOnboarding()
            return true
        }
        if let panel = statusController?.panel {
            if panel.isVisible {
                panel.dismissPanel()
            } else if currentScene.iconPlacement == .dock || statusController?.statusItem.isVisible == false {
                panel.presentAnchoredToDock()
            } else {
                statusController?.presentPanelOnStartup()
            }
        }
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu(title: "Torus")
        let togglePanelItem = NSMenuItem(
            title: OmniL10n.tr(statusController?.panel.isVisible == true ? "menu.dock.hidePanel" : "menu.dock.showPanel"),
            action: #selector(handleDockMenuTogglePanel),
            keyEquivalent: ""
        )
        togglePanelItem.target = self
        menu.addItem(togglePanelItem)

        menu.addItem(.separator())

        let awakeItem = NSMenuItem(
            title: OmniL10n.tr("menu.awakeToggle"),
            action: #selector(handleDockMenuToggleAwake),
            keyEquivalent: ""
        )
        awakeItem.target = self
        menu.addItem(awakeItem)

        let muteItem = NSMenuItem(
            title: OmniL10n.tr("menu.muteToggle"),
            action: #selector(handleDockMenuToggleOutputMute),
            keyEquivalent: ""
        )
        muteItem.target = self
        menu.addItem(muteItem)

        let micItem = NSMenuItem(
            title: OmniL10n.tr("menu.micMuteToggle"),
            action: #selector(handleDockMenuToggleMicMute),
            keyEquivalent: ""
        )
        micItem.target = self
        menu.addItem(micItem)

        let refreshItem = NSMenuItem(
            title: OmniL10n.tr("menu.refreshStatus"),
            action: #selector(handleDockMenuRefreshAll),
            keyEquivalent: ""
        )
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: OmniL10n.tr("menu.settings"),
            action: #selector(handleDockMenuOpenSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let guideItem = NSMenuItem(
            title: OmniL10n.tr("menu.iconGuide"),
            action: #selector(handleDockMenuOpenIconGuide),
            keyEquivalent: ""
        )
        guideItem.target = self
        menu.addItem(guideItem)
        return menu
    }

    @objc private func handleDockMenuTogglePanel() {
        _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
    }

    @objc private func handleDockMenuToggleAwake() {
        toggleAwake(mode: currentScene.awakeMode, duration: currentScene.awakeSelectedDuration)
    }

    @objc private func handleDockMenuToggleOutputMute() {
        viewModel.onToggleMute()
    }

    @objc private func handleDockMenuToggleMicMute() {
        viewModel.onToggleInputMute()
    }

    @objc private func handleDockMenuRefreshAll() {
        refreshNetworkMetadata()
        refreshBatteryHardwareSnapshot()
        refreshHardwareProbes()
        viewModel.onRefreshSystemVitals()
    }

    @objc private func handleDockMenuOpenSettings() {
        viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
        triggerAutoAppleIntelligenceProbeIfNeeded()
        settingsWindowController?.showSettings(initialTab: nil)
    }

    @objc private func handleDockMenuOpenIconGuide() {
        settingsWindowController?.showIconGuide()
    }

    func applicationWillTerminate(_ notification: Notification) {
        chargingAnimationTask?.cancel()
        chargingAnimationTask = nil
        nowPlayingMarqueeTask?.cancel()
        nowPlayingMarqueeTask = nil
        appActivateNowPlayingTask?.cancel()
        appActivateNowPlayingTask = nil
        panelSizeCancellables.removeAll()
        periodicRefreshTask?.cancel()
        scanTimeoutTask?.cancel()
        hardwareSnapshotTask?.cancel()
        builtinBrightnessSyncTask?.cancel()
        builtinBrightnessSyncTask = nil
        localPluginTimer?.invalidate()
        localPluginTimer = nil
        nowPlayingTimer?.invalidate()
        nowPlayingTimer = nil
        for task in activeWorkflowTasks.values {
            task.cancel()
        }
        activeWorkflowTasks.removeAll()
        privacyIndicatorMonitor.stop()
        screenshotWatcher.stop()
        pinnedOverlayController.closeAll()
        activeScanToken &+= 1
        scanWorker.deactivate()
        clipboardMonitor.handleApplicationWillTerminate()
        OmniGlobalHotKeyManager.shared.unregisterAll()
        CGDisplayRestoreColorSyncSettings()
        if (currentScene.hardwareChargeLimitEnabled || currentScene.hardwareChargeLimitStatus.chargingInhibited),
           OmniPrivilegedHelperManager.shared.refreshStatus().isReadyForXPC {
            let sem = DispatchSemaphore(value: 0)
            Task.detached(priority: .userInitiated) {
                _ = await OmniPrivilegedHelperManager.shared.setChargeLimitControl(inhibitCharging: false, targetPercent: 100)
                sem.signal()
            }
            _ = sem.wait(timeout: .now() + 0.5)
        }
        let awk = awakeProvider
        Task {
            await awk.disengage()
        }
        powerSourceMonitor.stop()
        displayObserver.stop()
        coreAudioMonitor.stop()
        statusController?.invalidate()
        if let observer = inputSourceObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            inputSourceObserver = nil
        }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for obs in workspaceAutomationObservers {
            workspaceCenter.removeObserver(obs)
        }
        workspaceAutomationObservers.removeAll()
        if let monitor = globalFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            globalFlagsMonitor = nil
        }
        if let monitor = localFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            localFlagsMonitor = nil
        }
        OmniWiFiPathMonitor.shared.stop()
        for task in streamTasks { task.cancel() }
    }

    func applyActivationPolicyForCurrentState(needsOnboarding: Bool) {
        let shouldShowDock = needsOnboarding || (currentScene.iconPlacement != .menuBar)
        NSApp.setActivationPolicy(shouldShowDock ? .regular : .accessory)
    }

    @discardableResult
    func presentOnboardingIfNeeded() -> Bool {
        bluetoothAccessUnlocked = hasPersistedOnboardingCompletion && bluetoothAuthorizer.authorization.isGranted
        let needsOnboarding = OmniOnboardingGate.shouldPresentOnboarding(
            hasCompletedOnboarding: hasPersistedOnboardingCompletion,
            bluetoothGranted: bluetoothAuthorizer.authorization.isGranted,
            wifiLocationGranted: locationAuthorizer.authorization.isUsableForWiFiScan,
            hasReceivedLocationStatus: locationAuthorizer.hasReceivedInitialAuthorization,
            dismissedInCurrentSession: hasDismissedOnboardingInCurrentSession
        )
        guard needsOnboarding else { return false }
        viewModel.showsOnboarding = true
        applyActivationPolicyForCurrentState(needsOnboarding: true)
        statusController?.panel.dismissPanel()
        settingsWindowController?.showOnboarding()
        return true
    }

    func syncChargingAnimationState() {
        let shouldAnimate = currentScene.isCharging
            && currentScene.showsChargingAnimation
            && currentScene.usesStatusBasedArcColor
            && !isDisplayAsleep
        if shouldAnimate {
            guard chargingAnimationTask == nil else { return }
            chargingAnimationTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    guard !Task.isCancelled, let self else { return }
                    guard self.currentScene.isCharging,
                          self.currentScene.showsChargingAnimation,
                          self.currentScene.usesStatusBasedArcColor,
                          !self.isDisplayAsleep else {
                        break
                    }
                    self.liveChargingAnimationPhase = self.liveChargingAnimationPhase < 0.5 ? 1.0 : 0.0
                    self.renderStatusbarWithLiveState(skipDockUpdate: true)
                }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.chargingAnimationTask = nil
                    if self.liveChargingAnimationPhase != 0 {
                        self.liveChargingAnimationPhase = 0
                        self.renderStatusbarWithLiveState(skipDockUpdate: true)
                    }
                }
            }
        } else {
            chargingAnimationTask?.cancel()
            chargingAnimationTask = nil
            if liveChargingAnimationPhase != 0 {
                liveChargingAnimationPhase = 0
                renderStatusbarWithLiveState(skipDockUpdate: true)
            }
        }
    }

    func applyPanelSizePreset(_ preset: OmniPanelSizePreset) {
        syncPanelDesignSizeForCurrentRoute(resizeIfVisible: statusController?.panel.isVisible == true)
    }

    func setupPanelRouteSizeObservers() {
        panelSizeCancellables.removeAll()
        viewModel.$route
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] newRoute in
                guard let self else { return }
                let isVisible = self.statusController?.panel.isVisible == true
                self.syncPanelDesignSize(for: newRoute, resizeIfVisible: isVisible)
            }
            .store(in: &panelSizeCancellables)

        viewModel.$selectedTab
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] newTab in
                guard let self, self.viewModel.route == .summary else { return }
                let isVisible = self.statusController?.panel.isVisible == true
                self.syncPanelDesignSize(for: self.viewModel.route, selectedTab: newTab, resizeIfVisible: isVisible)
            }
            .store(in: &panelSizeCancellables)
    }

    func syncPanelDesignSizeForCurrentRoute(resizeIfVisible: Bool) {
        syncPanelDesignSize(for: nil, selectedTab: nil, resizeIfVisible: resizeIfVisible)
    }

    func syncPanelDesignSize(
        for route: OmniPanelRoute? = nil,
        selectedTab: OmniConsoleView.ConsoleTab? = nil,
        resizeIfVisible: Bool
    ) {
        guard let panel = statusController?.panel else { return }
        let resolvedRoute = route ?? viewModel.route
        let resolvedTab = selectedTab ?? viewModel.selectedTab
        let targetSize = OmniPanelSizeResolver.designSize(
            for: resolvedRoute,
            preset: currentScene.panelSizePreset,
            isCustomizingTab: resolvedTab == .slotAndSettings,
            readsRunningMediaTrackInfo: currentScene.readsRunningMediaTrackInfo
        )
        let targetScreen = statusController?.statusItem.button?.window?.screen ?? panel.screen ?? NSScreen.main
        if resizeIfVisible && panel.isVisible {
            panel.updateDesignSize(targetSize, anchoredToTop: true, screen: targetScreen)
        } else {
            panel.designSize = targetSize
            panel.syncContentSizeToDesign(screen: targetScreen)
            panel.applyRoundedContentMask()
        }
    }

    func syncNowPlayingMarqueeAnimationState() {
        let iconPt = CGFloat(max(16.0, min(26.0, currentScene.iconSizePt)))
        let hasMetadata = currentScene.nowPlaying.hasMetadata
        let slotW = OmniStatusBarStripLayout.slotWidth(
            for: .nowPlaying,
            iconSizePt: iconPt,
            nowPlayingHasMetadata: hasMetadata
        )
        let metrics = OmniWidgetRenderer.nowPlayingMarqueeMetrics(
            size: CGSize(width: slotW, height: iconPt),
            scene: currentScene
        )
        let trackKey = "\(currentScene.nowPlaying.title)||\(currentScene.nowPlaying.artist)||\(Int(iconPt))"
        if trackKey != marqueeTrackKey {
            marqueeTrackKey = trackKey
            marqueeStartTime = Date()
            liveNowPlayingMarqueeOffsetPt = 0
        }
        let shouldAnimate = currentScene.showsNowPlayingCapsule
            && currentScene.iconPlacement != .dock
            && !isDisplayAsleep
            && hasMetadata
            && currentScene.nowPlaying.isPlaying
            && metrics.overflow > 1.0

        guard shouldAnimate else {
            nowPlayingMarqueeTask?.cancel()
            nowPlayingMarqueeTask = nil
            if liveNowPlayingMarqueeOffsetPt != 0 {
                liveNowPlayingMarqueeOffsetPt = 0
                renderStatusbarWithLiveState(skipDockUpdate: true)
            }
            return
        }
        guard nowPlayingMarqueeTask == nil else { return }
        nowPlayingMarqueeTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard !Task.isCancelled, let self else { return }
                let curIconPt = CGFloat(max(16.0, min(26.0, self.currentScene.iconSizePt)))
                let curHasMetadata = self.currentScene.nowPlaying.hasMetadata
                let curSlotW = OmniStatusBarStripLayout.slotWidth(
                    for: .nowPlaying,
                    iconSizePt: curIconPt,
                    nowPlayingHasMetadata: curHasMetadata
                )
                let curMetrics = OmniWidgetRenderer.nowPlayingMarqueeMetrics(
                    size: CGSize(width: curSlotW, height: curIconPt),
                    scene: self.currentScene
                )
                guard self.currentScene.showsNowPlayingCapsule,
                      self.currentScene.iconPlacement != .dock,
                      !self.isDisplayAsleep,
                      curHasMetadata,
                      self.currentScene.nowPlaying.isPlaying,
                      curMetrics.overflow > 1.0 else {
                    break
                }
                let elapsed = Date().timeIntervalSince(self.marqueeStartTime)
                let nextOffset = OmniMarqueeOffsetCalculator.pingPongOffset(
                    textWidth: Double(curMetrics.textWidth),
                    viewportWidth: Double(curMetrics.viewportWidth),
                    elapsedSeconds: elapsed
                )
                if abs(nextOffset - self.liveNowPlayingMarqueeOffsetPt) >= 0.35 {
                    self.liveNowPlayingMarqueeOffsetPt = nextOffset
                    self.renderStatusbarWithLiveState(skipDockUpdate: true)
                }
            }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.nowPlayingMarqueeTask = nil
                if self.liveNowPlayingMarqueeOffsetPt != 0 {
                    self.liveNowPlayingMarqueeOffsetPt = 0
                    self.renderStatusbarWithLiveState(skipDockUpdate: true)
                }
            }
        }
    }

    func refreshUI() {
        syncChargingAnimationState()
        syncNowPlayingMarqueeAnimationState()
        let statusChanged = (currentScene != lastRenderedStatusScene)
        let panelVisible = (statusController?.panel.isVisible == true)
        let shouldPublishToViewModel = panelVisible
            ? (currentScene != viewModel.scene)
            : currentScene.differsBeyondHighFrequencyTelemetry(from: viewModel.scene)

        guard statusChanged || shouldPublishToViewModel else { return }

        if shouldPublishToViewModel {
            viewModel.scene = currentScene
        }
        if statusChanged {
            lastRenderedStatusScene = currentScene
            syncPanelNativeGlassBackdrop()
            renderStatusbarWithLiveState()
            persistAppearanceIfChanged()
            evaluateAutomationRulesIfNeeded()
            evaluateDeskProfileAutoApplyIfNeeded()
        }
    }

    func syncPanelNativeGlassBackdrop(for explicitPanel: OmniAnchoredPanel? = nil) {
        let targetPanel = explicitPanel ?? statusController?.panel
        targetPanel?.openAnimation = currentScene.panelOpenAnimation

        let usesSmokedDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: currentScene.panelBackdropStyle,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
        let resolvedAppearance = usesSmokedDarkGlass
            ? NSAppearance(named: .darkAqua)
            : OmniSystemAppearance.current().nsAppearance

        if let targetPanel, targetPanel.appearance != resolvedAppearance {
            targetPanel.appearance = resolvedAppearance
        }
        if let clipPanel = clipboardPanel, clipPanel.appearance != resolvedAppearance {
            clipPanel.appearance = resolvedAppearance
        }
        settingsWindowController?.syncWindowAppearance(backdropStyle: currentScene.panelBackdropStyle)
        if let updateWin = updateWindowController?.window, updateWin.appearance != resolvedAppearance {
            updateWin.appearance = resolvedAppearance
        }
    }

    func renderStatusbarWithLiveState(skipDockUpdate: Bool = false) {
        var s = currentScene
        s.bytesInPerSec = liveBytesInPerSec
        s.bytesOutPerSec = liveBytesOutPerSec
        s.chargingAnimationPhase = liveChargingAnimationPhase
        let recentCopy: String? = (s.showsClipboardCapsule && s.clipboardPreferences.showRecentCopyInMenuBar)
            ? clipboardMonitor.entries.first?.displayTitle(showSpecialSymbols: false)
            : nil
        statusController?.render(
            scene: s,
            skipDockUpdate: skipDockUpdate,
            isClipboardPaused: clipboardMonitor.isPaused,
            clipboardIgnoresNextOnly: clipboardMonitor.ignoresOnlyNextEvent,
            clipboardRecentCopyText: recentCopy,
            nowPlayingMarqueeOffsetPt: CGFloat(liveNowPlayingMarqueeOffsetPt)
        )
        statusController?.syncFocusTimerStatusItem(snapshot: s.focusTimer)
    }

    @objc private func openSettingsFromMainMenu(_ sender: Any?) {
        viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
        triggerAutoAppleIntelligenceProbeIfNeeded()
        settingsWindowController?.showSettings(initialTab: nil)
    }

    private func installStandardMainMenu() {
        let mainMenu = NSMenu()

        // 1. App 菜单
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(
            title: OmniL10n.tr("console.footer.settings"),
            action: #selector(openSettingsFromMainMenu(_:)),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: OmniL10n.tr("menu.hide"),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthersItem = appMenu.addItem(
            withTitle: OmniL10n.tr("menu.hideOthers"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(
            withTitle: OmniL10n.tr("menu.showAll"),
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: OmniL10n.tr("console.footer.quit"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. File 菜单（⌘W 关闭当前聚焦窗口）
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(
            withTitle: OmniL10n.tr("menu.closeWindow"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // 3. Edit 菜单（保证 ⌘Z/⌘X/⌘C/⌘V/⌘A 走响应链生效）
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: OmniL10n.tr("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = editMenu.addItem(
            withTitle: OmniL10n.tr("menu.redo"),
            action: Selector(("redo:")),
            keyEquivalent: "Z"
        )
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: OmniL10n.tr("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: OmniL10n.tr("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: OmniL10n.tr("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: OmniL10n.tr("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 4. Window 菜单（⌘M 最小化）
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(
            withTitle: OmniL10n.tr("menu.minimize"),
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    func refreshAccessibilityTrustStatus() {
        #if canImport(ApplicationServices)
        let trusted = AXIsProcessTrusted()
        #else
        let trusted = false
        #endif
        if viewModel.isAccessibilityTrusted != trusted {
            viewModel.isAccessibilityTrusted = trusted
        }
    }
}
#endif
