import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
#if canImport(ApplicationServices)
import ApplicationServices
#endif

// MARK: - ViewModel 交互回调绑定、设置导入导出与偏好持久化
extension OmniAppDelegate {
    func bindViewModelCallbacks() {
        locationAuthorizer.onAuthorizationChanged = { [weak self] auth in
            guard let self else { return }
            self.currentScene.wifiScanState.locationAuthorization = auth
            _ = self.presentOnboardingIfNeeded()
            self.refreshUI()
            self.settingsWindowController?.resurfaceIfVisible()
            guard auth.isUsableForWiFiScan else { return }
            self.performWiFiScan()
        }

        bluetoothAuthorizer.onAuthorizationChanged = { [weak self] auth in
            guard let self else { return }
            self.currentScene.bluetoothAuthorization = auth
            self.bluetoothAccessUnlocked = auth.isGranted
            if auth.isGranted && self.hasPanelEverBeenPresented {
                self.refreshHardwareProbes()
                self.triggerBluetoothScan()
            }
            self.refreshUI()
            self.settingsWindowController?.resurfaceIfVisible()
        }

        viewModel.onToggleAwake = { [weak self] mode, duration in
            self?.toggleAwake(mode: mode, duration: duration)
        }

        viewModel.onSelectAwakeMode = { [weak self] newMode in
            guard let self else { return }
            self.currentScene.awakeMode = newMode
            let modeTitle = (newMode == .lockScreenAllowed)
                ? OmniL10n.tr("console.awake.mode.lockScreen.title")
                : OmniL10n.tr("console.awake.mode.displayOn.title")
            let targetTimeout = self.currentScene.isAwakeEngaged
                ? (self.currentScene.awakeRemainingSeconds ?? self.currentScene.awakeSelectedDuration)
                : self.currentScene.awakeSelectedDuration
            let preservedTotal = self.currentScene.isAwakeEngaged
                ? self.currentScene.awakeTotalSeconds
                : self.currentScene.awakeSelectedDuration
            let wasEngaged = self.currentScene.isAwakeEngaged
            Task { @MainActor in
                let ok = await self.awakeProvider.engage(mode: newMode, timeoutSeconds: targetTimeout)
                guard ok else {
                    self.viewModel.showToast(OmniL10n.tr("toast.awakeFailed"))
                    self.refreshUI()
                    return
                }
                self.currentScene.isAwakeEngaged = await self.awakeProvider.isEngaged
                self.currentScene.awakeRemainingSeconds = await self.awakeProvider.secondsRemaining
                self.currentScene.awakeTotalSeconds = preservedTotal
                if wasEngaged {
                    self.viewModel.showToast(OmniL10n.trFormat("toast.modeSwitched", modeTitle))
                } else {
                    self.viewModel.showToast(OmniL10n.trFormat("toast.awakeEngaged", modeTitle))
                }
                await self.evaluateAwakeFailsafeIfNeeded()
                self.refreshUI()
            }
        }

        viewModel.onSelectAwakeDuration = { [weak self] newDuration in
            guard let self else { return }
            self.currentScene.awakeSelectedDuration = newDuration
            let label = newDuration.map { OmniL10n.trFormat("toast.duration.minutes", $0 / 60) } ?? OmniL10n.tr("toast.duration.infinite")
            let wasEngaged = self.currentScene.isAwakeEngaged
            Task { @MainActor in
                let ok = await self.awakeProvider.engage(mode: self.currentScene.awakeMode, timeoutSeconds: newDuration)
                guard ok else {
                    self.viewModel.showToast(OmniL10n.tr("toast.awakeFailed"))
                    self.refreshUI()
                    return
                }
                self.currentScene.isAwakeEngaged = await self.awakeProvider.isEngaged
                self.currentScene.awakeRemainingSeconds = await self.awakeProvider.secondsRemaining
                self.currentScene.awakeTotalSeconds = newDuration
                if wasEngaged {
                    self.viewModel.showToast(OmniL10n.trFormat("toast.durationSet", label))
                } else {
                    let modeTitle = (self.currentScene.awakeMode == .lockScreenAllowed)
                        ? OmniL10n.tr("console.awake.mode.lockScreen.title")
                        : OmniL10n.tr("console.awake.mode.displayOn.title")
                    self.viewModel.showToast(OmniL10n.trFormat("toast.awakeEngaged", modeTitle))
                }
                await self.evaluateAwakeFailsafeIfNeeded()
                self.refreshUI()
            }
        }

        viewModel.onRefreshBatteryDetails = { [weak self] in
            self?.refreshBatteryHardwareSnapshot()
            self?.refreshHighEnergyAppsIfNeeded(force: true)
        }

        viewModel.onToggleFullCharge = { [weak self] enabled in
            guard let self else { return }
            let helper = OmniPrivilegedHelperManager.shared
            guard self.currentScene.isInternalBatteryPresent,
                  self.currentScene.hardwareChargeLimitEnabled,
                  helper.refreshStatus().isReadyForXPC else {
                // 未开启特权硬件充电上限写控时，诚实跳转系统电池设置，绝不伪造充至 100% 状态
                self.viewModel.showToast(OmniL10n.tr("toast.openingBatterySettings"))
                for candidate in OmniSystemSettingsRoute.candidates(for: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                    guard let url = URL(string: candidate) else { continue }
                    if NSWorkspace.shared.open(url) { break }
                }
                return
            }
            self.currentScene.isTemporaryFullChargeActive = enabled
            self.evaluateAndSyncHardwareChargeLimit(forceSync: true)
            self.refreshUI()
        }

        viewModel.onUpdateHardwareChargeLimit = { [weak self] enabled, percent in
            guard let self else { return }
            let clamped = max(50, min(95, percent))
            self.currentScene.hardwareChargeLimitPercent = clamped
            let helper = OmniPrivilegedHelperManager.shared
            guard self.currentScene.isInternalBatteryPresent else {
                self.currentScene.hardwareChargeLimitEnabled = false
                self.refreshUI()
                return
            }
            guard helper.refreshStatus().isReadyForXPC else {
                self.currentScene.hardwareChargeLimitEnabled = false
                if enabled {
                    self.viewModel.showToast(OmniL10n.tr("toast.powerHelperRequired"))
                    self.viewModel.navigateToSettings(channel: .powerAndAwake)
                    self.viewModel.onOpenSettingsWindow(.powerAndAwake)
                }
                self.refreshUI()
                return
            }
            self.currentScene.hardwareChargeLimitEnabled = enabled
            if !enabled {
                self.currentScene.isTemporaryFullChargeActive = false
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let res = await helper.setChargeLimitControl(inhibitCharging: false, targetPercent: 100)
                    self.currentScene.hardwareChargeLimitStatus = helper.liveChargeLimitStatus
                    self.viewModel.powerHelperLastError = res.errorMessage ?? helper.lastErrorMessage
                    if res.succeeded {
                        self.viewModel.showToast(OmniL10n.tr("toast.chargeLimitDisabled"))
                    }
                    self.refreshUI()
                }
            } else {
                self.evaluateAndSyncHardwareChargeLimit(forceSync: true)
            }
            self.refreshUI()
        }

