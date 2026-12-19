import Foundation
import TorusCore
import TorusHardwareBridge
import TorusPowerHelperProtocol
#if canImport(AppKit)
import AppKit
#if canImport(IOKit.ps)
import IOKit.ps
#endif
#if canImport(Darwin)
import Darwin
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

/// SMC 功率流跨隔离边界值类型
private struct OmniSMCFlowSnapshot: Sendable {
    let supported: Bool
    let adapterInputWatts: Double
    let batteryChargeWatts: Double
    let systemLoadWatts: Double
    let backlightWatts: Double
    let portRails: [(channel: Int, volts: Double, amps: Double)]

    init(_ flow: omni_smc_power_flow_t) {
        supported = flow.supported
        adapterInputWatts = flow.adapter_input_watts
        batteryChargeWatts = flow.battery_charge_watts
        systemLoadWatts = flow.system_load_watts
        backlightWatts = flow.backlight_watts
        let rails = [
            (1, flow.has_port_rail.0, flow.port_volts.0, flow.port_amps.0),
            (2, flow.has_port_rail.1, flow.port_volts.1, flow.port_amps.1),
            (3, flow.has_port_rail.2, flow.port_volts.2, flow.port_amps.2),
            (4, flow.has_port_rail.3, flow.port_volts.3, flow.port_amps.3)
        ]
        portRails = rails.compactMap { channel, present, volts, amps in
            present ? (channel, volts, amps) : nil
        }
    }
}

private struct OmniAudioSnapshotBatch: Sendable {
    let outputs: [OmniAudioOutputDevice]
    let inputs: [OmniAudioInputDevice]
    let inputVolume: Double
    let inputMuted: Bool
    let currentInputName: String
    let isInputInUse: Bool
    let hardwareAudio: OmniAudioSnapshot?
}

private struct OmniNetworkMetadataBatch: Sendable {
    let physicalIPv4ByInterface: [String: String]
    let ethernetLinkDetails: OmniNetworkLinkDetails?
    let primaryEthernetIFName: String?
    let vpnDetails: OmniVPNProxyDetails
}

// MARK: - 硬件探针同步、低电量熔断、外设告警与 Wi-Fi 扫描调度
extension OmniAppDelegate {
    func refreshUpcomingMeetingsIfEnabled() {
        let auth = calendarProvider.currentAuthorizationState()
        viewModel.calendarAuthState = auth
        guard currentScene.showsUpcomingMeetings, auth == .authorized else {
            if !currentScene.upcomingMeetings.isEmpty {
                currentScene.upcomingMeetings = []
            }
            return
        }
        currentScene.upcomingMeetings = calendarProvider.fetchUpcomingMeetings()
    }

    func applyDDCWriteOutcome(_ outcome: OmniDDCWriteOutcome, displays: [OmniDDCDisplayInfo]) {
        switch outcome {
        case .verified(let actualValue), .clampedByDisplay(let actualValue):
            currentScene.ddcDisplays = displays
            presentBrightnessLiveHUDIfNeeded(fraction: actualValue, title: OmniL10n.tr("hud.brightness.external"))
            refreshUI()
        case .unverified, .failed:
            let now = Date()
            if now.timeIntervalSince(lastDDCUnverifiedToastDate) > 2.0 {
                lastDDCUnverifiedToastDate = now
                viewModel.showToast(OmniL10n.tr("toast.ddcWriteUnverified"))
            }
        }
    }

    func presentVolumeLiveHUDIfNeeded(volume: Double, isMuted: Bool) {
        let now = Date()
        guard now.timeIntervalSince(lastLiveHUDVolumeDate) >= 0.08 else { return }
        lastLiveHUDVolumeDate = now
        let pct = Int((max(0.0, min(1.0, volume)) * 100.0).rounded())
        let symbol: String = {
            if isMuted || pct <= 0 { return "speaker.slash.fill" }
            if pct < 34 { return "speaker.wave.1.fill" }
            if pct < 67 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        }()
        presentLiveHUD(
            OmniLiveHUDNotice(
                symbolName: symbol,
                title: isMuted ? OmniL10n.tr("toast.audioMuted") : OmniL10n.tr("hud.volume.title"),
                detail: isMuted ? nil : "\(pct)%",
                tint: isMuted ? .red : .brand,
                progress: isMuted ? 0.0 : volume,
                durationSeconds: 1.4
            )
        )
    }

    func presentBrightnessLiveHUDIfNeeded(fraction: Double, title: String) {
        let now = Date()
        guard now.timeIntervalSince(lastLiveHUDBrightnessDate) >= 0.08 else { return }
        lastLiveHUDBrightnessDate = now
        let clamped = max(0.0, min(1.0, fraction))
        let pct = Int((clamped * 100.0).rounded())
        presentLiveHUD(
            OmniLiveHUDNotice(
                symbolName: "sun.max.fill",
                title: title,
                detail: "\(pct)%",
                tint: .orange,
                progress: clamped,
                durationSeconds: 1.4
            )
        )
    }

    func toggleAwake(mode: OmniAwakeMode, duration: Int?) {
        Task { @MainActor in
            if self.currentScene.isAwakeEngaged {
                await self.awakeProvider.disengage()
                self.viewModel.showToast(OmniL10n.tr("toast.awakeReleased"))
                self.presentLiveHUD(
                    OmniLiveHUDNotice(
                        symbolName: "moon.zzz.fill",
                        title: OmniL10n.tr("toast.awakeReleased"),
                        tint: .brand
                    )
                )
            } else {
                let engagedOK = await self.awakeProvider.engage(mode: mode, timeoutSeconds: duration)
                guard engagedOK else {
                    self.viewModel.showToast(OmniL10n.tr("toast.awakeFailed"))
                    return
                }
                let modeTitle = (mode == .lockScreenAllowed)
                    ? OmniL10n.tr("console.awake.mode.lockScreen.title")
                    : OmniL10n.tr("console.awake.mode.displayOn.title")
                self.viewModel.showToast(OmniL10n.trFormat("toast.awakeEngaged", modeTitle))
                self.presentLiveHUD(
                    OmniLiveHUDNotice(
                        symbolName: "cup.and.saucer.fill",
                        title: OmniL10n.trFormat("toast.awakeEngaged", modeTitle),
                        detail: duration.map { OmniL10n.trFormat("toast.duration.minutes", $0 / 60) } ?? OmniL10n.tr("toast.duration.infinite"),
                        tint: .orange
                    )
                )
                await self.evaluateAwakeFailsafeIfNeeded()
            }
            let engaged = await self.awakeProvider.isEngaged
            let rem = await self.awakeProvider.secondsRemaining
            self.currentScene.isAwakeEngaged = engaged
            self.currentScene.awakeMode = mode
            self.currentScene.awakeRemainingSeconds = rem
            self.currentScene.awakeTotalSeconds = engaged ? duration : nil
            self.refreshUI()
        }
    }

    func evaluateAwakeFailsafeIfNeeded() async {
        guard currentScene.isAwakeEngaged, currentScene.isInternalBatteryPresent else { return }
        let tripped = await awakeProvider.evaluateBatteryFailsafe(
            batteryLevel: currentScene.batteryLevel,
            isPluggedIn: currentScene.isPluggedIn
        )
        guard tripped else { return }
        currentScene.isAwakeEngaged = false
        currentScene.awakeRemainingSeconds = nil
        currentScene.awakeTotalSeconds = nil
        viewModel.showToast(OmniL10n.trFormat("toast.awakeFailsafeTripped", currentScene.failsafeThresholdPercent))
        refreshUI()
    }

