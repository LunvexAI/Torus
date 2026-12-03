import Foundation
import TorusCore
import TorusHardwareBridge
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
    func applyDDCWriteOutcome(_ outcome: OmniDDCWriteOutcome, displays: [OmniDDCDisplayInfo]) {
        switch outcome {
        case .verified, .clampedByDisplay:
            currentScene.ddcDisplays = displays
            refreshUI()
        case .unverified, .failed:
            let now = Date()
            if now.timeIntervalSince(lastDDCUnverifiedToastDate) > 2.0 {
                lastDDCUnverifiedToastDate = now
                viewModel.showToast(OmniL10n.tr("toast.ddcWriteUnverified"))
            }
        }
    }

    func toggleAwake(mode: OmniAwakeMode, duration: Int?) {
        Task { @MainActor in
            if self.currentScene.isAwakeEngaged {
                await self.awakeProvider.disengage()
                self.viewModel.showToast(OmniL10n.tr("toast.awakeReleased"))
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
        guard currentScene.isAwakeEngaged else { return }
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
                self.currentScene.connectedPeripherals = devices
                let alerts = await alertCoord.evaluatePeripherals(devices)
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
            self.refreshUI()
        }
    }

    /// 按需同步剪贴板后台监听与设备性能持续采样（遵循 ADR-004 零闲置唤醒契约）
    func syncVitalsAndClipboardActivation() {
        let clipboardActive = currentScene.enabledPopupSections.contains(.clipboard)
            || currentScene.showsClipboardCapsule
            || viewModel.hotKeys[.toggleClipboard] != nil
        clipboardMonitor.setEnabled(clipboardActive)
        clipboardMonitor.updatePreferences(currentScene.clipboardPreferences)
        viewModel.clipboardEntries = clipboardMonitor.entries
        viewModel.isClipboardPaused = clipboardMonitor.isPaused
        viewModel.clipboardIgnoresOnlyNextEvent = clipboardMonitor.ignoresOnlyNextEvent
        viewModel.clipboardPasteStack = clipboardMonitor.pasteStack
        viewModel.clipboardStorageByteSize = clipboardMonitor.storageByteSize
        viewModel.clipboardPreviewWidth = CGFloat(currentScene.clipboardPreferences.previewWidth)

        let requiresContinuousVitals = currentScene.requiresContinuousVitalsCapsules
            || currentScene.slotMapping.requiresContinuousVitalsSampling
        let tempMonitoring = currentScene.showsTemperatureMonitoring
        let schedule = currentScene.hardwareRefreshSchedule
        let asleep = isDisplayAsleep
        let vitalsProvider = systemVitalsProvider
        Task {
            await vitalsProvider.setTemperatureMonitoringEnabled(tempMonitoring)
            await vitalsProvider.setRefreshSchedule(schedule)
            await vitalsProvider.setDisplayAsleep(asleep)
            await vitalsProvider.setContinuousSamplingRequired(requiresContinuousVitals)
        }
        syncLocalIconPluginPolling()
    }

    /// 按需启停本地 JSON 图标插件 3 秒周期只读采样（熄屏或关闭插件胶囊时零唤醒）
    func syncLocalIconPluginPolling() {
        let shouldPoll = currentScene.showsPluginCapsule && !isDisplayAsleep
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
        Task.detached(priority: .utility) { [weak self] in
            let inspection = OmniLocalIconPluginLoader.inspectPlugins(in: dir)
            let nextSnapshot = inspection.snapshot
            await MainActor.run { [weak self] in
                guard let self else { return }
                let oldSnapshot = self.currentScene.localPluginSnapshot
                let snapChanged = (oldSnapshot?.pluginID != nextSnapshot?.pluginID)
                    || (oldSnapshot?.topLabel != nextSnapshot?.topLabel)
                    || (oldSnapshot?.bottomValue != nextSnapshot?.bottomValue)
                    || (oldSnapshot?.accentHex != nextSnapshot?.accentHex)
                    || (oldSnapshot?.tooltip != nextSnapshot?.tooltip)
                    || ((oldSnapshot == nil) != (nextSnapshot == nil))
                let diagChanged = self.viewModel.localPluginDiagnostic != inspection.diagnostic
                self.currentScene.localPluginSnapshot = nextSnapshot
                self.viewModel.localPluginDiagnostic = inspection.diagnostic
                if showToast {
                    self.viewModel.showToast(
                        OmniL10n.tr(nextSnapshot != nil ? "toast.pluginReloaded" : "toast.pluginNotFound")
                    )
                }
                if snapChanged || diagChanged || showToast {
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
            (.toggleClipboard, prefs.hotKeyToggleClipboard)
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
        #if canImport(UserNotifications)
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.bundleIdentifier != nil else {
            return
        }
        let title = OmniL10n.tr("notification.btLowBattery.title")
        let body = OmniL10n.trFormat(
            "notification.btLowBattery.body",
            alert.peripheralName,
            alert.batteryPercent
        )
        let identifier = "torus.bt.lowbattery.\(alert.peripheralID)"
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
        let input = OmniSystemHardwareBridge.readInputSources(
            usesZhongForPinyin: currentScene.usesZhongForPinyinLabel,
            capsLockOverride: capsLockOverride
        )
        currentScene.currentInputSourceLabel = input.currentLabel
        currentScene.currentInputSourceName = input.currentName
        currentScene.inputSources = input.list
    }

    func refreshAudioDevicesSnapshot() {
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
        if hasPanelEverBeenPresented, bluetoothAccessUnlocked, bluetoothAuthorizer.authorization.isGranted {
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
                    self.refreshUI()
                }
            }
        }
        hardwareSnapshotTask = task
    }

    func performWiFiScan(userInitiated: Bool = true) {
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
                        vpnDetails: OmniSystemHardwareBridge.readVPNAndProxyStatus(tunnelInterfaces: [])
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
                    guard let ethIF = primaryEthIF, let ethIP = physicalIPv4ByInterface[ethIF] else {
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

                let vpnDetails = OmniSystemHardwareBridge.readVPNAndProxyStatus(tunnelInterfaces: tunnelNames)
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
            Task { [weak self] in
                _ = await batProvider.ingestParsedSnapshot(parsed)
                await self?.evaluateAwakeFailsafeIfNeeded()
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
        }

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