        viewModel.onToggleLowPowerMode = { [weak self] enabled in
            guard let self else { return }
            let helper = OmniPrivilegedHelperManager.shared
            if helper.refreshStatus() == .enabled {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let ok = await helper.setLowPowerMode(enabled)
                    self.viewModel.powerHelperLastError = helper.lastErrorMessage
                    self.currentScene.isLowPowerModeEnabled = helper.livePowerModes.supported
                        ? helper.livePowerModes.lowPowerMode
                        : ProcessInfo.processInfo.isLowPowerModeEnabled
                    self.currentScene.highPowerModeSupported = helper.livePowerModes.highPowerModeSupported
                    let failMsg = helper.lastErrorMessage.map { OmniL10n.trFormat("toast.powerHelperFailedDetail", $0) }
                        ?? OmniL10n.tr("toast.powerHelperFailed")
                    self.viewModel.showToast(
                        ok ? OmniL10n.tr(self.currentScene.isLowPowerModeEnabled ? "toast.lowPowerEnabled" : "toast.lowPowerDisabled")
                           : failMsg
                    )
                    self.refreshUI()
                }
            } else {
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.viewModel.showToast(OmniL10n.tr("toast.openingBatterySettings"))
                for candidate in OmniSystemSettingsRoute.candidates(for: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                    guard let url = URL(string: candidate) else { continue }
                    if NSWorkspace.shared.open(url) { break }
                }
                self.currentScene.isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
                self.refreshUI()
            }
        }

        viewModel.onToggleHighPowerMode = { [weak self] enabled in
            guard let self else { return }
            let helper = OmniPrivilegedHelperManager.shared
            guard helper.refreshStatus() == .enabled else {
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.viewModel.showToast(OmniL10n.tr("toast.powerHelperRequired"))
                self.viewModel.navigateToSettings(channel: .powerAndAwake)
                self.viewModel.onOpenSettingsWindow(.powerAndAwake)
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                let ok = await helper.setHighPowerMode(enabled)
                let modes = helper.livePowerModes
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.currentScene.isHighPowerModeEnabled = modes.highPowerMode
                self.currentScene.highPowerModeSupported = modes.highPowerModeSupported
                let failMsg = helper.lastErrorMessage.map { OmniL10n.trFormat("toast.powerHelperFailedDetail", $0) }
                    ?? OmniL10n.tr("toast.powerHelperFailed")
                self.viewModel.showToast(
                    ok ? OmniL10n.tr(self.currentScene.isHighPowerModeEnabled ? "toast.highPowerEnabled" : "toast.highPowerDisabled")
                       : failMsg
                )
                self.refreshUI()
            }
        }

        viewModel.onToggleClamshellDisableSleep = { [weak self] disabled in
            guard let self else { return }
            if disabled && self.currentScene.isInternalBatteryPresent && !self.currentScene.isPluggedIn {
                self.viewModel.showToast(OmniL10n.tr("toast.clamshellRequiresAC"))
                return
            }
            let helper = OmniPrivilegedHelperManager.shared
            guard helper.refreshStatus() == .enabled else {
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.viewModel.showToast(OmniL10n.tr("toast.powerHelperRequired"))
                self.viewModel.navigateToSettings(channel: .powerAndAwake)
                self.viewModel.onOpenSettingsWindow(.powerAndAwake)
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                let ok = await helper.setDisableSleep(disabled)
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.currentScene.isClamshellSleepDisabled = helper.livePowerModes.disableSleep
                let failMsg = helper.lastErrorMessage.map { OmniL10n.trFormat("toast.powerHelperFailedDetail", $0) }
                    ?? OmniL10n.tr("toast.powerHelperFailed")
                self.viewModel.showToast(
                    ok ? OmniL10n.tr(self.currentScene.isClamshellSleepDisabled ? "toast.clamshellEnabled" : "toast.clamshellDisabled")
                       : failMsg
                )
                self.refreshUI()
            }
        }

        viewModel.onRegisterPrivilegedHelper = { [weak self] in
            guard let self else { return }
            let helper = OmniPrivilegedHelperManager.shared
            let status = helper.registerDaemon()
            self.currentScene.privilegedHelperStatus = status
            self.viewModel.powerHelperLastError = helper.lastErrorMessage
            Task { @MainActor [weak self] in
                let modes = await helper.refreshPowerModesViaXPC()
                let limitStatus = await helper.refreshChargeLimitStatusViaXPC()
                guard let self else { return }
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.currentScene.isLowPowerModeEnabled = modes.lowPowerMode
                self.currentScene.isHighPowerModeEnabled = modes.highPowerMode
                self.currentScene.highPowerModeSupported = modes.highPowerModeSupported
                self.currentScene.isClamshellSleepDisabled = modes.supported ? modes.disableSleep : false
                self.currentScene.hardwareChargeLimitStatus = limitStatus
                self.refreshUI()
            }
            if status == .requiresApproval {
                self.viewModel.showToast(OmniL10n.tr("toast.powerHelperNeedsApproval"))
            } else if status == .notFound || status == .unsupported {
                self.viewModel.showToast(OmniL10n.tr("toast.powerHelperNotBundled"))
            }
            self.refreshUI()
        }

        viewModel.onUnregisterPrivilegedHelper = { [weak self] in
            guard let self else { return }
            Task { @MainActor [weak self] in
                let helper = OmniPrivilegedHelperManager.shared
                let status = await helper.unregisterDaemon()
                let modes = await helper.refreshPowerModesViaXPC()
                let limitStatus = await helper.refreshChargeLimitStatusViaXPC()
                guard let self else { return }
                self.currentScene.privilegedHelperStatus = status
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.currentScene.highPowerModeSupported = modes.highPowerModeSupported
                self.currentScene.isClamshellSleepDisabled = false
                self.currentScene.hardwareChargeLimitEnabled = false
                self.currentScene.isTemporaryFullChargeActive = false
                self.currentScene.hardwareChargeLimitStatus = limitStatus
                self.refreshUI()
            }
        }

        viewModel.onRefreshPrivilegedHelperStatus = { [weak self] in
            guard let self else { return }
            let helper = OmniPrivilegedHelperManager.shared
            let status = helper.refreshStatus()
            self.currentScene.privilegedHelperStatus = status
            self.viewModel.powerHelperLastError = helper.lastErrorMessage
            Task { @MainActor [weak self] in
                let modes = await helper.refreshPowerModesViaXPC()
                let limitStatus = await helper.refreshChargeLimitStatusViaXPC()
                guard let self else { return }
                self.viewModel.powerHelperLastError = helper.lastErrorMessage
                self.currentScene.isLowPowerModeEnabled = modes.lowPowerMode
                self.currentScene.isHighPowerModeEnabled = modes.highPowerMode
                self.currentScene.highPowerModeSupported = modes.highPowerModeSupported
                self.currentScene.isClamshellSleepDisabled = modes.supported ? modes.disableSleep : false
                self.currentScene.hardwareChargeLimitStatus = limitStatus
                self.refreshUI()
            }
        }

        viewModel.onOpenLoginItemsSettings = {
            OmniPrivilegedHelperManager.shared.openLoginItemsSettings()
        }

        viewModel.onToggleWiFiPower = { [weak self] enabled in
            guard let self else { return }
            self.scanWorker.writePower(enabled) { [weak self] succeeded in
                guard let self else { return }
                if succeeded {
                    self.currentScene.wifiPowerOn = enabled
                    self.viewModel.showToast(enabled ? OmniL10n.tr("toast.wifiOn") : OmniL10n.tr("toast.wifiOff"))
                    self.refreshHardwareProbes()
                    self.refreshUI()
                    if enabled { self.performWiFiScan(userInitiated: true) }
                } else {
                    self.viewModel.showToast(OmniL10n.tr("toast.wifiPowerFailed"))
                    self.viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.wifi-settings-extension")
                    self.scanWorker.read(
                        performScan: false,
                        skipIfBusy: true,
                        wifiNameAuthorized: self.locationAuthorizer.authorization.isUsableForWiFiScan
                    ) { [weak self] probe in
                        guard let self else { return }
                        self.currentScene.wifiPowerOn = probe.powerOn
                        self.currentScene.wifiServiceActive = probe.serviceActive
                        self.currentScene.wifiLinkState = probe.linkState
                        self.refreshUI()
                    }
                }
            }
        }

        viewModel.onScanWiFiNetworks = { [weak self] in
            self?.performWiFiScan()
        }

        viewModel.onConnectWiFi = { [weak self] item, password in
            guard let self else { return }
            let ssid = item.ssid.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !ssid.isEmpty else { return }
            let isKnown = item.isKnown || self.currentScene.wifiKnownSSIDs.contains(ssid)
            self.viewModel.connectingWiFiSSID = ssid
            self.scanWorker.connect(
                ssid: ssid,
                password: password,
                isSecure: item.isSecure,
                isKnown: isKnown,
                bssid: item.bssid
            ) { [weak self] result in
                guard let self else { return }
                self.viewModel.connectingWiFiSSID = nil
                switch result {
                case .connected(let connectedSSID):
                    self.viewModel.passwordPromptWiFiSSID = nil
                    self.viewModel.showToast(OmniL10n.trFormat("toast.wifiConnected", connectedSSID))
                    self.refreshNetworkMetadata()
                    self.performWiFiScan(userInitiated: true)
                case .requiresPassword(let targetSSID):
                    self.viewModel.passwordPromptWiFiSSID = targetSSID
                case .failed(let reason):
                    self.viewModel.showToast(OmniL10n.trFormat("toast.wifiConnectFailed", ssid, reason))
                }
                self.refreshUI()
            }
        }

        viewModel.onDisconnectWiFi = { [weak self] in
            guard let self else { return }
            self.scanWorker.disconnect { [weak self] succeeded in
                guard let self else { return }
                self.viewModel.passwordPromptWiFiSSID = nil
                if succeeded {
                    self.viewModel.showToast(OmniL10n.tr("toast.wifiDisconnected"))
                } else {
                    self.viewModel.showToast(OmniL10n.tr("toast.wifiDisconnectFailed"))
                }
                self.refreshNetworkMetadata()
                self.performWiFiScan(userInitiated: true)
                self.refreshUI()
            }
        }

        viewModel.onRequestWiFiLocationPermission = { [weak self] in
            guard let self else { return }
            switch self.locationAuthorizer.requestAccess() {
            case .openSettings:
                self.viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
            case .requested:
                self.viewModel.showToast(OmniL10n.tr("toast.wifiLocationPermissionRequested"))
            case .notNeeded:
                self.performWiFiScan(userInitiated: true)
            }
        }

        viewModel.onRequestBluetoothPermission = { [weak self] in
            guard let self else { return }
            switch self.bluetoothAuthorizer.requestAccess() {
            case .openSettings:
                self.viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
            case .requested:
                break
            case .notNeeded:
                self.currentScene.bluetoothAuthorization = self.bluetoothAuthorizer.authorization
                self.bluetoothAccessUnlocked = self.bluetoothAuthorizer.authorization.isGranted
                self.refreshUI()
            }
        }

        viewModel.onCompleteOnboarding = { [weak self] in
            guard let self else { return }
            self.bluetoothAuthorizer.refreshFromSystem()
            self.currentScene.bluetoothAuthorization = self.bluetoothAuthorizer.authorization
            guard self.bluetoothAuthorizer.authorization.isGranted,
                  self.locationAuthorizer.authorization.isUsableForWiFiScan else {
                self.refreshUI()
                return
            }
            self.hasPersistedOnboardingCompletion = true
            self.hasDismissedOnboardingInCurrentSession = true
            self.viewModel.showsOnboarding = false
            let appearanceSnapshot = OmniPreferencesStore.AppearancePreferences(scene: self.currentScene)
            self.lastPersistedAppearance = appearanceSnapshot
            let prefStore = self.preferencesStore
            Task {
                var prefs = await prefStore.currentPreferences()
                prefs.hasCompletedOnboarding = true
                prefs.appearance = appearanceSnapshot
                await prefStore.save(prefs)
            }
            self.applyActivationPolicyForCurrentState(needsOnboarding: false)
            self.settingsWindowController?.closeSettingsWindow()
            self.hasPanelEverBeenPresented = true
            self.bluetoothAccessUnlocked = true
            self.refreshHardwareProbes()
            self.triggerBluetoothScan()
            self.performWiFiScan(userInitiated: true)
            self.refreshUI()
            self.statusController?.presentPanelOnStartup()
        }

        viewModel.onSkipOnboarding = { [weak self] in
            guard let self else { return }
            // 仅隐藏本次引导，不伪造 hasCompletedOnboarding，也不解锁未授权权限
            self.hasDismissedOnboardingInCurrentSession = true
            self.viewModel.showsOnboarding = false
            self.applyActivationPolicyForCurrentState(needsOnboarding: false)
            self.settingsWindowController?.closeSettingsWindow()
            self.hasPanelEverBeenPresented = true
            self.refreshHardwareProbes()
            self.refreshUI()
            self.statusController?.presentPanelOnStartup()
        }

        viewModel.onOpenOnboardingSettings = { urlString in
            for candidate in OmniSystemSettingsRoute.candidates(for: urlString) {
                guard let url = URL(string: candidate) else { continue }
                if NSWorkspace.shared.open(url) { break }
            }
        }

        viewModel.onVolumeChanged = { [weak self] newVol in
            guard let self else { return }
            let clamped = max(0.0, min(1.0, newVol))
            if clamped > 0.01 {
                self.lastNonZeroOutputVolume = clamped
            }
            self.currentScene.masterVolume = clamped
            self.currentScene.isMuted = (clamped <= 0.001)
            self.refreshUI()
            Task {
                _ = await self.audioProvider.updateAudioState(
                    volume: clamped,
                    isMuted: clamped <= 0.001,
                    writeToHardware: true
                )
            }
        }

        viewModel.onToggleMute = { [weak self] in
            guard let self else { return }
            let nextMuted = !self.currentScene.isMuted
            if self.currentScene.masterVolume > 0.01 {
                self.lastNonZeroOutputVolume = self.currentScene.masterVolume
            }
            let targetVol: Double = nextMuted
                ? self.currentScene.masterVolume
                : (self.currentScene.masterVolume <= 0.01 ? max(0.15, self.lastNonZeroOutputVolume) : self.currentScene.masterVolume)
            self.currentScene.isMuted = nextMuted
            self.currentScene.masterVolume = targetVol
            self.viewModel.showToast(nextMuted ? OmniL10n.tr("toast.audioMuted") : OmniL10n.tr("toast.audioUnmuted"))
            self.refreshUI()
            Task {
                _ = await self.audioProvider.updateAudioState(
                    volume: targetVol,
                    isMuted: nextMuted,
                    writeToHardware: true
                )
            }
        }

        viewModel.onSelectOutputDevice = { [weak self] devID in
            guard let self else { return }
            let targetName = self.currentScene.outputDevices.first(where: { $0.id == devID })?.name
            Task { [weak self] in
                guard let self else { return }
                let ok = await self.audioProbeGate.perform {
                    OmniSystemHardwareBridge.selectOutputDevice(id: devID)
                }
                guard ok == true else { return }
                await MainActor.run {
                    if let targetName {
                        self.currentScene.currentOutputDeviceName = targetName
                    }
                    self.viewModel.showToast(OmniL10n.trFormat("toast.audioSwitched", targetName ?? self.currentScene.currentOutputDeviceName))
                    self.refreshAudioDevicesSnapshot()
                    self.refreshUI()
                }
            }
        }

        viewModel.onSelectListeningMode = { [weak self] devID, mode in
            guard let self else { return }
            let targetDevice = self.currentScene.outputDevices.first(where: { $0.id == devID })
            let targetName = targetDevice?.name
            let targetAddress = self.currentScene.connectedPeripherals.first {
                guard let name = targetName else { return false }
                return $0.name.localizedCaseInsensitiveContains(name) || name.localizedCaseInsensitiveContains($0.name)
            }?.id
            Task { [weak self] in
                guard let self else { return }
                let ok = await self.audioProbeGate.perform {
                    OmniSystemHardwareBridge.setBluetoothListeningMode(
                        deviceID: devID,
                        deviceName: targetName,
                        deviceAddress: targetAddress,
                        mode: mode
                    )
                } ?? false
                await MainActor.run {
                    if ok {
                        self.activeCustomListeningModes[devID] = mode
                    }
                    let modeTitle = OmniL10n.tr("listeningMode." + mode.rawValue)
                    self.viewModel.showToast(ok ? OmniL10n.trFormat("toast.listeningModeSwitched", modeTitle) : OmniL10n.tr("toast.listeningModeUnsupported"))
                    self.refreshAudioDevicesSnapshot()
                    self.refreshUI()
                }
            }
        }

        viewModel.onInputVolumeChanged = { [weak self] newVol in
            guard let self else { return }
            let clamped = max(0.0, min(1.0, newVol))
            if clamped > 0.01 {
                self.lastNonZeroInputVolume = clamped
            }
            self.currentScene.inputVolume = clamped
            self.currentScene.isInputMuted = (clamped <= 0.001)
            self.refreshUI()
            let gate = self.audioProbeGate
            Task {
                _ = await gate.perform {
                    OmniSystemHardwareBridge.setInputVolume(clamped, muted: clamped <= 0.001)
                }
            }
        }

        viewModel.onToggleInputMute = { [weak self] in
            guard let self else { return }
            let nextMuted = !self.currentScene.isInputMuted
            if self.currentScene.inputVolume > 0.01 {
                self.lastNonZeroInputVolume = self.currentScene.inputVolume
            }
            let targetVol: Double = nextMuted
                ? self.currentScene.inputVolume
                : (self.currentScene.inputVolume <= 0.01 ? max(0.25, self.lastNonZeroInputVolume) : self.currentScene.inputVolume)
            self.currentScene.isInputMuted = nextMuted
            self.currentScene.inputVolume = targetVol
            self.viewModel.showToast(nextMuted ? OmniL10n.tr("toast.inputMuted") : OmniL10n.tr("toast.inputUnmuted"))
            self.refreshUI()
            let gate = self.audioProbeGate
            Task { [weak self] in
                _ = await gate.perform {
                    OmniSystemHardwareBridge.setInputVolume(targetVol, muted: nextMuted)
                }
                await MainActor.run { [weak self] in
                    self?.refreshAudioDevicesSnapshot()
                }
            }
        }

        viewModel.onSelectInputDevice = { [weak self] devID in
            guard let self else { return }
            let targetName = self.currentScene.inputDevices.first(where: { $0.id == devID })?.name
            Task { [weak self] in
                guard let self else { return }
                let ok = await self.audioProbeGate.perform {
                    OmniSystemHardwareBridge.selectInputDevice(id: devID)
                }
                guard ok == true else { return }
                await MainActor.run {
                    if let targetName {
                        self.currentScene.currentInputDeviceName = targetName
                    }
                    self.viewModel.showToast(OmniL10n.trFormat("toast.inputSwitched", targetName ?? self.currentScene.currentInputDeviceName))
                    self.refreshAudioDevicesSnapshot()
                    self.refreshUI()
                }
            }
        }

        viewModel.onDDCBrightnessChanged = { [weak self] displayID, newBrightness in
            guard let self else { return }
            let clamped = max(0.0, min(1.0, newBrightness))
            let ddc = self.ddcController
            self.ddcWriteGeneration &+= 1
            let generation = self.ddcWriteGeneration
            Task { [weak self] in
                let outcome = await ddc.setBrightness(displayID: displayID, brightness: clamped, allowSoftwareFallback: false)
                let displays = await ddc.cachedDisplays()
                await MainActor.run {
                    guard self?.ddcWriteGeneration == generation else { return }
                    self?.applyDDCWriteOutcome(outcome, displays: displays)
                }
            }
        }

        viewModel.onDDCSoftwareBrightnessChanged = { [weak self] displayID, newBrightness in
            guard let self else { return }
            let clamped = max(0.0, min(1.0, newBrightness))
            let ddc = self.ddcController
            self.ddcWriteGeneration &+= 1
            let generation = self.ddcWriteGeneration
            Task { [weak self] in
                let outcome = await ddc.setBrightness(displayID: displayID, brightness: clamped, allowSoftwareFallback: true)
                let displays = await ddc.cachedDisplays()
                await MainActor.run {
                    guard self?.ddcWriteGeneration == generation else { return }
                    self?.applyDDCWriteOutcome(outcome, displays: displays)
                }
            }
        }

        viewModel.onDDCInputSourceSelected = { [weak self] displayID, inputSource in
            guard let self else { return }
            let ddc = self.ddcController
            Task { [weak self] in
                let outcome = await ddc.setInputSource(displayID: displayID, inputSource: inputSource)
                let displays = await ddc.cachedDisplays()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.currentScene.ddcDisplays = displays
                    self.refreshUI()
                    if outcome.verifiedActualValue != nil {
                        self.viewModel.showToast(OmniL10n.trFormat("toast.ddcInputSwitched", inputSource.displayName))
                    } else {
                        self.viewModel.showToast(OmniL10n.tr("toast.ddcInputFailed"))
                    }
                }
            }
        }

        viewModel.onDisplayModeSelected = { [weak self] displayID, option in
            guard let self else { return }
            let ddc = self.ddcController
            Task { [weak self] in
                let applied = await Task.detached(priority: .userInitiated) {
                    OmniDisplayModeProvider.applyMode(option, to: displayID)
                }.value
                if applied {
                    let displays = await ddc.refreshTopology(forceReprobeUnsupported: false)
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.currentScene.ddcDisplays = displays
                        self.refreshUI()
                        self.viewModel.showToast(OmniL10n.trFormat("toast.displayModeSwitched", option.displaySummary))
                    }
                } else {
                    await MainActor.run { [weak self] in
                        self?.viewModel.showToast(OmniL10n.tr("toast.displayModeFailed"))
                    }
                }
            }
        }

        viewModel.onDisplayRotationSelected = { [weak self] displayID, rotation in
            guard let self else { return }
            let ddc = self.ddcController
            Task { [weak self] in
                let rotated = await Task.detached(priority: .userInitiated) {
                    OmniDisplayModeProvider.applyRotation(rotation, to: displayID)
                }.value
                if rotated {
                    let displays = await ddc.refreshTopology(forceReprobeUnsupported: false)
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.currentScene.ddcDisplays = displays
                        self.refreshUI()
                        self.viewModel.showToast(OmniL10n.trFormat("toast.displayRotationSwitched", rotation.shortLabel))
                    }
                } else {
                    await MainActor.run { [weak self] in
                        self?.viewModel.showToast(OmniL10n.tr("toast.displayRotationFailed"))
                    }
                }
            }
        }

        viewModel.onRefreshSystemVitals = { [weak self] in
            guard let self else { return }
            let provider = self.systemVitalsProvider
            Task { [weak self] in
                if await MainActor.run(body: { self?.currentScene.systemVitals.isSupported == false }),
                   let cached = await provider.cachedRecentSnapshot(maxAge: 300.0) {
                    await MainActor.run { [weak self] in
                        guard let self, self.currentScene.systemVitals.isSupported == false else { return }
                        self.currentScene.systemVitals = cached
                        self.refreshUI()
                    }
                }
                let snap = await provider.sampleOnce()
                await MainActor.run {
                    self?.currentScene.systemVitals = snap
                    self?.refreshUI()
                }
            }
        }

        viewModel.onToggleSystemVPN = { [weak self] serviceID, connect in
            guard let self else { return }
            Task { [weak self] in
                let ok = await Task.detached(priority: .userInitiated) {
                    OmniSystemHardwareBridge.setSystemVPNConnected(connect, serviceID: serviceID)
                }.value
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.viewModel.showToast(OmniL10n.tr(ok ? (connect ? "toast.vpnConnected" : "toast.vpnDisconnected") : "toast.vpnToggleFailed"))
                    self.refreshNetworkMetadata()
                    self.refreshUI()
                }
            }
        }

        viewModel.onForceRefreshProcesses = { [weak self] in
            guard let self else { return }
            let provider = self.systemVitalsProvider
            Task { [weak self] in
                let snap = await provider.sampleOnce(force: true, forceProcesses: true)
                await MainActor.run {
                    self?.currentScene.systemVitals = snap
                    self?.refreshUI()
                }
            }
        }

        viewModel.onTerminateProcess = { [weak self] pids, processName, force in
            guard let self else { return }
            Task { [weak self] in
                let result = await Task.detached(priority: .userInitiated) {
                    OmniProcessGovernance.terminate(pids: pids, includeDescendants: true, force: force)
                }.value
                try? await Task.sleep(nanoseconds: 250_000_000)
                let snap = await self?.systemVitalsProvider.sampleOnce(force: true, forceProcesses: true)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if let snap {
                        self.currentScene.systemVitals = snap
                        self.refreshUI()
                    }
                    self.viewModel.showToast(
                        result.succeeded
                            ? OmniL10n.trFormat("toast.processTerminated", processName)
                            : OmniL10n.trFormat("toast.processTerminateFailed", processName)
                    )
                }
            }
        }

        viewModel.onOpenActivityMonitor = {
            let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
            NSWorkspace.shared.open(url)
        }

        viewModel.onToggleSystemDarkMode = { [weak self] in
            guard let self else { return }
            Task { [weak self] in
                let ok = await Task.detached(priority: .userInitiated) {
                    OmniSystemHardwareBridge.toggleSystemDarkMode()
                }.value
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.viewModel.isSystemDarkMode = OmniSystemHardwareBridge.isSystemDarkModeEnabled()
                    if !ok {
                        self.viewModel.showToast(OmniL10n.tr("toast.actionFailed"))
                    }
                }
            }
        }

        viewModel.onToggleNightShift = { [weak self] in
            guard let self else { return }
            Task { [weak self] in
                let result = await Task.detached(priority: .userInitiated) {
                    OmniSystemHardwareBridge.toggleNightShift()
                }.value
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.viewModel.isNightShiftEnabled = result.enabled
                    if result.ok {
                        self.viewModel.showToast(OmniL10n.tr(result.enabled ? "toast.nightShiftEnabled" : "toast.nightShiftDisabled"))
                    } else {
                        self.viewModel.showToast(OmniL10n.tr("toast.nightShiftUnavailable"))
                    }
                }
            }
        }

        viewModel.onStartScreenCleaning = { [weak self] in
            guard let self else { return }
            self.statusController?.panel.dismissPanel()
            self.statusController?.clipboardPanel.dismissPanel()
            OmniScreenCleaningController.shared.start { [weak self] in
                self?.viewModel.showToast(OmniL10n.tr("toast.cleanScreenExited"))
            }
        }

        viewModel.onLockScreenNow = { [weak self] in
            self?.statusController?.panel.dismissPanel()
            if !OmniSystemHardwareBridge.lockScreenNow() {
                self?.viewModel.showToast(OmniL10n.tr("toast.actionFailed"))
            }
        }

        viewModel.onStartScreenSaver = { [weak self] in
            self?.statusController?.panel.dismissPanel()
            if !OmniSystemHardwareBridge.startScreenSaverNow() {
                self?.viewModel.showToast(OmniL10n.tr("toast.actionFailed"))
            }
        }

        viewModel.onPinClipboardEntry = { [weak self] id in
            self?.clipboardMonitor.togglePin(id: id)
        }

        viewModel.onRemoveClipboardEntry = { [weak self] id in
            OmniClipboardPreviewCache.invalidate(id: id)
            self?.clipboardMonitor.remove(id: id)
        }

        viewModel.onDeleteClipboardEntries = { [weak self] ids in
            for id in ids {
                OmniClipboardPreviewCache.invalidate(id: id)
            }
            self?.clipboardMonitor.deleteEntries(ids: ids)
        }

        viewModel.onClearClipboardEntries = { [weak self] keepPinned in
            if keepPinned {
                let unpinnedIDs = self?.clipboardMonitor.entries.filter { !$0.isPinned }.map(\.id) ?? []
                for id in unpinnedIDs {
                    OmniClipboardPreviewCache.invalidate(id: id)
                }
                self?.clipboardMonitor.clearUnpinned()
            } else {
                OmniClipboardPreviewCache.invalidateAll()
                self?.clipboardMonitor.clearAll()
            }
            self?.viewModel.showToast(OmniL10n.tr("toast.clipboardCleared"))
        }

        viewModel.onCopyClipboardEntry = { [weak self] entry in
            self?.performClipboardSelection(entry: entry, asPlainText: false, forcePaste: nil)
        }

        viewModel.onCopyClipboardEntryPlainText = { [weak self] entry in
            self?.performClipboardSelection(entry: entry, asPlainText: true, forcePaste: false)
        }

        viewModel.onSelectClipboardEntriesWithModifiers = { [weak self] ids, modifiers in
            self?.performClipboardEntriesSelection(ids: ids, modifiers: modifiers)
        }

        viewModel.onCopyRawClipboardText = { [weak self] text in
            self?.clipboardMonitor.copyPlainStringToPasteboard(text)
            self?.viewModel.showToast(OmniL10n.tr("toast.clipboardCopiedPlain"))
        }

        viewModel.onEditClipboardEntry = { [weak self] id, customTitle, pinKey, updatedPlainText in
            OmniClipboardPreviewCache.invalidate(id: id)
            self?.clipboardMonitor.updateEntry(
                id: id,
                customTitle: customTitle,
                pinKey: pinKey,
                updatedPlainText: updatedPlainText
            )
            self?.viewModel.showToast(OmniL10n.tr("toast.clipboardEntryUpdated"))
        }

        viewModel.onReorderClipboardPins = { [weak self] source, destination in
            self?.clipboardMonitor.reorderPinnedEntries(from: source, to: destination)
        }

        viewModel.onToggleClipboardPaused = { [weak self] in
            guard let self else { return }
            self.clipboardMonitor.togglePause(ignoreOnlyNextEvent: false)
            let nextPaused = self.clipboardMonitor.isPaused
            self.viewModel.showToast(OmniL10n.tr(nextPaused ? "toast.clipboardPaused" : "toast.clipboardResumed"))
        }

        viewModel.onToggleClipboardIgnoreNextOnly = { [weak self] in
            guard let self else { return }
            self.clipboardMonitor.togglePause(ignoreOnlyNextEvent: true)
            let key = self.clipboardMonitor.isPaused ? "toast.clipboardIgnoreNext" : "toast.clipboardResumed"
            self.viewModel.showToast(OmniL10n.tr(key))
        }

        viewModel.onStopClipboardPasteStack = { [weak self] in
            self?.clipboardMonitor.stopPasteStack()
        }

        viewModel.onOpenClipboardPanel = { [weak self] in
            self?.statusController?.openClipboardPanel(forcedPosition: .statusItem)
        }

        viewModel.onDismissClipboardPanel = { [weak self] in
            self?.clipboardPanel?.dismissPanel()
        }

        viewModel.onSetClipboardSlideoutExpanded = { [weak self] expanded in
            guard let self, let panel = self.clipboardPanel else { return }
            if panel.isSlideoutExpanded == expanded && self.viewModel.clipboardSlideoutExpanded == expanded {
                return
            }
            let w = CGFloat(self.currentScene.clipboardPreferences.previewWidth)
            if expanded {
                panel.setSlideoutExpanded(true, previewWidth: w, animated: false)
                self.viewModel.clipboardMainColumnWidth = max(320, panel.contentWidth)
                self.viewModel.clipboardSlideoutExpanded = true
            } else {
                self.viewModel.clipboardSlideoutExpanded = false
                panel.setSlideoutExpanded(false, previewWidth: w, animated: false)
            }
        }

        viewModel.onToggleClipboardSlideout = { [weak self] in
            guard let self, let panel = self.clipboardPanel else { return }
            self.viewModel.onSetClipboardSlideoutExpanded(!panel.isSlideoutExpanded)
        }

        viewModel.onAdjustClipboardSlideoutWidth = { [weak self] width in
            guard let self else { return }
            let clamped = max(240.0, min(580.0, width.rounded()))
            self.viewModel.clipboardPreviewWidth = clamped
            self.clipboardPanel?.adjustSlideoutWidth(to: clamped)
            if abs(self.currentScene.clipboardPreferences.previewWidth - Double(clamped)) > 0.5 {
                self.currentScene.clipboardPreferences.previewWidth = Double(clamped)
                self.refreshUI()
            }
        }

        viewModel.onSetClipboardPanelSuppressAutoClose = { [weak self] suppress in
            self?.clipboardPanel?.suppressAutoClose = suppress
        }

        viewModel.onLoadClipboardImageData = { [weak self] id in
            self?.clipboardMonitor.loadImageData(for: id)
        }

        viewModel.onLoadClipboardFullText = { [weak self] entry in
            self?.clipboardMonitor.loadFullText(for: entry) ?? entry.plainTextRepresentation
        }

        viewModel.onRequestClipboardOCR = { [weak self] id in
            self?.clipboardMonitor.requestOCRIfNeeded(for: id)
        }

        viewModel.onForceRerunClipboardOCR = { [weak self] id in
            self?.clipboardMonitor.forceReRunOCR(for: id)
            self?.viewModel.showToast(OmniL10n.tr("toast.clipboardOCRRetrying"))
        }

        viewModel.onSaveClipboardSnippet = { [weak self] id, title, keyword, content in
            guard let self else { return }
            if self.clipboardMonitor.saveSnippet(id: id, title: title, keyword: keyword, content: content) != nil {
                self.viewModel.showToast(OmniL10n.tr("toast.clipboardSnippetSaved"))
            }
        }

        viewModel.onSaveEntryAsClipboardSnippet = { [weak self] entry in
            guard let self else { return }
            if self.clipboardMonitor.saveEntryAsSnippet(entry) != nil {
                self.viewModel.showToast(OmniL10n.tr("toast.clipboardSnippetSaved"))
            }
        }

        viewModel.onDeleteClipboardSnippet = { [weak self] id in
            self?.clipboardMonitor.deleteSnippet(id: id)
            self?.viewModel.showToast(OmniL10n.tr("toast.clipboardSnippetDeleted"))
        }

        viewModel.onActivateClipboardSnippet = { [weak self] snippet, modifiers in
            guard let self else { return }
            self.clipboardMonitor.activateSnippet(snippet)
            let wasFloatingPanelVisible = (self.clipboardPanel?.isVisible == true)
            if wasFloatingPanelVisible {
                self.clipboardPanel?.dismissPanel()
            }
            self.viewModel.showToast(OmniL10n.tr("toast.clipboardCopied"))
            let resolvedAction = OmniClipboardActionResolver.resolveAction(
                modifiers: modifiers,
                pasteByDefault: self.currentScene.pastesAutomaticallyOnClipboardSelect,
                removeFormattingByDefault: self.currentScene.clipboardPreferences.removeFormattingByDefault
            )
            let shouldPaste = resolvedAction == .paste
                || resolvedAction == .pasteWithoutFormatting
                || (modifiers.isEmpty && wasFloatingPanelVisible && self.currentScene.pastesAutomaticallyOnClipboardSelect)
            if shouldPaste {
                self.triggerAutoPasteIfTrusted()
            }
        }

        viewModel.onUpdateClipboardPreferences = { [weak self] nextPrefs in
            guard let self else { return }
            self.currentScene.clipboardPreferences = nextPrefs
            self.syncVitalsAndClipboardActivation()
            self.refreshUI()
        }

        viewModel.onDDCVolumeChanged = { [weak self] displayID, newVol in
            guard let self else { return }
            let clamped = max(0.0, min(1.0, newVol))
            let ddc = self.ddcController
            self.ddcWriteGeneration &+= 1
            let generation = self.ddcWriteGeneration
            Task { [weak self] in
                let outcome = await ddc.setVolume(displayID: displayID, volume: clamped)
                let displays = await ddc.cachedDisplays()
                await MainActor.run {
                    guard self?.ddcWriteGeneration == generation else { return }
                    self?.applyDDCWriteOutcome(outcome, displays: displays)
                }
            }
        }

        viewModel.onBuiltinDisplayBrightnessChanged = { [weak self] newBrightness in
            guard let self, let builtinID = self.currentScene.builtinDisplayID else { return }
            let clamped = max(0.0, min(1.0, newBrightness))
            self.builtinDisplayProbeGeneration &+= 1
            let generation = self.builtinDisplayProbeGeneration
            let gate = self.audioProbeGate
            Task { [weak self] in
                let readback = await gate.perform {
                    OmniBuiltinDisplayBrightnessBridge.setBrightness(displayID: builtinID, brightness: clamped)
                }
                await MainActor.run { [weak self] in
                    guard let self, self.builtinDisplayProbeGeneration == generation else { return }
                    if let actual = readback.flatMap({ $0 }) {
                        self.currentScene.builtinDisplayBrightness = actual
                        self.refreshUI()
                    } else {
                        self.viewModel.showToast(OmniL10n.tr("toast.builtinBrightnessFailed"))
                    }
                }
            }
        }

        viewModel.onToggleHiddenDisplay = { [weak self] displayID, hidden in
            guard let self else { return }
            var next = self.currentScene.hiddenDisplayIDs
            if hidden {
                if !next.contains(displayID) { next.append(displayID) }
            } else {
                next.removeAll { $0 == displayID }
            }
            self.currentScene.hiddenDisplayIDs = next
            self.refreshUI()
        }

        viewModel.onToggleHiddenAudioOutput = { [weak self] uid, hidden in
            guard let self else { return }
            if hidden, self.currentScene.outputDevices.first(where: { $0.uid == uid })?.isCurrent == true {
                return
            }
            var next = self.currentScene.hiddenAudioOutputUIDs
            if hidden {
                if !next.contains(uid) { next.append(uid) }
            } else {
                next.removeAll { $0 == uid }
            }
            self.currentScene.hiddenAudioOutputUIDs = next
            self.refreshUI()
        }

        viewModel.onMoveAudioOutputOrder = { [weak self] uid, delta in
            guard let self else { return }
            let base = OmniDeviceListOrganizer.organizeAudioOutputs(
                self.currentScene.outputDevices,
                orderUIDs: self.currentScene.audioOutputOrderUIDs,
                hiddenUIDs: []
            ).map(\.uid)
            let merged = self.currentScene.audioOutputOrderUIDs.filter { base.contains($0) }
                + base.filter { !self.currentScene.audioOutputOrderUIDs.contains($0) }
            self.currentScene.audioOutputOrderUIDs = OmniDeviceListOrganizer.moved(
                merged.isEmpty ? base : merged,
                id: uid,
                delta: delta
            )
            self.refreshUI()
        }

        viewModel.onResetAudioOutputCustomization = { [weak self] in
            guard let self else { return }
            self.currentScene.hiddenAudioOutputUIDs = []
            self.currentScene.audioOutputOrderUIDs = []
            self.viewModel.showToast(OmniL10n.tr("toast.deviceListReset"))
            self.refreshUI()
        }

        viewModel.onToggleHiddenAudioInput = { [weak self] uid, hidden in
            guard let self else { return }
            if hidden, self.currentScene.inputDevices.first(where: { $0.uid == uid })?.isCurrent == true {
                return
            }
            var next = self.currentScene.hiddenAudioInputUIDs
            if hidden {
                if !next.contains(uid) { next.append(uid) }
            } else {
                next.removeAll { $0 == uid }
            }
            self.currentScene.hiddenAudioInputUIDs = next
            self.refreshUI()
        }

        viewModel.onMoveAudioInputOrder = { [weak self] uid, delta in
            guard let self else { return }
            let base = OmniDeviceListOrganizer.organizeAudioInputs(
                self.currentScene.inputDevices,
                orderUIDs: self.currentScene.audioInputOrderUIDs,
                hiddenUIDs: []
            ).map(\.uid)
            let merged = self.currentScene.audioInputOrderUIDs.filter { base.contains($0) }
                + base.filter { !self.currentScene.audioInputOrderUIDs.contains($0) }
            self.currentScene.audioInputOrderUIDs = OmniDeviceListOrganizer.moved(
                merged.isEmpty ? base : merged,
                id: uid,
                delta: delta
            )
            self.refreshUI()
        }

        viewModel.onResetAudioInputCustomization = { [weak self] in
            guard let self else { return }
            self.currentScene.hiddenAudioInputUIDs = []
            self.currentScene.audioInputOrderUIDs = []
            self.viewModel.showToast(OmniL10n.tr("toast.deviceListReset"))
            self.refreshUI()
        }

        viewModel.onToggleHiddenBluetoothDevice = { [weak self] devID, hidden in
            guard let self else { return }
            var next = self.currentScene.hiddenBluetoothDeviceIDs
            if hidden {
                if !next.contains(devID) { next.append(devID) }
            } else {
                next.removeAll { $0 == devID }
            }
            self.currentScene.hiddenBluetoothDeviceIDs = next
            self.refreshUI()
        }

        viewModel.onMoveBluetoothDeviceOrder = { [weak self] devID, delta in
            guard let self else { return }
            let base = OmniDeviceListOrganizer.organizeBluetoothDevices(
                self.currentScene.connectedPeripherals,
                orderIDs: self.currentScene.bluetoothDeviceOrderIDs,
                hiddenIDs: []
            ).map(\.id)
            let merged = self.currentScene.bluetoothDeviceOrderIDs.filter { base.contains($0) }
                + base.filter { !self.currentScene.bluetoothDeviceOrderIDs.contains($0) }
            self.currentScene.bluetoothDeviceOrderIDs = OmniDeviceListOrganizer.moved(
                merged.isEmpty ? base : merged,
                id: devID,
                delta: delta
            )
            self.refreshUI()
        }

        viewModel.onResetBluetoothCustomization = { [weak self] in
            guard let self else { return }
            self.currentScene.hiddenBluetoothDeviceIDs = []
            self.currentScene.bluetoothDeviceOrderIDs = []
            self.viewModel.showToast(OmniL10n.tr("toast.deviceListReset"))
            self.refreshUI()
        }

        // 蓝牙开关：严禁乐观写入，通过硬件门控写入后回读真实状态
        viewModel.onToggleBluetoothPower = { [weak self] enabled in
            guard let self else { return }
            self.bluetoothAccessUnlocked = true
            self.bluetoothProbeGeneration &+= 1
            let generation = self.bluetoothProbeGeneration
            Task { [weak self] in
                guard let self else { return }
                let writeSucceeded = await self.bluetoothProbeGate.perform {
                    OmniSystemHardwareBridge.setBluetoothRadioPower(enabled)
                } ?? false
                try? await Task.sleep(nanoseconds: 150_000_000)
                let actualPower = await self.bluetoothProbeGate.perform {
                    OmniSystemHardwareBridge.readBluetoothRadioPower()
                }
                await MainActor.run { [weak self] in
                    guard let self, self.bluetoothProbeGeneration == generation else { return }
                    if let actualPower {
                        self.currentScene.bluetoothRadioPoweredOn = actualPower
                    }
                    if writeSucceeded && actualPower == enabled {
                        self.viewModel.showToast(enabled ? OmniL10n.tr("toast.btPoweredOn") : OmniL10n.tr("toast.btPoweredOff"))
                    } else if writeSucceeded {
                        self.viewModel.showToast(OmniL10n.tr("toast.btRequested"))
                    } else {
                        self.viewModel.showToast(OmniL10n.tr("toast.btPowerFailed"))
                    }
                    self.triggerBluetoothScan()
                    self.refreshUI()
                }
            }
        }

        viewModel.onToggleBluetoothDeviceConnection = { [weak self] addr, shouldConnect in
            guard let self else { return }
            self.bluetoothAccessUnlocked = true
            self.viewModel.showToast(shouldConnect ? OmniL10n.tr("toast.btConnecting") : OmniL10n.tr("toast.btDisconnecting"))
            let gate = self.bluetoothActionGate
            Task { [weak self] in
                let ok = await gate.perform {
                    OmniSystemHardwareBridge.setBluetoothDeviceConnected(address: addr, connect: shouldConnect)
                } ?? false
                if !ok {
                    await MainActor.run { [weak self] in
                        self?.viewModel.showToast(OmniL10n.tr("toast.btActionFailed"))
                    }
                }
                try? await Task.sleep(nanoseconds: 600_000_000)
                await MainActor.run { [weak self] in
                    self?.triggerBluetoothScan()
                }
            }
        }

        viewModel.onRefreshPeripherals = { [weak self] in
            guard let self else { return }
            self.bluetoothAccessUnlocked = true
            self.viewModel.showToast(OmniL10n.tr("toast.btScanning"))
            self.triggerBluetoothScan()
        }

        viewModel.onSelectInputSource = { [weak self] sourceID in
            guard let self else { return }
            if OmniSystemHardwareBridge.selectInputSource(id: sourceID) {
                self.refreshInputSourceSnapshot()
                self.viewModel.showToast(OmniL10n.trFormat("toast.inputSourceSwitched", self.currentScene.currentInputSourceName))
                self.refreshUI()
            } else {
                self.viewModel.showToast(OmniL10n.tr("toast.inputSourceFailed"))
            }
        }

        viewModel.onSlotMappingChanged = { [weak self] newMapping in
            guard let self else { return }
            self.currentScene.slotMapping = newMapping
            self.viewModel.showToast(OmniL10n.tr("toast.slotMappingUpdated"))
            self.syncVitalsAndClipboardActivation()
            let prefStore = self.preferencesStore
            let coordinator = self.demandCoordinator
            let existing = self.backgroundSlotToken
            let needsNet = self.currentScene.showsNetworkCapsule
            Task { [weak self] in
                var prefs = await prefStore.currentPreferences()
                prefs.slotMapping = newMapping
                await prefStore.save(prefs)
                let nextToken = await coordinator.syncSlotMapping(
                    newMapping,
                    requiresNetworkCapsule: needsNet,
                    existingSlotToken: existing
                )
                await MainActor.run { [weak self] in
                    self?.backgroundSlotToken = nextToken
                }
            }
            self.refreshUI()
        }

        viewModel.onUpdateIconPlacement = { [weak self] placement in
            guard let self else { return }
            self.currentScene.iconPlacement = placement
            self.applyActivationPolicyForCurrentState(needsOnboarding: self.viewModel.showsOnboarding)
            self.refreshUI()
        }

        viewModel.onUpdateIconSize = { [weak self] pt in
            guard let self else { return }
            self.currentScene.iconSizePt = pt
            self.refreshUI()
        }

        viewModel.onUpdateRingStrokeStyle = { [weak self] style in
            guard let self else { return }
            self.currentScene.ringStrokeStyle = style
            self.refreshUI()
        }

        bindAppearanceAndSettingsCallbacks()
    }

    func persistPopupSectionPreferences(order: [OmniPopupSection], enabled: [OmniPopupSection]) {
        let orderRaw = OmniPopupSectionOrder.rawValues(
            OmniPopupSectionOrder.normalized(OmniPopupSectionOrder.rawValues(order))
        )
        let enabledRaw = enabled.map(\.rawValue)
        let prefStore = self.preferencesStore
        Task {
            var prefs = await prefStore.currentPreferences()
            prefs.popupSectionOrderRawValues = orderRaw
            prefs.enabledPopupSectionRawValues = enabledRaw
            await prefStore.save(prefs)
        }
    }

    func advanceClipboardHotKeyCycleSelection() {
        let prefs = currentScene.clipboardPreferences
        let pinned = clipboardMonitor.entries.filter(\.isPinned)
        let unpinned = clipboardMonitor.entries.filter { !$0.isPinned }
        let ordered = prefs.pinsPosition == .top ? (pinned + unpinned) : (unpinned + pinned)
        guard !ordered.isEmpty else { return }
        if let curr = viewModel.clipboardSelectedID,
           let idx = ordered.firstIndex(where: { $0.id == curr }) {
            let nextID = ordered[(idx + 1) % ordered.count].id
            viewModel.clipboardSelectedID = nextID
            viewModel.clipboardSelectedIDs = [nextID]
        } else {
            let firstID = ordered[0].id
            viewModel.clipboardSelectedID = firstID
            viewModel.clipboardSelectedIDs = [firstID]
        }
    }

    func resolveFrontmostApplicationWindowFrame() -> CGRect? {
        guard let pid = (NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
            ? previousFrontmostApp?.processIdentifier
            : NSWorkspace.shared.frontmostApplication?.processIdentifier) else {
            return nil
        }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height ?? NSScreen.main?.frame.height else {
            return nil
        }
        for info in list {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict),
                  cgRect.width > 40, cgRect.height > 40 else {
                continue
            }
            let cocoaY = primaryHeight - cgRect.origin.y - cgRect.height
            return CGRect(x: cgRect.origin.x, y: cocoaY, width: cgRect.width, height: cgRect.height)
        }
        return nil
    }

    func performClipboardEntriesSelection(ids: [UUID], modifiers: OmniClipboardModifierMask) {
        let prefs = currentScene.clipboardPreferences
        let resolvedAction = OmniClipboardActionResolver.resolveAction(
            modifiers: modifiers,
            pasteByDefault: prefs.pasteByDefault,
            removeFormattingByDefault: prefs.removeFormattingByDefault
        )
        let effectiveAction: OmniClipboardAction = (resolvedAction == .unknown)
            ? (prefs.pasteByDefault ? (prefs.removeFormattingByDefault ? .pasteWithoutFormatting : .paste) : .copy)
            : resolvedAction

        if ids.count > 1 && prefs.enablePasteStack {
            let strip = (effectiveAction == .pasteWithoutFormatting)
            let validEntries = ids.compactMap { id in clipboardMonitor.entries.first(where: { $0.id == id }) }
            guard !validEntries.isEmpty else { return }

            clipboardMonitor.startPasteStack(entryIDs: validEntries.map(\.id), removeFormatting: strip)
            if clipboardPanel?.isVisible == true {
                clipboardPanel?.dismissPanel()
            }
            viewModel.showToast(OmniL10n.trFormat("toast.clipboardPasteStackStarted", validEntries.count))

            if effectiveAction == .paste || effectiveAction == .pasteWithoutFormatting {
                triggerAutoPasteIfTrusted()
            }
            return
        }

        guard let targetID = ids.first,
              let entry = clipboardMonitor.entries.first(where: { $0.id == targetID }) else {
            return
        }
        switch effectiveAction {
        case .copy, .unknown:
            performClipboardSelection(entry: entry, asPlainText: false, forcePaste: false)
        case .paste:
            performClipboardSelection(entry: entry, asPlainText: false, forcePaste: true)
        case .pasteWithoutFormatting:
            performClipboardSelection(entry: entry, asPlainText: true, forcePaste: true)
        }
    }

    private func performClipboardSelection(entry: OmniClipboardEntry, asPlainText: Bool, forcePaste: Bool? = nil) {
        clipboardMonitor.copyToPasteboard(entry, asPlainText: asPlainText)
        let wasFloatingPanelVisible = (clipboardPanel?.isVisible == true)
        if wasFloatingPanelVisible {
            clipboardPanel?.dismissPanel()
        }
        viewModel.showToast(OmniL10n.tr(asPlainText ? "toast.clipboardCopiedPlain" : "toast.clipboardCopied"))

        let shouldAutoPaste = forcePaste ?? (wasFloatingPanelVisible && currentScene.pastesAutomaticallyOnClipboardSelect)
        guard shouldAutoPaste else {
            return
        }
        triggerAutoPasteIfTrusted()
    }

    private func triggerAutoPasteIfTrusted() {
        refreshAccessibilityTrustStatus()
        guard viewModel.isAccessibilityTrusted else {
            viewModel.showToast(OmniL10n.tr("toast.accessibilityRequiredForAutoPaste"))
            return
        }

        let targetApp = previousFrontmostApp
        previousFrontmostApp = nil
        if let targetApp, !targetApp.isTerminated {
            targetApp.activate()
        }

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 90_000_000)
            Self.postSyntheticPasteShortcut()
        }
    }

    private static func postSyntheticPasteShortcut() {
        #if canImport(ApplicationServices)
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) else {
            return
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        #endif
    }
}
#endif