    func triggerBluetoothScan() {
        guard activeBackgroundServices.contains(.bluetooth) else { return }
        guard hasPanelEverBeenPresented, bluetoothAccessUnlocked, bluetoothAuthorizer.authorization.isGranted else { return }
        guard !currentScene.isScanningPeripherals else { return }
        currentScene.isScanningPeripherals = true
        refreshUI()

        bluetoothScanGeneration &+= 1
        let generation = bluetoothScanGeneration
        let gate = bluetoothScanGate
        let alertCoord = lowBatteryAlertCoordinator

        Task { [weak self] in
            let devices = await gate.perform {
                OmniPeripheralParser.scanLiveBluetoothPeripherals()
            }
            guard let self, self.bluetoothScanGeneration == generation else { return }
            self.currentScene.isScanningPeripherals = false
            if let devices {
                let stabilized = OmniPeripheralParser.stabilizePeripherals(
                    incoming: devices,
                    previous: self.currentScene.connectedPeripherals
                )
                self.currentScene.connectedPeripherals = stabilized
                if self.currentScene.peripheralLowBatteryAlertEnabled {
                    let alerts = await alertCoord.evaluatePeripherals(stabilized)
                    if let firstAlert = alerts.first {
                        self.viewModel.showToast(
                            OmniL10n.trFormat(
                                "toast.peripheralLowBattery",
                                firstAlert.peripheralName,
                                firstAlert.batteryPercent
                            )
                        )
                    }
                    for alert in alerts {
                        self.postPeripheralLowBatteryNotification(alert)
                    }
                }
            }
            self.refreshUI()
        }
    }

    /// 按需统一协调全部后台服务、监听器、定时器与采样器（未依赖的模块彻底休眠，零后台开销）
    func reconcileBackgroundServices() {
        let required = OmniModuleResourcePolicy.requiredServices(for: currentScene, hotKeys: viewModel.hotKeys)
        let previous = activeBackgroundServices
        activeBackgroundServices = required
        viewModel.activeBackgroundServices = required

        // 1. 剪贴板监听
        let clipboardActive = required.contains(.clipboard)
        clipboardMonitor.setEnabled(clipboardActive)
        clipboardMonitor.updatePreferences(currentScene.clipboardPreferences)
        viewModel.clipboardEntries = clipboardMonitor.entries
        viewModel.isClipboardPaused = clipboardMonitor.isPaused
        viewModel.clipboardIgnoresOnlyNextEvent = clipboardMonitor.ignoresOnlyNextEvent
        viewModel.clipboardPasteStack = clipboardMonitor.pasteStack
        viewModel.clipboardStorageByteSize = clipboardMonitor.storageByteSize
        viewModel.clipboardPreviewWidth = CGFloat(currentScene.clipboardPreferences.previewWidth)

        // 2. 系统性能遥测
        let vitalsAllowed = required.contains(.systemVitals)
        let requiresContinuousVitals = vitalsAllowed && (
            currentScene.requiresContinuousVitalsCapsules
            || currentScene.slotMapping.requiresContinuousVitalsSampling
        )
        let tempMonitoring = currentScene.showsTemperatureMonitoring
        let schedule = currentScene.hardwareRefreshSchedule
        let asleep = isDisplayAsleep
        let vitalsProvider = systemVitalsProvider
        let panelOpen = (panelDemandToken != nil)
        let collectorFlags = OmniVitalsCollectorController.shared.flags
        var effectiveFlags = collectorFlags
        effectiveFlags.thermalAndFans = effectiveFlags.thermalAndFans && tempMonitoring
        Task {
            if !vitalsAllowed {
                await vitalsProvider.deactivate()
            } else {
                await vitalsProvider.setCollectorFlags(effectiveFlags)
                await vitalsProvider.setRefreshSchedule(schedule)
                await vitalsProvider.setDisplayAsleep(asleep)
                await vitalsProvider.setContinuousSamplingRequired(requiresContinuousVitals)
                if panelOpen {
                    await vitalsProvider.activate(demand: .panelActive)
                }
            }
        }

        // 3. 本地 JSON 图标插件轮询
        syncLocalIconPluginPolling()

        // 4. Wi-Fi 与物理网络监听
        if required.contains(.network) {
            OmniWiFiPathMonitor.shared.start()
            if periodicRefreshTask == nil {
                startPeriodicWiFiRefresh()
            }
            if !previous.contains(.network) {
                refreshNetworkMetadata()
                refreshHardwareProbes()
            }
        } else {
            OmniWiFiPathMonitor.shared.stop()
            periodicRefreshTask?.cancel()
            periodicRefreshTask = nil
            scanTimeoutTask?.cancel()
            scanTimeoutTask = nil
            scanWorker.deactivate()
            let net = networkProvider
            Task { await net.deactivate() }
        }

        // 5. VPN 状态扫描
        if !required.contains(.vpn) {
            currentScene.vpnDetails = OmniVPNProxyDetails()
            currentScene.isVPNConnected = false
        } else if !previous.contains(.vpn) {
            refreshNetworkMetadata()
        }

        // 6. 电源与电池监听
        if required.contains(.battery) {
            powerSourceMonitor.start()
            if !previous.contains(.battery) {
                refreshBatteryHardwareSnapshot()
            }
        } else {
            powerSourceMonitor.stop()
            let bat = batteryProvider
            Task { await bat.deactivate() }
        }

        // 7. 音频输入/输出 CoreAudio 监听
        if required.contains(.audio) {
            coreAudioMonitor.start()
            if !previous.contains(.audio) {
                refreshAudioDevicesSnapshot()
            }
        } else {
            coreAudioMonitor.stop()
            let aud = audioProvider
            Task { await aud.deactivate() }
        }

        // 8. 外接显示器拓扑与亮度同步
        if required.contains(.displayDDC) {
            displayObserver.start()
            if !previous.contains(.displayDDC) {
                refreshDisplayCompanionAndBuiltinBrightness()
                let ddc = ddcController
                Task { @MainActor [weak self] in
                    let displays = await ddc.refreshTopology()
                    self?.currentScene.ddcDisplays = displays
                    self?.refreshUI()
                }
            }
        } else {
            displayObserver.stop()
            stopBuiltinBrightnessLiveSync()
            let ddc = ddcController
            Task { await ddc.deactivate() }
        }

        // 9. 输入法与 CapsLock 事件监听
        if required.contains(.inputSource) {
            startInputSourceMonitoringIfNeeded()
            if !previous.contains(.inputSource) {
                refreshInputSourceSnapshot()
            }
        } else {
            stopInputSourceMonitoring()
        }

        // 10. 防休眠模块关闭时释放活跃断言
        if !required.contains(.awake) && currentScene.isAwakeEngaged {
            let awk = awakeProvider
            Task { @MainActor [weak self] in
                await awk.disengage()
                self?.currentScene.isAwakeEngaged = false
                self?.currentScene.awakeRemainingSeconds = nil
                self?.currentScene.awakeTotalSeconds = nil
                self?.refreshUI()
            }
        }

        // 11. 蓝牙模块关闭时清理扫描标志
        if !required.contains(.bluetooth) {
            currentScene.isScanningPeripherals = false
        }

        // 12. 系统截屏目录零轮询监听
        if required.contains(.screenshotWatcher) {
            screenshotWatcher.start()
        } else {
            screenshotWatcher.stop()
        }

        // 13. 正在播放菜单栏胶囊轻量轮询
        syncNowPlayingPolling()
    }

