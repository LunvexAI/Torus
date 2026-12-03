import Foundation
import TorusCore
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
    /// 用户是否已在引导页或显式蓝牙操作中同意读取蓝牙
    var bluetoothAccessUnlocked = false

    // 状态栏实时渲染缓存：仅命令式传递给 AppKit 状态栏图标，不触发 SwiftUI 整面板重算
    var liveBytesInPerSec: UInt64 = 0
    var liveBytesOutPerSec: UInt64 = 0
    var liveChargingAnimationPhase: Double = 0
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
    var globalFlagsMonitor: Any?
    var localFlagsMonitor: Any?
    var lastCapsLockState: Bool = OmniSystemHardwareBridge.isCapsLockEnabled()
    var pendingImportDocument: OmniSettingsTransferDocument?
    var undoImportPreferencesSnapshot: OmniPreferencesStore.Preferences?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 启动前应用用户保存的应用级外观，避免卡死在旧的全局开关上
        OmniSystemAppearance.current().apply()

        OmniWiFiPathMonitor.shared.start()
        startPeriodicWiFiRefresh()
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
        powerSourceMonitor.start()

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
                        self.refreshUI()
                    }
                }
            }
        }
        displayObserver.start()

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                NSApp.applicationIconImage = OmniWidgetRenderer.renderDockIcon(scene: self.currentScene, pixelSize: 128)
                NSApp.dockTile.display()
            }
        }

        let workspace = NSWorkspace.shared.notificationCenter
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
                }
                self.refreshBatteryHardwareSnapshot()
                self.refreshDisplayCompanionAndBuiltinBrightness()
                self.syncChargingAnimationState()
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
        self.panel = anchoredPanel
        self.clipboardPanel = standaloneClipboardPanel
        self.statusController = controller
        self.settingsWindowController = settingsController

        bindViewModelCallbacks()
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
                self.bluetoothAuthorizer.refreshFromSystem()
                self.currentScene.bluetoothAuthorization = self.bluetoothAuthorizer.authorization
                self.currentScene.wifiScanState.locationAuthorization = self.locationAuthorizer.authorization
                self.currentScene.wifiScanState.locationServicesEnabled = self.locationAuthorizer.locationServicesEnabled
                if self.bluetoothAuthorizer.authorization.isGranted {
                    self.bluetoothAccessUnlocked = true
                }
                self.refreshAccessibilityTrustStatus()
                self.currentScene.privilegedHelperStatus = OmniPrivilegedHelperManager.shared.refreshStatus()
                self.refreshUI()
                self.settingsWindowController?.resurfaceIfVisible()
            }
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
        anchoredPanel.contentView = consoleHostingView
        anchoredPanel.syncContentSizeToDesign()
        anchoredPanel.applyRoundedContentMask()

        standaloneClipboardPanel.setRootContent(OmniClipboardPanelView(viewModel: viewModel))
        standaloneClipboardPanel.onVisibilityChanged = { [weak self] isVisible in
            guard let self else { return }
            self.viewModel.isClipboardPanelVisible = isVisible
            if !isVisible {
                self.viewModel.clipboardSlideoutExpanded = false
                self.viewModel.clipboardEditingEntry = nil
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
        viewModel.isClipboardPaused = clipboardMonitor.isPaused
        viewModel.clipboardIgnoresOnlyNextEvent = clipboardMonitor.ignoresOnlyNextEvent
        viewModel.clipboardPasteStack = clipboardMonitor.pasteStack
        viewModel.clipboardStorageByteSize = clipboardMonitor.storageByteSize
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
            await awkProvider.setFailsafeThreshold(percent: loadedPrefs.failsafeBatteryThresholdPercent)
            await alertCoord.updateThreshold(loadedPrefs.lowBatteryPeripheralAlertThresholdPercent)
            await ddc.setExternalDisplayBackendMode(loadedPrefs.appearance.externalDisplayBackendMode)
            let helperStatus = OmniPrivilegedHelperManager.shared.refreshStatus()
            let powerModes = await OmniPrivilegedHelperManager.shared.refreshPowerModesViaXPC()

            await MainActor.run {
                self.currentScene.privilegedHelperStatus = helperStatus
                self.currentScene.highPowerModeSupported = powerModes.highPowerModeSupported
                self.currentScene.isLowPowerModeEnabled = powerModes.lowPowerMode
                self.currentScene.isHighPowerModeEnabled = powerModes.highPowerMode
                self.currentScene.isClamshellSleepDisabled = powerModes.supported ? powerModes.disableSleep : false
                self.viewModel.powerHelperLastError = OmniPrivilegedHelperManager.shared.lastErrorMessage
                self.currentScene.slotMapping = loadedPrefs.slotMapping
                self.currentScene.failsafeThresholdPercent = loadedPrefs.failsafeBatteryThresholdPercent
                OmniL10n.overrideLanguage = loadedPrefs.preferredLanguage
                loadedPrefs.appearance.apply(to: &self.currentScene)
                self.hasPersistedOnboardingCompletion = loadedPrefs.hasCompletedOnboarding
                self.lastPersistedAppearance = loadedPrefs.appearance
                self.hasLoadedInitialPreferences = true
                self.applyPanelSizePreset(self.currentScene.panelSizePreset)
                self.currentScene.popupSectionOrder = OmniPopupSectionOrder.normalized(loadedPrefs.popupSectionOrderRawValues)
                if loadedPrefs.enabledPopupSectionRawValues.isEmpty {
                    self.currentScene.enabledPopupSections = OmniPopupSection.allCases
                } else {
                    var seen = Set<OmniPopupSection>()
                    let restored = loadedPrefs.enabledPopupSectionRawValues
                        .compactMap { OmniPopupSection(rawValue: $0) }
                        .filter { seen.insert($0).inserted }
                    self.currentScene.enabledPopupSections = restored.isEmpty ? OmniPopupSection.allCases : restored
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

            _ = await coordinator.onDemandChanged { level in
                await netProvider.activate(demand: level)
                await audProvider.activate(demand: level)
                await batProvider.activate(demand: level)
                await awkProvider.activate(demand: level)
                await ddc.activate(demand: level)
                await vitalsProvider.activate(demand: level)
            }
            let slotToken = await coordinator.syncSlotMapping(
                loadedPrefs.slotMapping,
                requiresNetworkCapsule: loadedPrefs.appearance.showsNetworkCapsule,
                existingSlotToken: nil
            )
            let hwAudio = await audProvider.syncFromHardware()
            let displays = await ddc.refreshTopology()
            let ddcGenerationAtRequest = await MainActor.run { self.ddcWriteGeneration }
            await MainActor.run {
                self.backgroundSlotToken = slotToken
                if hwAudio.volume > 0.01 && !hwAudio.isMuted {
                    self.lastNonZeroOutputVolume = hwAudio.volume
                }
                self.currentScene.masterVolume = hwAudio.volume
                self.currentScene.isMuted = hwAudio.isMuted
                self.currentScene.currentOutputDeviceName = hwAudio.outputDeviceName
                self.currentScene.isBluetoothAudioOutputActive = hwAudio.isBluetoothOutput
                if self.ddcWriteGeneration == ddcGenerationAtRequest {
                    self.currentScene.ddcDisplays = displays
                }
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
        coreAudioMonitor.start()

        // 键盘输入法切换通知 + 仅过滤 CapsLock 位翻转监听
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshInputSourceSnapshot()
                self.refreshUI()
            }
        }
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let nextCaps = event.modifierFlags.contains(.capsLock)
            Task { @MainActor [weak self] in
                guard let self, nextCaps != self.lastCapsLockState else { return }
                self.lastCapsLockState = nextCaps
                self.refreshInputSourceSnapshot(capsLockOverride: nextCaps)
                self.refreshUI()
            }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let nextCaps = event.modifierFlags.contains(.capsLock)
            Task { @MainActor [weak self] in
                guard let self, nextCaps != self.lastCapsLockState else { return }
                self.lastCapsLockState = nextCaps
                self.refreshInputSourceSnapshot(capsLockOverride: nextCaps)
                self.refreshUI()
            }
            return event
        }

        // 面板展开/收起生命周期与按需采样令牌联动
        anchoredPanel.onPanelVisibilityChanged = { [weak self] isVisible in
            guard let self else { return }
            self.panelVisibilityGeneration &+= 1
            let gen = self.panelVisibilityGeneration
            Task { @MainActor in
                if isVisible {
                    self.hasPanelEverBeenPresented = true
                    self.viewModel.liveBytesInPerSec = self.liveBytesInPerSec
                    self.viewModel.liveBytesOutPerSec = self.liveBytesOutPerSec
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
            self?.viewModel.vitalsFocusSection = .cpu
            self?.viewModel.vitalsFocusToken = UUID()
            self?.viewModel.route = .systemVitalsDetails
            self?.viewModel.onRefreshSystemVitals()
        }
        controller.onShouldDismissVitalsIfAlreadyActive = { [weak self] in
            self?.viewModel.route == .systemVitalsDetails
        }
        controller.onCapsuleActivated = { [weak self] kind in
            guard let self else { return }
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
            case .plugin:
                self.settingsWindowController?.showSettings(initialTab: .iconsAndCapsules)
            case .clipboard, .focusMic, .primary:
                break
            }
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
            case .clipboard, .focusMic, .plugin, .primary:
                return false
            }
        }
        controller.onPresentSummaryRequested = { [weak self] in
            guard let self else { return }
            if !self.currentScene.remembersLastPanelRoute {
                if self.statusController?.panel.isVisible == false || self.viewModel.route == .systemVitalsDetails {
                    self.viewModel.route = .summary
                }
            } else if self.statusController?.panel.isVisible == true && self.viewModel.route == .systemVitalsDetails {
                self.viewModel.route = .summary
            }
        }
        controller.onOpenSettingsRequested = { [weak self] in
            self?.settingsWindowController?.showSettings(initialTab: nil)
        }
        controller.onOpenIconGuideRequested = { [weak self] in
            self?.settingsWindowController?.showIconGuide()
        }
        controller.onClipboardPanelWillOpen = { [weak self] in
            guard let self else { return }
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
        NSLog("Torus (环枢状态台) v1.0.0 已就绪")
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
        settingsWindowController?.showSettings(initialTab: nil)
    }

    @objc private func handleDockMenuOpenIconGuide() {
        settingsWindowController?.showIconGuide()
    }

    func applicationWillTerminate(_ notification: Notification) {
        chargingAnimationTask?.cancel()
        chargingAnimationTask = nil
        periodicRefreshTask?.cancel()
        scanTimeoutTask?.cancel()
        hardwareSnapshotTask?.cancel()
        builtinBrightnessSyncTask?.cancel()
        builtinBrightnessSyncTask = nil
        localPluginTimer?.invalidate()
        localPluginTimer = nil
        activeScanToken &+= 1
        scanWorker.deactivate()
        clipboardMonitor.handleApplicationWillTerminate()
        OmniGlobalHotKeyManager.shared.unregisterAll()
        CGDisplayRestoreColorSyncSettings()
        let awk = awakeProvider
        Task {
            await awk.disengage()
        }
        powerSourceMonitor.stop()
        displayObserver.stop()
        coreAudioMonitor.stop()
        statusController?.invalidate()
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
        guard let panel = statusController?.panel else { return }
        panel.designSize = NSSize(width: preset.designWidth, height: preset.designHeight)
        if panel.isVisible, let button = statusController?.statusItem.button {
            panel.syncContentSizeToDesign(screen: button.window?.screen ?? NSScreen.main)
            panel.applyRoundedContentMask()
            panel.anchor(to: button)
        } else {
            panel.syncContentSizeToDesign(screen: statusController?.statusItem.button?.window?.screen ?? NSScreen.main)
            panel.applyRoundedContentMask()
        }
    }

    func refreshUI() {
        syncChargingAnimationState()
        guard currentScene != viewModel.scene else { return }
        viewModel.scene = currentScene
        renderStatusbarWithLiveState()
        persistAppearanceIfChanged()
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
            clipboardRecentCopyText: recentCopy
        )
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