    func syncNowPlayingPolling() {
        let shouldPoll = activeBackgroundServices.contains(.nowPlaying) && !isDisplayAsleep
        guard shouldPoll else {
            nowPlayingTimer?.invalidate()
            nowPlayingTimer = nil
            return
        }
        guard nowPlayingTimer == nil else { return }
        refreshNowPlayingMetadata()
        nowPlayingTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNowPlayingMetadata()
            }
        }
    }

    private func startInputSourceMonitoringIfNeeded() {
        if inputSourceObserver == nil {
            inputSourceObserver = DistributedNotificationCenter.default().addObserver(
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
        }
        if globalFlagsMonitor == nil {
            globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                let nextCaps = event.modifierFlags.contains(.capsLock)
                Task { @MainActor [weak self] in
                    guard let self, nextCaps != self.lastCapsLockState else { return }
                    self.lastCapsLockState = nextCaps
                    self.refreshInputSourceSnapshot(capsLockOverride: nextCaps)
                    self.refreshUI()
                }
            }
        }
        if localFlagsMonitor == nil {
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
        }
    }

    private func stopInputSourceMonitoring() {
        if let observer = inputSourceObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            inputSourceObserver = nil
        }
        if let monitor = globalFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            globalFlagsMonitor = nil
        }
        if let monitor = localFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            localFlagsMonitor = nil
        }
    }

    /// 兼容旧调用方的统一同步入口
    func syncVitalsAndClipboardActivation() {
        reconcileBackgroundServices()
    }

    /// 按需启停本地 JSON 图标插件 3 秒周期只读采样（熄屏或关闭插件胶囊时零唤醒）
    func syncLocalIconPluginPolling() {
        let shouldPoll = activeBackgroundServices.contains(.localPlugin) && !isDisplayAsleep
        guard shouldPoll else {
            localPluginTimer?.invalidate()
            localPluginTimer = nil
            return
        }
        if localPluginTimer == nil {
            refreshLocalIconPluginNow()
            let timer = Timer(timeInterval: 3.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshLocalIconPluginNow()
                }
            }
            timer.tolerance = 0.6
            RunLoop.main.add(timer, forMode: .common)
            localPluginTimer = timer
        }
    }

    /// 读取本地只读 JSON 图标插件快照与诊断状态，仅在内容变化或手动重载时触发界面重绘
    func refreshLocalIconPluginNow(showToast: Bool = false) {
        let dir = OmniLocalIconPluginLoader.defaultPluginsDirectory
        let preferredID = currentScene.preferredLocalPluginID
        Task.detached(priority: .utility) { [weak self] in
            let inspection = OmniLocalIconPluginLoader.inspectPlugins(in: dir, preferredPluginID: preferredID)
            let pushPayload = OmniLocalIconPluginLoader.loadHUDPushPayload()
            let nextSnapshot = inspection.snapshot
            await MainActor.run { [weak self] in
                guard let self else { return }
                if let pushPayload {
                    let token = pushPayload.deduplicationToken()
                    if self.lastHUDPushDedupToken != token {
                        self.lastHUDPushDedupToken = token
                        self.presentLiveHUD(pushPayload.toHUDNotice())
                    }
                }
                let oldSnapshot = self.currentScene.localPluginSnapshot
                let snapChanged = (oldSnapshot?.pluginID != nextSnapshot?.pluginID)
                    || (oldSnapshot?.topLabel != nextSnapshot?.topLabel)
                    || (oldSnapshot?.bottomValue != nextSnapshot?.bottomValue)
                    || (oldSnapshot?.accentHex != nextSnapshot?.accentHex)
                    || (oldSnapshot?.tooltip != nextSnapshot?.tooltip)
                    || ((oldSnapshot == nil) != (nextSnapshot == nil))
                let listChanged = self.viewModel.availableLocalPlugins != inspection.availableSnapshots
                let diagChanged = self.viewModel.localPluginDiagnostic != inspection.diagnostic
                self.currentScene.localPluginSnapshot = nextSnapshot
                self.viewModel.localPluginDiagnostic = inspection.diagnostic
                self.viewModel.availableLocalPlugins = inspection.availableSnapshots
                if showToast {
                    self.viewModel.showToast(
                        OmniL10n.tr(nextSnapshot != nil ? "toast.pluginReloaded" : "toast.pluginNotFound")
                    )
                }
                if snapChanged || diagChanged || listChanged || showToast {
                    self.refreshUI()
                }
            }
        }
    }

    /// 恢复并注册持久化的全局快捷键，并同步展示到视图模型
    func applyHotKeysFromPreferences(_ prefs: OmniPreferencesStore.Preferences) {
        let manager = OmniGlobalHotKeyManager.shared
        var active: [OmniHotKeyAction: OmniHotKeyCombo] = [:]
        let pairs: [(OmniHotKeyAction, OmniHotKeyCombo?)] = [
            (.togglePanel, prefs.hotKeyTogglePanel),
            (.toggleAwake, prefs.hotKeyToggleAwake),
            (.toggleMicMute, prefs.hotKeyToggleMicMute),
            (.toggleClipboard, prefs.hotKeyToggleClipboard),
            (.captureRegionToPin, prefs.hotKeyCaptureRegionToPin),
            (.captureRegionToOCR, prefs.hotKeyCaptureRegionToOCR)
        ]
        for (action, combo) in pairs {
            if let combo, manager.register(combo: combo, for: action) {
                active[action] = combo
            } else {
                manager.unregister(action)
            }
        }
        viewModel.hotKeys = active
    }

    private func postPeripheralLowBatteryNotification(_ alert: OmniLowBatteryAlertCoordinator.AlertPayload) {
        let title = OmniL10n.tr("notification.btLowBattery.title")
        let body = OmniL10n.trFormat(
            "notification.btLowBattery.body",
            alert.peripheralName,
            alert.batteryPercent
        )
        postLocalNotification(
            identifier: "torus.bt.lowbattery.\(alert.peripheralID)",
            title: title,
            body: body
        )
    }

    func postLocalNotification(identifier: String, title: String, body: String) {
        #if canImport(UserNotifications)
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.bundleIdentifier != nil else {
            return
        }
        let enqueueOnMain: @Sendable () -> Void = {
            Task { @MainActor in
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                let request = UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: nil
                )
                try? await UNUserNotificationCenter.current().add(request)
            }
        }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                enqueueOnMain()
            case .notDetermined:
                Task { @MainActor in
                    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                    if granted {
                        enqueueOnMain()
                    }
                }
            case .denied, .ephemeral:
                break
            @unknown default:
                break
            }
        }
        #endif
    }

    func refreshInputSourceSnapshot(capsLockOverride: Bool? = nil) {
        guard activeBackgroundServices.contains(.inputSource) else { return }
        let input = OmniSystemHardwareBridge.readInputSources(
            usesZhongForPinyin: currentScene.usesZhongForPinyinLabel,
            capsLockOverride: capsLockOverride
        )
        currentScene.currentInputSourceLabel = input.currentLabel
        currentScene.currentInputSourceName = input.currentName
        currentScene.inputSources = input.list
    }

    func refreshAudioDevicesSnapshot() {
        guard activeBackgroundServices.contains(.audio) else { return }
        audioProbeGeneration &+= 1
        let generation = audioProbeGeneration
        Task { [weak self] in
            guard let self else { return }
            let batch = await self.audioProbeGate.perform { () -> OmniAudioSnapshotBatch in
                let audio = OmniSystemHardwareBridge.enumerateAudioDevices()
                let hwOut = OmniSystemAudioBridge.readCurrentHardwareAudio()
                return OmniAudioSnapshotBatch(
                    outputs: audio.outputs,
                    inputs: audio.inputs,
                    inputVolume: audio.inputVolume,
                    inputMuted: audio.inputMuted,
                    currentInputName: audio.currentInputName,
                    isInputInUse: audio.isInputInUse,
                    hardwareAudio: hwOut
                )
            }
            guard self.audioProbeGeneration == generation, let batch else { return }
            let mergedOutputs = batch.outputs.map { dev -> OmniAudioOutputDevice in
                var copy = dev
                if copy.currentListeningMode == nil,
                   let custom = self.activeCustomListeningModes[dev.id],
                   dev.supportedListeningModes.contains(custom) || custom == .off {
                    copy.currentListeningMode = custom
                }
                return copy
            }
            self.currentScene.outputDevices = mergedOutputs
            self.currentScene.inputDevices = batch.inputs
            if batch.inputVolume > 0.01 && !batch.inputMuted {
                self.lastNonZeroInputVolume = batch.inputVolume
            }
            self.currentScene.inputVolume = batch.inputVolume
            self.currentScene.isInputMuted = batch.inputMuted
            self.currentScene.isMicrophoneInUse = batch.isInputInUse
            self.currentScene.currentInputDeviceName = batch.currentInputName
            if let currOut = batch.outputs.first(where: \.isCurrent) {
                self.currentScene.currentOutputDeviceName = currOut.name
                self.currentScene.isBluetoothAudioOutputActive = currOut.isBluetooth
            }
            if let hwOut = batch.hardwareAudio {
                if hwOut.volume > 0.01 && !hwOut.isMuted {
                    self.lastNonZeroOutputVolume = hwOut.volume
                }
                self.currentScene.masterVolume = hwOut.volume
                self.currentScene.isMuted = hwOut.isMuted
                self.currentScene.currentOutputDeviceName = hwOut.outputDeviceName
                self.currentScene.isBluetoothAudioOutputActive = hwOut.isBluetoothOutput
            }
            self.refreshUI()
        }
    }

    func refreshDisplayCompanionAndBuiltinBrightness() {
        guard activeBackgroundServices.contains(.displayDDC) else { return }
        currentScene.isBetterDisplayRunning = OmniExternalDisplayCompanionDetector.detectRunningBetterDisplay()
        builtinDisplayProbeGeneration &+= 1
        let generation = builtinDisplayProbeGeneration
        let gate = audioProbeGate
        Task { [weak self] in
            let snap = await gate.perform {
                OmniBuiltinDisplayBrightnessBridge.readSnapshot()
            }
            await MainActor.run { [weak self] in
                guard let self, self.builtinDisplayProbeGeneration == generation else { return }
                if let resolved = snap.flatMap({ $0 }) {
                    self.currentScene.builtinDisplayID = resolved.displayID
                    self.currentScene.builtinDisplayName = resolved.name
                    self.currentScene.builtinDisplayBrightness = resolved.brightness
                } else {
                    self.currentScene.builtinDisplayID = nil
                    self.currentScene.builtinDisplayName = nil
                    self.currentScene.builtinDisplayBrightness = nil
                }
                self.refreshUI()
            }
        }
    }

    func startBuiltinBrightnessLiveSyncIfNeeded() {
        guard activeBackgroundServices.contains(.displayDDC) else {
            stopBuiltinBrightnessLiveSync()
            return
        }
        builtinBrightnessSyncTask?.cancel()
        let task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled, let self else { return }
                let shouldPoll = await MainActor.run {
                    self.statusController?.panel.isVisible == true && !self.isDisplayAsleep
                }
                guard shouldPoll else { continue }
                await MainActor.run {
                    self.refreshDisplayCompanionAndBuiltinBrightness()
                }
            }
        }
        builtinBrightnessSyncTask = task
    }

    func stopBuiltinBrightnessLiveSync() {
        builtinBrightnessSyncTask?.cancel()
        builtinBrightnessSyncTask = nil
    }

    func refreshHardwareProbes() {
        refreshInputSourceSnapshot()
        refreshAudioDevicesSnapshot()
        refreshDisplayCompanionAndBuiltinBrightness()
        if activeBackgroundServices.contains(.bluetooth),
           hasPanelEverBeenPresented, bluetoothAccessUnlocked, bluetoothAuthorizer.authorization.isGranted {
            bluetoothProbeGeneration &+= 1
            let generation = bluetoothProbeGeneration
            Task { [weak self] in
                guard let self else { return }
                let powered = await self.bluetoothProbeGate.perform {
                    OmniSystemHardwareBridge.readBluetoothRadioPower()
                }
                guard self.bluetoothProbeGeneration == generation, let powered else { return }
                self.currentScene.bluetoothRadioPoweredOn = powered
                self.refreshUI()
            }
        }

        guard activeBackgroundServices.contains(.network) else { return }
        scanWorker.read(
            performScan: false,
            skipIfBusy: true,
            wifiNameAuthorized: locationAuthorizer.authorization.isUsableForWiFiScan
        ) { [weak self] probe in
            guard let self else { return }
            self.applyCommonWiFiFacts(probe)
            if self.currentScene.wifiNetworks.isEmpty, !probe.networks.isEmpty {
                self.currentScene.wifiNetworks = probe.networks
            }
            self.refreshUI()
        }
    }

    func applyCommonWiFiFacts(_ probe: OmniWiFiProbeResult) {
        if probe.hasInterface {
            wifiInterfaceName = probe.link.interfaceName
        }
        currentScene.wifiPowerOn = probe.powerOn
        currentScene.ssid = probe.ssid
        currentScene.rssi = probe.rssi
        lastWiFiLinkDetails = probe.link
        currentScene.wifiServiceActive = probe.serviceActive
        currentScene.wifiLinkState = probe.linkState
        reconcileActiveNetworkInterface()
    }

    func reconcileActiveNetworkInterface() {
        let wifiIF = wifiInterfaceName ?? "en0"
        if currentScene.wifiServiceActive && currentScene.wifiLinkState.isNetworkAssociated {
            currentScene.activeInterfaceType = (currentScene.wifiLinkState == .hotspot) ? .hotspot : .wifi
            currentScene.activeInterfaceName = wifiIF
            if let wifiLink = lastWiFiLinkDetails {
                currentScene.linkDetails = wifiLink
            }
            let fallbackPhysical = lastPhysicalIPv4ByInterface.values.first
            currentScene.localIPAddress = lastPhysicalIPv4ByInterface[wifiIF]
                ?? currentScene.linkDetails.ipv4Addresses.first
                ?? fallbackPhysical
            return
        }

        if let ethIF = lastPrimaryEthernetIFName,
           let ethIP = lastPhysicalIPv4ByInterface[ethIF] {
            currentScene.activeInterfaceType = .ethernet
            currentScene.activeInterfaceName = ethIF
            currentScene.localIPAddress = ethIP
            if let ethDetails = lastEthernetLinkDetails {
                currentScene.linkDetails = ethDetails
            }
            return
        }

        if let anyIF = lastPhysicalIPv4ByInterface.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }).first,
           anyIF != wifiIF || !currentScene.wifiPowerOn,
           let anyIP = lastPhysicalIPv4ByInterface[anyIF] {
            currentScene.activeInterfaceType = .ethernet
            currentScene.activeInterfaceName = anyIF
            currentScene.localIPAddress = anyIP
            if let ethDetails = lastEthernetLinkDetails {
                currentScene.linkDetails = ethDetails
            }
            return
        }

        currentScene.activeInterfaceType = .disconnected
        currentScene.activeInterfaceName = wifiIF
        currentScene.localIPAddress = nil
        if let wifiLink = lastWiFiLinkDetails {
            currentScene.linkDetails = wifiLink
        }
    }

    func startPeriodicWiFiRefresh() {
        periodicRefreshTask?.cancel()
        periodicRefreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(OmniWiFiScanCadence.periodicInterval * 1_000_000_000))
                guard !Task.isCancelled, let self else { return }
                // 零轮询契约：仅面板展开期间才周期扫描 Wi-Fi
                guard self.panelDemandToken != nil else { continue }
                self.performWiFiScan(userInitiated: false)
            }
        }
    }

    func startPeriodicHardwareSnapshotRefresh() {
        hardwareSnapshotTask?.cancel()
        let task = Task { [weak self] in
            while !Task.isCancelled {
                let seconds = await MainActor.run {
                    guard let self else { return 10 }
                    return OmniRefreshIntervalPolicy.effectiveIntervalSeconds(
                        isPluggedIn: self.currentScene.isPluggedIn,
                        acInterval: self.currentScene.hardwareRefreshIntervalSeconds,
                        batteryInterval: self.currentScene.batteryRefreshIntervalSeconds
                    )
                }
                try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                let asleep = await MainActor.run { self.isDisplayAsleep }
                guard !asleep else { continue }
                await MainActor.run {
                    self.refreshNetworkMetadata()
                    self.refreshBatteryHardwareSnapshot()
                    self.refreshInputSourceSnapshot()
                    self.refreshUpcomingMeetingsIfEnabled()
                    self.evaluateAutomationRulesIfNeeded()
                    self.refreshUI()
                }
            }
        }
        hardwareSnapshotTask = task
    }

    func performWiFiScan(userInitiated: Bool = true) {
        guard activeBackgroundServices.contains(.network) else { return }
        let decision = OmniWiFiScanCadence.decide(
            userInitiated: userInitiated,
            isScanning: currentScene.wifiScanState.isScanning,
            lastAutomaticScanDate: lastAutomaticScanDate,
            now: Date()
        )
        switch decision {
        case .skip:
            return
        case .refreshLinkOnly:
            refreshHardwareProbes()
            return
        case .scanNearby:
            break
        }
        if !userInitiated { lastAutomaticScanDate = Date() }

        activeScanToken &+= 1
        let token = activeScanToken
        var scanningState = currentScene.wifiScanState
        scanningState.status = .scanning
        scanningState.isScanning = true
        scanningState.failureMessage = nil
        currentScene.wifiScanState = scanningState
        refreshUI()

        scanTimeoutTask?.cancel()
        scanTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, !Task.isCancelled, self.activeScanToken == token else { return }
            self.activeScanToken &+= 1
            self.scanWorker.deactivate()
            self.currentScene.wifiScanState = OmniWiFiScanState(
                status: .failed,
                isScanning: false,
                locationAuthorization: self.locationAuthorizer.authorization,
                locationServicesEnabled: self.locationAuthorizer.locationServicesEnabled,
                failureMessage: OmniL10n.tr("console.drill.wifi.scan.timeoutReason")
            )
            self.refreshUI()
        }

        scanWorker.read(
            performScan: true,
            wifiNameAuthorized: locationAuthorizer.authorization.isUsableForWiFiScan
        ) { [weak self] probe in
            guard let self, self.activeScanToken == token else { return }
            self.scanTimeoutTask?.cancel()
            self.activeScanToken &+= 1
            self.applyWiFiScanResult(probe)
            self.refreshUI()
        }
    }

    private func applyWiFiScanResult(_ probe: OmniWiFiProbeResult) {
        applyCommonWiFiFacts(probe)
        currentScene.wifiNetworks = probe.networks
        if !probe.knownSSIDs.isEmpty {
            currentScene.wifiKnownSSIDs = probe.knownSSIDs
        }

        let auth = locationAuthorizer.authorization
        let servicesEnabled = locationAuthorizer.locationServicesEnabled
        let status = OmniWiFiScanStateResolver.resolve(
            performedScan: true,
            hasInterface: probe.hasInterface,
            powerOn: probe.powerOn,
            failureMessage: probe.failureMessage,
            rawScanCount: probe.rawScanCount,
            visibleCount: probe.networks.count,
            authorization: auth,
            locationServicesEnabled: servicesEnabled
        )
        currentScene.wifiScanState = OmniWiFiScanState(
            status: status,
            isScanning: false,
            rawScanCount: probe.rawScanCount,
            redactedCount: probe.redactedCount,
            locationAuthorization: auth,
            locationServicesEnabled: servicesEnabled,
            failureMessage: probe.failureMessage
        )
    }

    func refreshNetworkMetadata() {
        let needsNet = activeBackgroundServices.contains(.network)
        let needsVPN = activeBackgroundServices.contains(.vpn)
        guard needsNet || needsVPN else { return }
        #if canImport(Darwin)
        networkMetaGeneration &+= 1
        let generation = networkMetaGeneration
        let knownWiFiIF = self.wifiInterfaceName
        Task { [weak self] in
            guard let self else { return }
            let batch = await self.networkMetaGate.perform { () -> OmniNetworkMetadataBatch in
                var ifaddr: UnsafeMutablePointer<ifaddrs>?
                guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
                    return OmniNetworkMetadataBatch(
                        physicalIPv4ByInterface: [:],
                        ethernetLinkDetails: nil,
                        primaryEthernetIFName: nil,
                        vpnDetails: needsVPN
                            ? OmniSystemHardwareBridge.readVPNAndProxyStatus(tunnelInterfaces: [])
                            : OmniVPNProxyDetails()
                    )
                }
                defer { freeifaddrs(ifaddr) }

                var physicalIPv4ByInterface: [String: String] = [:]
                var tunnelNames: [String] = []

                var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
                while let current = ptr {
                    let flags = Int32(current.pointee.ifa_flags)
                    let isUp = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0
                    let name = String(cString: current.pointee.ifa_name)

                    if isUp && (flags & IFF_LOOPBACK) == 0,
                       (name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec")),
                       let addr = current.pointee.ifa_addr {
                        let family = addr.pointee.sa_family
                        var isRoutableTunnelAddr = (family == UInt8(AF_INET))
                        if !isRoutableTunnelAddr && family == UInt8(AF_INET6) {
                            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                            if getnameinfo(
                                addr,
                                socklen_t(addr.pointee.sa_len),
                                &hostname,
                                socklen_t(hostname.count),
                                nil,
                                0,
                                NI_NUMERICHOST
                            ) == 0 {
                                let ipv6Str = hostname.withUnsafeBufferPointer { buf -> String in
                                    guard let base = buf.baseAddress else { return "" }
                                    return String(cString: base)
                                }
                                if !ipv6Str.isEmpty && !ipv6Str.lowercased().hasPrefix("fe80:") {
                                    isRoutableTunnelAddr = true
                                }
                            }
                        }
                        if isRoutableTunnelAddr && !tunnelNames.contains(name) {
                            tunnelNames.append(name)
                        }
                    }

                    let isCountedPhysical = name.withCString { cName in
                        omni_is_counted_physical_interface(cName, flags)
                    }
                    if isUp && isCountedPhysical,
                       let addr = current.pointee.ifa_addr,
                       addr.pointee.sa_family == UInt8(AF_INET) {
                        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        if getnameinfo(
                            addr,
                            socklen_t(addr.pointee.sa_len),
                            &hostname,
                            socklen_t(hostname.count),
                            nil,
                            0,
                            NI_NUMERICHOST
                        ) == 0 {
                            let ip = hostname.withUnsafeBufferPointer { buf -> String in
                                guard let base = buf.baseAddress else { return "" }
                                return String(cString: base)
                            }
                            if !ip.isEmpty && !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                                if physicalIPv4ByInterface[name] == nil {
                                    physicalIPv4ByInterface[name] = ip
                                }
                            }
                        }
                    }
                    ptr = current.pointee.ifa_next
                }

                let primaryEthIF = physicalIPv4ByInterface.keys
                    .filter { $0 != knownWiFiIF }
                    .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                    .first

                let ethernetDetails: OmniNetworkLinkDetails? = {
                    guard needsNet, let ethIF = primaryEthIF, let ethIP = physicalIPv4ByInterface[ethIF] else {
                        return nil
                    }
                    let cfg = OmniSystemHardwareBridge.readSystemNetworkConfig(interfaceName: ethIF)
                    return OmniNetworkLinkDetails(
                        interfaceName: ethIF,
                        ipv4Addresses: cfg.ipv4.isEmpty ? [ethIP] : cfg.ipv4,
                        ipv6Addresses: cfg.ipv6,
                        router: cfg.router,
                        dnsServers: cfg.dns
                    )
                }()

                let vpnDetails = needsVPN
                    ? OmniSystemHardwareBridge.readVPNAndProxyStatus(tunnelInterfaces: tunnelNames)
                    : OmniVPNProxyDetails()
                return OmniNetworkMetadataBatch(
                    physicalIPv4ByInterface: physicalIPv4ByInterface,
                    ethernetLinkDetails: ethernetDetails,
                    primaryEthernetIFName: primaryEthIF,
                    vpnDetails: vpnDetails
                )
            }
            guard self.networkMetaGeneration == generation, let batch else { return }
            self.lastPhysicalIPv4ByInterface = batch.physicalIPv4ByInterface
            self.lastEthernetLinkDetails = batch.ethernetLinkDetails
            self.lastPrimaryEthernetIFName = batch.primaryEthernetIFName
            self.currentScene.vpnDetails = batch.vpnDetails
            self.currentScene.isVPNConnected = batch.vpnDetails.isConnected
            self.reconcileActiveNetworkInterface()
            self.refreshUI()
        }
        #endif
    }

    func refreshBatteryHardwareSnapshot() {
        guard activeBackgroundServices.contains(.battery) else { return }
        currentScene.isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled

        let wasPluggedIn = currentScene.isPluggedIn
        #if canImport(IOKit.ps)
        let adapterDetails = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any]
        var resolvedInternalBatteryDesc: [String: Any]?
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            let descriptions = list.compactMap {
                IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any]
            }
            resolvedInternalBatteryDesc = descriptions.first {
                ($0["Type"] as? String) == "InternalBattery"
            } ?? descriptions.first {
                ($0["Type"] as? String) != "UPS" && $0["Current Capacity"] != nil
            }
        }

        if let desc = resolvedInternalBatteryDesc {
            let parsed = OmniBatteryDictionaryParser.parse(psDescription: desc, adapterDetails: adapterDetails)
            currentScene.batteryLevel = parsed.level
            currentScene.isCharging = parsed.isCharging
            currentScene.isPluggedIn = parsed.isPluggedIn
            currentScene.isInternalBatteryPresent = parsed.isBatteryPresent
            if parsed.isBatteryPresent {
                if let health = parsed.healthPercent {
                    currentScene.batteryHealthPercent = health
                }
                if let cycles = parsed.cycleCount {
                    currentScene.cycleCount = cycles
                }
                currentScene.batteryVoltageVolts = parsed.voltageVolts
                currentScene.batteryAmperageMilliamps = parsed.amperageMilliamps
                currentScene.batteryCondition = parsed.batteryCondition
            } else {
                currentScene.batteryHealthPercent = nil
                currentScene.cycleCount = nil
                currentScene.batteryVoltageVolts = nil
                currentScene.batteryAmperageMilliamps = nil
                currentScene.batteryCondition = nil
            }
            currentScene.adapterRatingWatts = parsed.adapterRatingWatts
            if let watts = parsed.wattage {
                currentScene.wattage = watts
            }
            currentScene.remainingMinutesEstimate = parsed.timeRemainingMinutes

            let batProvider = batteryProvider
            let targetCoord = chargeTargetAlertCoordinator
            let pctNow = Int((parsed.level * 100.0).rounded())
            let isChargingNow = parsed.isCharging
            let isBatteryPresentNow = parsed.isBatteryPresent
            let targetEnabled = currentScene.chargeTargetReminderEnabled
            let targetPct = currentScene.chargeTargetPercent
            Task { [weak self] in
                _ = await batProvider.ingestParsedSnapshot(parsed)
                await self?.evaluateAwakeFailsafeIfNeeded()
                let shouldAlertTarget = await targetCoord.evaluate(
                    batteryPercent: pctNow,
                    isCharging: isChargingNow,
                    isInternalBatteryPresent: isBatteryPresentNow,
                    enabled: targetEnabled,
                    targetPercent: targetPct
                )
                if shouldAlertTarget {
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        let title = OmniL10n.tr("notification.chargeTarget.title")
                        let body = OmniL10n.trFormat("notification.chargeTarget.body", pctNow, targetPct)
                        self.viewModel.showToast(body)
                        self.postLocalNotification(
                            identifier: "torus.battery.chargeTarget",
                            title: title,
                            body: body
                        )
                    }
                }
            }
        } else {
            // 台式 Mac（无内置电池）：如实标记无内置电池、外接电源供电且不保留虚假健康度/循环次数
            currentScene.isInternalBatteryPresent = false
            currentScene.isPluggedIn = true
            currentScene.isCharging = false
            currentScene.batteryLevel = 1.0
            currentScene.batteryHealthPercent = nil
            currentScene.cycleCount = nil
            currentScene.batteryVoltageVolts = nil
            currentScene.batteryAmperageMilliamps = nil
            currentScene.batteryCondition = nil
            currentScene.adapterRatingWatts = adapterDetails?["Watts"] as? Int
            currentScene.remainingMinutesEstimate = nil
            let desktopSnapshot = OmniBatterySnapshot(
                level: 1.0,
                isCharging: false,
                isPluggedIn: true,
                adapterRatingWatts: currentScene.adapterRatingWatts,
                isBatteryPresent: false
            )
            let batProvider = batteryProvider
            Task {
                _ = await batProvider.ingestParsedSnapshot(desktopSnapshot)
            }
        }
        #endif
        if let previousPlugged = lastKnownPluggedInState,
           previousPlugged != currentScene.isPluggedIn,
           currentScene.isInternalBatteryPresent {
            let pctNow = Int((currentScene.batteryLevel * 100.0).rounded())
            presentLiveHUD(
                OmniLiveHUDNotice(
                    symbolName: currentScene.isPluggedIn ? "bolt.fill" : "battery.75percent",
                    title: OmniL10n.tr(currentScene.isPluggedIn ? "hud.power.pluggedIn" : "hud.power.onBattery"),
                    detail: currentScene.wattage.map { String(format: "%d%% · %.1fW", pctNow, $0) } ?? "\(pctNow)%",
                    tint: currentScene.isPluggedIn ? .green : .orange,
                    progress: currentScene.batteryLevel
                )
            )
        }
        lastKnownPluggedInState = currentScene.isPluggedIn

        if currentScene.isPluggedIn != wasPluggedIn {
            startPeriodicHardwareSnapshotRefresh()
            if OmniClamshellSafetyPolicy.shouldAutoDisableClamshell(
                wasPluggedIn: wasPluggedIn,
                isPluggedIn: currentScene.isPluggedIn,
                isDisableSleepActive: currentScene.isClamshellSleepDisabled
            ) {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let turnedOff = await OmniPrivilegedHelperManager.shared.setDisableSleep(false)
                    if turnedOff || OmniPrivilegedHelperManager.shared.status != .enabled {
                        self.currentScene.isClamshellSleepDisabled = OmniPrivilegedHelperManager.shared.livePowerModes.disableSleep
                    }
                    self.viewModel.showToast(OmniL10n.tr("toast.clamshellUnplugAutoDisabled"))
                    self.refreshUI()
                }
            }
            evaluateAutoSceneProfileIfEnabled()
        }
        evaluateAndSyncHardwareChargeLimit(forceSync: false)

        // 仅在面板展开或图标槽位需要实时瓦数时才采样重型 SMC 功率流与 /bin/ps
        let needsWattsSlot = currentScene.slotMapping.centerFocal == .liveSystemWatts
            || currentScene.slotMapping.fallbackCenterFocal == .liveSystemWatts
            || currentScene.slotMapping.outerRing == .systemLoad
            || currentScene.slotMapping.fallbackOuterRing == .systemLoad
            || currentScene.showsPowerCapsule
        let isPanelOpen = (panelDemandToken != nil)

        if isPanelOpen || needsWattsSlot {
            smcPowerFlowGeneration &+= 1
            let generation = smcPowerFlowGeneration
            Task { [weak self] in
                guard let self else { return }
                let reading = await self.smcIOGate.perform { () -> (OmniSMCFlowSnapshot, Double?, (ports: [OmniSystemHardwareBridge.USBPortNode], devices: [OmniSystemHardwareBridge.USBDeviceNode])) in
                    var celsius = 0.0
                    let temperature: Double? = omni_smc_read_battery_temperature(&celsius) ? celsius : nil
                    return (
                        OmniSMCFlowSnapshot(omni_smc_read_power_flow()),
                        temperature,
                        OmniSystemHardwareBridge.readUSBPortTopology()
                    )
                }
                guard self.smcPowerFlowGeneration == generation, let reading else { return }
                let snapshot = reading.0
                self.currentScene.batteryTemperatureCelsius = self.currentScene.isInternalBatteryPresent ? reading.1 : nil
                let ports = snapshot.portRails.compactMap { rail -> OmniUSBPortOutput? in
                    let watts = rail.volts * rail.amps
                    guard watts.isFinite, (0.20...150).contains(watts) else { return nil }
                    return OmniUSBPortOutput(
                        channel: rail.channel,
                        watts: watts,
                        name: OmniSystemHardwareBridge.usbAccessoryName(
                            channel: rail.channel,
                            ports: reading.2.ports,
                            devices: reading.2.devices
                        )
                    )
                }
                guard snapshot.supported else {
                    self.refreshUI()
                    return
                }
                self.currentScene.wattage = snapshot.systemLoadWatts
                self.currentScene.powerFlow = OmniBatteryPowerFlow(
                    adapterInputWatts: snapshot.adapterInputWatts,
                    batteryChargeWatts: self.currentScene.isInternalBatteryPresent ? snapshot.batteryChargeWatts : 0.0,
                    systemLoadWatts: snapshot.systemLoadWatts,
                    backlightWatts: snapshot.backlightWatts,
                    usbExternalOutputWatts: ports.isEmpty ? nil : ports.reduce(0) { $0 + $1.watts },
                    usbPorts: ports
                )
                self.refreshUI()
            }
        }

        if isPanelOpen {
            refreshHighEnergyAppsIfNeeded(force: false)
        }
    }

    // MARK: - 扩展功能联动（截图工作流、启动项审查、媒体控制）

    enum OmniInteractiveCaptureMode {
        case pinToScreen
        case ocrToClipboard
    }

    func captureInteractiveScreenshot(mode: OmniInteractiveCaptureMode) {
        statusController?.panel.dismissPanel()
        clipboardPanel?.dismissPanel()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("torus-capture-\(UUID().uuidString).png")
        Task.detached(priority: .userInitiated) { [weak self] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", tempURL.path]
            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                return
            }
            guard process.terminationStatus == 0,
                  let data = try? Data(contentsOf: tempURL),
                  !data.isEmpty else {
                try? FileManager.default.removeItem(at: tempURL)
                return
            }
            try? FileManager.default.removeItem(at: tempURL)

            await MainActor.run { [weak self] in
                guard let self else { return }
                let savedEntry = self.clipboardMonitor.ingestImageData(
                    data,
                    sourceAppName: "Torus",
                    sourceAppBundleID: Bundle.main.bundleIdentifier ?? "com.torus.app",
                    copyToSystemPasteboard: (mode == .pinToScreen)
                )
                switch mode {
                case .pinToScreen:
                    if let image = NSImage(data: data) {
                        self.pinnedOverlayController.pinImage(
                            image,
                            cachedOCRText: savedEntry?.ocrText,
                            visualTheme: self.currentScene.visualTheme,
                            accentTheme: self.currentScene.accentTheme
                        )
                        self.viewModel.showToast(OmniL10n.tr("toast.screenshotPinned"))
                    }
                case .ocrToClipboard:
                    let monitor = self.clipboardMonitor
                    Task.detached(priority: .userInitiated) { [weak self] in
                        let recognized = OmniClipboardMonitor.recognizeTextFromImageData(data)
                        await MainActor.run { [weak self] in
                            guard let self else { return }
                            if let recognized, !recognized.isEmpty {
                                monitor.copyPlainStringToPasteboard(recognized)
                                self.viewModel.showToast(OmniL10n.tr("toast.screenshotOCRCopied"))
                            } else {
                                self.viewModel.showToast(OmniL10n.tr("toast.screenshotOCRNoText"))
                            }
                        }
                    }
                }
            }
        }
    }

    func handleAutoCollectedScreenshot(url: URL) {
        guard currentScene.clipboardPreferences.autoCollectScreenshots else { return }
        guard let data = try? Data(contentsOf: url),
              !data.isEmpty,
              NSImage(data: data) != nil,
              clipboardMonitor.ingestImageData(
                  data,
                  sourceAppName: "Screenshot",
                  sourceAppBundleID: "com.apple.screencapture",
                  titleHint: url.lastPathComponent,
                  copyToSystemPasteboard: false
              ) != nil else {
            return
        }
        if currentScene.clipboardPreferences.movesCollectedScreenshotsToTrash {
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                viewModel.showToast(OmniL10n.tr("toast.screenshotCollectedAndTrashed"))
            } catch {
                viewModel.showToast(OmniL10n.tr("toast.screenshotCollected"))
            }
        } else {
            viewModel.showToast(OmniL10n.tr("toast.screenshotCollected"))
        }
    }

    func refreshStartupItems() {
        guard !viewModel.isLoadingStartupItems else { return }
        viewModel.isLoadingStartupItems = true
        let provider = startupItemsProvider
        Task { [weak self] in
            let items = await provider.scanAllItems()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.viewModel.startupItems = items
                self.viewModel.isLoadingStartupItems = false
            }
        }
    }

    func toggleStartupItemEnabled(_ item: OmniStartupItem, enabled: Bool) {
        let provider = startupItemsProvider
        Task { [weak self] in
            let result = await provider.setItemEnabled(item, enabled: enabled)
            await MainActor.run { [weak self] in
                guard let self else { return }
                switch result {
                case .succeeded:
                    self.viewModel.showToast(OmniL10n.tr(enabled ? "toast.startupItemEnabled" : "toast.startupItemDisabled"))
                    self.refreshStartupItems()
                case .succeededStillRunning:
                    self.viewModel.showToast(OmniL10n.tr("toast.startupItemTrashedStillRunning"))
                    self.refreshStartupItems()
                case .requiresAdministrator(let reason):
                    self.viewModel.showToast(OmniL10n.trFormat("toast.startupItemAdminRequired", reason))
                case .failed(let message):
                    self.viewModel.showToast(OmniL10n.trFormat("toast.startupItemActionFailed", message))
                }
            }
        }
    }

    func moveStartupItemToTrash(_ item: OmniStartupItem) {
        let provider = startupItemsProvider
        Task { [weak self] in
            let result = await provider.moveItemToTrash(item)
            await MainActor.run { [weak self] in
                guard let self else { return }
                switch result {
                case .succeeded:
                    self.viewModel.showToast(OmniL10n.tr("toast.startupItemTrashed"))
                    self.refreshStartupItems()
                case .succeededStillRunning:
                    self.viewModel.showToast(OmniL10n.tr("toast.startupItemTrashedStillRunning"))
                    self.refreshStartupItems()
                case .requiresAdministrator(let reason):
                    self.viewModel.showToast(OmniL10n.trFormat("toast.startupItemAdminRequired", reason))
                case .failed(let message):
                    self.viewModel.showToast(OmniL10n.trFormat("toast.startupItemActionFailed", message))
                }
            }
        }
    }

    func sendMediaControlAndRefresh(_ command: OmniMediaControlCommand) {
        let provider = nowPlayingProvider
        let preferredPlayer = currentScene.nowPlaying.playerName
        let allowAutomation = currentScene.readsRunningMediaTrackInfo || currentScene.showsNowPlayingCapsule
        Task { @MainActor [weak self] in
            let dispatched = await provider.controlPlayback(
                command,
                preferredPlayer: preferredPlayer,
                allowAutomation: allowAutomation
            )
            guard let self else { return }
            if !dispatched {
                self.viewModel.showToast(OmniL10n.tr("toast.mediaControlNeedsPermission"))
                return
            }
            guard self.currentScene.readsRunningMediaTrackInfo || self.currentScene.showsNowPlayingCapsule else { return }
            try? await Task.sleep(nanoseconds: 280_000_000)
            self.refreshNowPlayingMetadata()
        }
    }

    func seekMediaPosition(_ seconds: Double) {
        let provider = nowPlayingProvider
        let preferredPlayer = currentScene.nowPlaying.playerName
        let allowAutomation = currentScene.readsRunningMediaTrackInfo || currentScene.showsNowPlayingCapsule
        Task { @MainActor [weak self] in
            let ok = await provider.seek(
                toSeconds: seconds,
                preferredPlayer: preferredPlayer,
                allowAutomation: allowAutomation
            )
            guard let self, ok else { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
            self.refreshNowPlayingMetadata()
        }
    }

    func refreshNowPlayingMetadata() {
        guard currentScene.readsRunningMediaTrackInfo || currentScene.showsNowPlayingCapsule else {
            if currentScene.nowPlaying != .empty {
                currentScene.nowPlaying = .empty
                refreshUI()
            }
            return
        }
        let provider = nowPlayingProvider
        Task { [weak self] in
            let snapshot = await provider.queryRunningTrackIfAuthorized(allowQuery: true)
            await MainActor.run { [weak self] in
                guard let self,
                      self.currentScene.readsRunningMediaTrackInfo || self.currentScene.showsNowPlayingCapsule else {
                    return
                }
                if !self.currentScene.nowPlaying.hasSameDisplayState(as: snapshot) {
                    self.currentScene.nowPlaying = snapshot
                    self.refreshUI()
                }
            }
        }
    }

    func evaluateAndSyncHardwareChargeLimit(forceSync: Bool) {
        let helper = OmniPrivilegedHelperManager.shared
        guard currentScene.isInternalBatteryPresent,
              currentScene.hardwareChargeLimitEnabled,
              helper.refreshStatus().isReadyForXPC else {
            return
        }
        let pctNow = Int((currentScene.batteryLevel * 100.0).rounded())
        if currentScene.isTemporaryFullChargeActive && currentScene.batteryLevel >= 0.995 {
            currentScene.isTemporaryFullChargeActive = false
        }
        let currentStatus = currentScene.hardwareChargeLimitStatus
        let desiredInhibit = OmniChargeLimitPolicy.shouldInhibitCharging(
            currentPercent: pctNow,
            targetPercent: currentScene.hardwareChargeLimitPercent,
            temporaryFullCharge: currentScene.isTemporaryFullChargeActive,
            currentlyInhibited: currentStatus.chargingInhibited
        )
        let targetLimit = currentScene.isTemporaryFullChargeActive ? 100 : currentScene.hardwareChargeLimitPercent
        let needsWrite = forceSync
            || !currentStatus.supported
            || desiredInhibit != currentStatus.chargingInhibited
            || (currentStatus.backendKey == "BCLM" && currentStatus.hardwareLimitPercent != (desiredInhibit ? targetLimit : 100))
        guard needsWrite else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await helper.setChargeLimitControl(
                inhibitCharging: desiredInhibit,
                targetPercent: targetLimit
            )
            self.currentScene.hardwareChargeLimitStatus = helper.liveChargeLimitStatus
            self.viewModel.powerHelperLastError = result.errorMessage ?? helper.lastErrorMessage
            if !result.succeeded {
                self.currentScene.hardwareChargeLimitEnabled = false
                let detail = result.errorMessage ?? OmniL10n.tr("toast.powerHelperFailed")
                self.viewModel.showToast(OmniL10n.trFormat("toast.chargeLimitWriteFailed", detail))
            } else if forceSync {
                let msgKey = desiredInhibit ? "toast.chargeLimitInhibited" : "toast.chargeLimitEnabled"
                self.viewModel.showToast(OmniL10n.trFormat(msgKey, self.currentScene.hardwareChargeLimitPercent))
            }
            self.refreshUI()
        }
    }

    func refreshHighEnergyAppsIfNeeded(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastHighEnergySampleTime) >= 5.0 else { return }
        lastHighEnergySampleTime = Date()
        Task.detached(priority: .utility) {
            let apps = OmniSystemHardwareBridge.sampleTopHighEnergyApps()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.currentScene.highEnergyApps = apps
                self.refreshUI()
            }
        }
    }
}
#endif
