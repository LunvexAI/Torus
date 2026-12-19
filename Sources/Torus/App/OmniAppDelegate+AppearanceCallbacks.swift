import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#if canImport(ApplicationServices)
import ApplicationServices
#endif

// MARK: - 外观、图标胶囊、本地插件与偏好导入导出回调
extension OmniAppDelegate {
    func bindAppearanceAndSettingsCallbacks() {
        viewModel.onUpdateDockBackgroundStyle = { [weak self] style in
            guard let self else { return }
            self.currentScene.dockBackgroundStyle = style
            self.refreshUI()
        }

        viewModel.onUpdateAccentTheme = { [weak self] theme in
            guard let self else { return }
            self.currentScene.accentTheme = theme
            self.refreshUI()
        }

        viewModel.onUpdateVisualTheme = { [weak self] theme in
            guard let self else { return }
            self.currentScene.visualTheme = theme
            self.refreshUI()
        }

        viewModel.onUpdatePanelSizePreset = { [weak self] preset in
            guard let self else { return }
            self.currentScene.panelSizePreset = preset
            self.applyPanelSizePreset(preset)
            self.refreshUI()
        }

        viewModel.onUpdateVolumeIndicatorStyle = { [weak self] style in
            guard let self else { return }
            self.currentScene.volumeIndicatorStyle = style
            self.refreshUI()
        }

        viewModel.onUpdateShowsChargingBolt = { [weak self] show in
            guard let self else { return }
            self.currentScene.showsChargingBoltInTopGap = show
            self.refreshUI()
        }

        viewModel.onUpdateShowsChargingAnimation = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.showsChargingAnimation = enabled
            self.refreshUI()
        }

        viewModel.onUpdateInvertsScrollWheelDirection = { [weak self] inverted in
            guard let self else { return }
            self.currentScene.invertsScrollWheelVolumeDirection = inverted
            self.refreshUI()
        }

        viewModel.onUpdateShowsVitalsCapsule = { [weak self] show in
            self?.viewModel.onUpdateCapsuleEnabled(.vitals, show)
        }

        viewModel.onUpdateShowsFocusMicCapsule = { [weak self] show in
            self?.viewModel.onUpdateCapsuleEnabled(.focusMic, show)
        }

        viewModel.onUpdateShowsClipboardCapsule = { [weak self] show in
            self?.viewModel.onUpdateCapsuleEnabled(.clipboard, show)
        }

        viewModel.onUpdateCapsuleEnabled = { [weak self] kind, enabled in
            guard let self else { return }
            self.currentScene.setCapsuleEnabled(kind, enabled)
            if kind == .nowPlaying {
                if enabled {
                    self.currentScene.readsRunningMediaTrackInfo = true
                    self.refreshNowPlayingMetadata()
                } else if !self.currentScene.readsRunningMediaTrackInfo {
                    self.currentScene.nowPlaying = .empty
                }
            }
            self.syncVitalsAndClipboardActivation()
            if kind == .power && enabled {
                self.refreshBatteryHardwareSnapshot()
            }
            if kind == .plugin && enabled {
                self.refreshLocalIconPluginNow()
            }
            if kind == .network || kind == .clipboard {
                let mapping = self.currentScene.slotMapping
                let needsNet = self.currentScene.showsNetworkCapsule
                let existing = self.backgroundSlotToken
                let coordinator = self.demandCoordinator
                Task { [weak self] in
                    let nextToken = await coordinator.syncSlotMapping(
                        mapping,
                        requiresNetworkCapsule: needsNet,
                        existingSlotToken: existing
                    )
                    await MainActor.run { [weak self] in
                        self?.backgroundSlotToken = nextToken
                    }
                }
            }
            self.refreshUI()
        }

        viewModel.onUpdateCapsuleSpacingPreset = { [weak self] preset in
            guard let self else { return }
            self.currentScene.capsuleSpacingPreset = preset
            self.refreshUI()
        }

        viewModel.onMoveMenuBarCapsule = { [weak self] kind, delta in
            guard let self else { return }
            self.currentScene.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.movingActive(
                self.currentScene.menuBarCapsuleOrder,
                activeKinds: self.currentScene.activeMenuBarCapsules,
                kind: kind,
                delta: delta
            )
            self.refreshUI()
        }

        viewModel.onReorderMenuBarCapsule = { [weak self] sourceKind, targetKind in
            guard let self else { return }
            self.currentScene.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.moving(
                self.currentScene.menuBarCapsuleOrder,
                from: sourceKind,
                to: targetKind
            )
            self.refreshUI()
        }

        viewModel.onUpdateMenuBarCapsuleOrder = { [weak self] nextActiveOrder in
            guard let self else { return }
            self.currentScene.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.applyingActiveOrder(
                self.currentScene.menuBarCapsuleOrder,
                activeOrder: nextActiveOrder
            )
            self.refreshUI()
        }

        viewModel.onResetMenuBarCapsuleOrder = { [weak self] in
            guard let self else { return }
            self.currentScene.menuBarCapsuleOrder = OmniMenuBarCapsuleKind.defaultDisplayOrder
            self.viewModel.showToast(OmniL10n.tr("toast.capsuleOrderReset"))
            self.refreshUI()
        }

        viewModel.onUpdateAutoCollapseCapsulesForNotch = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.autoCollapseCapsulesForNotch = enabled
            self.refreshUI()
        }

        viewModel.onApplyCapsulePreset = { [weak self] preset in
            guard let self else { return }
            self.currentScene.applyCapsulePreset(preset)
            if self.currentScene.showsNowPlayingCapsule {
                self.currentScene.readsRunningMediaTrackInfo = true
                self.refreshNowPlayingMetadata()
            }
            self.syncVitalsAndClipboardActivation()
            if self.currentScene.showsPowerCapsule {
                self.refreshBatteryHardwareSnapshot()
            }
            if self.currentScene.showsPluginCapsule {
                self.refreshLocalIconPluginNow()
            }
            let mapping = self.currentScene.slotMapping
            let needsNet = self.currentScene.showsNetworkCapsule
            let existing = self.backgroundSlotToken
            let coordinator = self.demandCoordinator
            Task { [weak self] in
                let nextToken = await coordinator.syncSlotMapping(
                    mapping,
                    requiresNetworkCapsule: needsNet,
                    existingSlotToken: existing
                )
                await MainActor.run { [weak self] in
                    self?.backgroundSlotToken = nextToken
                }
            }
            self.viewModel.showToast(OmniL10n.tr("toast.capsulePresetApplied"))
            self.refreshUI()
        }

        viewModel.onUpdateHardwareRefreshSchedule = { [weak self] schedule in
            guard let self else { return }
            let clamped = schedule.clamped()
            guard clamped != self.currentScene.hardwareRefreshSchedule else { return }
            self.currentScene.hardwareRefreshSchedule = clamped
            self.syncVitalsAndClipboardActivation()
            self.refreshUI()
        }

        viewModel.onUpdateSpeedUnitStyle = { [weak self] style in
            guard let self else { return }
            guard self.currentScene.speedUnitStyle != style else { return }
            self.currentScene.speedUnitStyle = style
            self.refreshUI()
        }

        viewModel.onToggleHighEnergyAppsExpanded = { [weak self] expanded in
            guard let self else { return }
            self.currentScene.expandsHighEnergyAppsList = expanded
            self.refreshUI()
        }

        viewModel.onReloadLocalIconPlugins = { [weak self] in
            self?.refreshLocalIconPluginNow(showToast: true)
        }

        viewModel.onInstallSampleIconPlugin = { [weak self] in
            guard let self else { return }
            let dir = OmniLocalIconPluginLoader.defaultPluginsDirectory
            Task.detached(priority: .userInitiated) { [weak self] in
                let created = OmniLocalIconPluginLoader.installExamplePluginIfNeeded(in: dir)
                let inspection = OmniLocalIconPluginLoader.inspectPlugins(in: dir)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.currentScene.localPluginSnapshot = inspection.snapshot
                    self.viewModel.localPluginDiagnostic = inspection.diagnostic
                    self.viewModel.showToast(
                        OmniL10n.tr(created ? "toast.pluginSampleInstalled" : "toast.pluginSampleInstallFailed")
                    )
                    self.refreshUI()
                }
            }
        }

        viewModel.onOpenLocalPluginFolder = {
            let dir = OmniLocalIconPluginLoader.defaultPluginsDirectory
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            NSWorkspace.shared.open(dir)
        }

        viewModel.onUpdateClipboardHistoryLimit = { [weak self] limit in
            guard let self else { return }
            self.currentScene.clipboardHistoryLimit = max(1, min(999, limit))
            self.syncVitalsAndClipboardActivation()
            self.refreshUI()
        }

        viewModel.onUpdateClipboardSearchMode = { [weak self] mode in
            guard let self else { return }
            self.currentScene.clipboardSearchMode = mode
            self.refreshUI()
        }

        viewModel.onUpdateIgnoresRemoteClipboard = { [weak self] ignore in
            guard let self else { return }
            self.currentScene.ignoresRemoteClipboard = ignore
            self.syncVitalsAndClipboardActivation()
            self.refreshUI()
        }

        viewModel.onUpdatePastesAutomatically = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.pastesAutomaticallyOnClipboardSelect = enabled
            if enabled {
                self.refreshAccessibilityTrustStatus()
            }
            self.refreshUI()
        }

        viewModel.onRequestAccessibilityPermission = { [weak self] in
            guard let self else { return }
            #if canImport(ApplicationServices)
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            #endif
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
            self.refreshAccessibilityTrustStatus()
        }

        viewModel.onUpdateHotKey = { [weak self] action, combo in
            guard let self else { return }
            let ok = OmniGlobalHotKeyManager.shared.register(combo: combo, for: action)
            guard ok else {
                self.viewModel.showToast(OmniL10n.tr("toast.hotKeyConflict"))
                return
            }
            if let combo {
                self.viewModel.hotKeys[action] = combo
                self.viewModel.showToast(OmniL10n.trFormat("toast.hotKeyBound", combo.displayString))
            } else {
                self.viewModel.hotKeys.removeValue(forKey: action)
                self.viewModel.showToast(OmniL10n.tr("toast.hotKeyCleared"))
            }
            if action == .toggleClipboard
                || action == .captureRegionToPin
                || action == .captureRegionToOCR {
                self.syncVitalsAndClipboardActivation()
            }
            let prefStore = self.preferencesStore
            Task {
                var prefs = await prefStore.currentPreferences()
                switch action {
                case .togglePanel: prefs.hotKeyTogglePanel = combo
                case .toggleAwake: prefs.hotKeyToggleAwake = combo
                case .toggleMicMute: prefs.hotKeyToggleMicMute = combo
                case .toggleClipboard: prefs.hotKeyToggleClipboard = combo
                case .captureRegionToPin: prefs.hotKeyCaptureRegionToPin = combo
                case .captureRegionToOCR: prefs.hotKeyCaptureRegionToOCR = combo
                }
                await prefStore.save(prefs)
            }
        }

        viewModel.onUpdateLowBatteryThreshold = { [weak self] val in
            guard let self else { return }
            self.currentScene.lowBatteryRedThresholdPercent = val
            self.refreshUI()
        }

        viewModel.onUpdateFullRingThreshold = { [weak self] val in
            guard let self else { return }
            self.currentScene.fullRingThresholdPercent = val
            self.refreshUI()
        }

        viewModel.onUpdateFailsafeThreshold = { [weak self] val in
            guard let self else { return }
            let clamped = max(10, min(45, val))
            self.currentScene.failsafeThresholdPercent = clamped
            let prefStore = self.preferencesStore
            let awkProvider = self.awakeProvider
            Task { [weak self] in
                await awkProvider.setFailsafeThreshold(percent: clamped)
                var prefs = await prefStore.currentPreferences()
                prefs.failsafeBatteryThresholdPercent = clamped
                await prefStore.save(prefs)
                await self?.evaluateAwakeFailsafeIfNeeded()
            }
            self.refreshUI()
        }

        viewModel.onUpdateShowsPowerFlow = { [weak self] show in
            guard let self else { return }
            self.currentScene.showsPowerFlowInBatteryCard = show
            self.refreshUI()
        }

        viewModel.onUpdateShowsHighEnergyApps = { [weak self] show in
            guard let self else { return }
            self.currentScene.showsHighEnergyAppsInBatteryDetails = show
            self.refreshUI()
        }

        viewModel.onUpdateShowsLocalIPInNetworkCard = { [weak self] show in
            guard let self else { return }
            self.currentScene.showsLocalIPInNetworkCard = show
            self.refreshUI()
        }

        viewModel.onUpdateBluetoothIconTakeover = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.usesBluetoothAudioIconTakeover = enabled
            self.refreshUI()
        }

        viewModel.onUpdateBluetoothVolumeBlueTint = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.usesBluetoothVolumeBlueTint = enabled
            self.currentScene.bluetoothVolumeTintMode = enabled ? .systemBlue : .monochrome
            self.refreshUI()
        }

        viewModel.onUpdateUsesSplitArcForTopGap = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.usesSplitArcForTopGap = enabled
            self.refreshUI()
        }

        viewModel.onUpdateBluetoothVolumeTintMode = { [weak self] mode in
            guard let self else { return }
            self.currentScene.bluetoothVolumeTintMode = mode
            self.currentScene.usesBluetoothVolumeBlueTint = (mode != .monochrome)
            self.refreshUI()
        }

        viewModel.onUpdateBluetoothTakeoverGlyph = { [weak self] glyph in
            guard let self else { return }
            self.currentScene.bluetoothTakeoverGlyph = glyph
            self.refreshUI()
        }

        viewModel.onUpdateRemembersLastPanelRoute = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.remembersLastPanelRoute = enabled
            self.refreshUI()
        }

        viewModel.onUpdatePanelBackdropStyle = { [weak self] style in
            guard let self else { return }
            self.currentScene.panelBackdropStyle = style
            if style == .glass && self.currentScene.liquidGlassIntensity < 0.10 {
                self.currentScene.liquidGlassIntensity = OmniLiquidGlassProfile.defaultGlassTransparency
            }
            self.syncPanelNativeGlassBackdrop()
            self.refreshUI()
        }

        viewModel.onUpdateLiquidGlassIntensity = { [weak self] intensity in
            guard let self else { return }
            let clamped = max(0.0, min(OmniLiquidGlassProfile.maxGlassTransparency, intensity))
            self.currentScene.liquidGlassIntensity = clamped
            self.currentScene.panelBackdropStyle = clamped <= 0.005 ? .solid : .glass
            self.syncPanelNativeGlassBackdrop()
            self.refreshUI()
        }

        viewModel.onUpdatePanelOpenAnimation = { [weak self] animation in
            guard let self else { return }
            self.currentScene.panelOpenAnimation = animation
            self.syncPanelNativeGlassBackdrop()
            self.refreshUI()
        }

        viewModel.onUpdateIncludesPurgeableInUsedMemory = { [weak self] included in
            guard let self else { return }
            self.currentScene.includesPurgeableInUsedMemory = included
            self.refreshUI()
        }

        viewModel.onUpdatePreferredReleaseMirror = { [weak self] mirror in
            guard let self else { return }
            self.currentScene.preferredReleaseMirror = mirror
            OmniUpdaterController.shared.syncPreferences(
                autoCheckEnabled: self.currentScene.autoCheckUpdatesEnabled,
                mirror: mirror,
                skippedVersion: self.currentScene.skippedUpdateVersion
            )
            self.refreshUI()
        }

        viewModel.onUpdateAirPodsOuterRingDualSplit = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.airPodsOuterRingDualSplit = enabled
            self.refreshUI()
        }

        viewModel.onUpdateNetworkIndicatorCapMbps = { [weak self] cap in
            guard let self else { return }
            self.currentScene.networkIndicatorCapMbps = max(10.0, min(2000.0, cap))
            self.refreshUI()
        }

        viewModel.onUpdateShowsTemperatureMonitoring = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.showsTemperatureMonitoring = enabled
            self.syncVitalsAndClipboardActivation()
            self.viewModel.onRefreshSystemVitals()
            self.refreshUI()
        }

        viewModel.onUpdateExternalDisplayBackendMode = { [weak self] mode in
            guard let self else { return }
            self.currentScene.externalDisplayBackendMode = mode
            self.refreshUI()
            let ddc = self.ddcController
            Task {
                await ddc.setExternalDisplayBackendMode(mode)
            }
        }

        viewModel.onUpdateCustomIconColors = { [weak self] colors in
            guard let self else { return }
            self.currentScene.customIconColors = colors
            self.refreshUI()
        }

        viewModel.onUpdateShowsPeripheralBattery = { [weak self] show in
            guard let self else { return }
            self.currentScene.showsPeripheralBatteryPercentage = show
            self.refreshUI()
        }

        viewModel.onUpdateMaxVisibleBluetoothDevices = { [weak self] count in
            guard let self else { return }
            self.currentScene.maxVisibleBluetoothDevices = max(2, min(8, count))
            self.refreshUI()
        }

        viewModel.onUpdateScrollWheelVolumeControl = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.enablesScrollWheelVolumeControl = enabled
            self.refreshUI()
        }

        viewModel.onUpdateScrollWheelFeedbackSound = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.playsScrollWheelFeedbackSound = enabled
            self.refreshUI()
        }

        viewModel.onUpdateMaxVisibleAudioDevices = { [weak self] count in
            guard let self else { return }
            self.currentScene.maxVisibleAudioDevices = max(2, min(8, count))
            self.refreshUI()
        }

        viewModel.onUpdateShowsBatteryPercentage = { [weak self] show in
            guard let self else { return }
            self.currentScene.showsBatteryPercentageInTopGap = show
            self.refreshUI()
        }

        viewModel.onUpdateUsesStatusBasedArcColor = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.usesStatusBasedArcColor = enabled
            self.refreshUI()
        }

        viewModel.onUpdateWiFiIconScale = { [weak self] percent in
            guard let self else { return }
            self.currentScene.wifiIconScalePercent = max(100, min(180, percent))
            self.refreshUI()
        }

        viewModel.onUpdateBluetoothIconScale = { [weak self] percent in
            guard let self else { return }
            self.currentScene.bluetoothIconScalePercent = max(100, min(180, percent))
            self.refreshUI()
        }

        viewModel.onUpdatePrefersNetworkIssueOverBluetoothIcon = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.prefersNetworkIssueOverBluetoothIcon = enabled
            self.refreshUI()
        }

        viewModel.onUpdateAlwaysExpandsAudioDeviceList = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.alwaysExpandsAudioDeviceList = enabled
            if !enabled { self.viewModel.showsAllOutputDevices = false }
            self.refreshUI()
        }

        viewModel.onUpdateScrollWheelStepPercent = { [weak self] percent in
            guard let self else { return }
            self.currentScene.scrollWheelStepPercent = max(1, min(20, percent))
            self.refreshUI()
        }

        viewModel.onUpdateUsesZhongForPinyinLabel = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.usesZhongForPinyinLabel = enabled
            self.refreshInputSourceSnapshot()
            self.refreshUI()
        }

        viewModel.onUpdateOuterRingSource = { [weak self] source in
            guard let self else { return }
            self.currentScene.outerRingSource = source
            self.refreshUI()
        }

        viewModel.onUpdateConfirmsWiFiPowerOff = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.confirmsWiFiPowerOff = enabled
            self.refreshUI()
        }

        viewModel.onUpdateRightClickAction = { [weak self] action in
            guard let self else { return }
            self.currentScene.rightClickAction = action
            self.refreshUI()
        }

        viewModel.onUpdateEnablesHoverToOpenPanel = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.setHoverPreviewEnabled(enabled, for: .primary)
            self.refreshUI()
        }

        viewModel.onUpdateCapsuleHoverEnabled = { [weak self] kind, enabled in
            guard let self else { return }
            self.currentScene.setHoverPreviewEnabled(enabled, for: kind)
            self.refreshUI()
        }

        viewModel.onResetCapsuleHoverDefaults = { [weak self] in
            guard let self else { return }
            self.currentScene.hoverEnabledCapsules = OmniMenuBarCapsuleKind.defaultHoverEnabledCapsules
            self.currentScene.enablesHoverToOpenPanel = self.currentScene.hoverEnabledCapsules.contains(.primary)
            self.refreshUI()
        }

        viewModel.onSetAllCapsulesHoverEnabled = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.hoverEnabledCapsules = enabled
                ? Set(OmniMenuBarCapsuleKind.allCases)
                : []
            self.currentScene.enablesHoverToOpenPanel = enabled
            self.refreshUI()
        }

        viewModel.onUpdatePrimaryIconStyle = { [weak self] style in
            guard let self else { return }
            self.currentScene.primaryIconStyle = style
            self.refreshUI()
        }

        viewModel.onUpdateHoverAutoDismissesOnMouseLeave = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.hoverAutoDismissesOnMouseLeave = enabled
            self.refreshUI()
        }

        viewModel.onUpdateHoverOpenDelayMs = { [weak self] delayMs in
            guard let self else { return }
            self.currentScene.hoverOpenDelayMs = OmniHoverPreviewPolicy.clampedOpenDelayMilliseconds(delayMs)
            self.refreshUI()
        }

        viewModel.onUpdateHardwareRefreshInterval = { [weak self] seconds in
            guard let self else { return }
            let clamped = max(5, min(60, seconds))
            guard clamped != self.currentScene.hardwareRefreshIntervalSeconds else { return }
            self.currentScene.hardwareRefreshIntervalSeconds = clamped
            self.startPeriodicHardwareSnapshotRefresh()
            self.refreshUI()
        }

        viewModel.onUpdateBatteryRefreshInterval = { [weak self] seconds in
            guard let self else { return }
            let clamped = max(5, min(60, seconds))
            guard clamped != self.currentScene.batteryRefreshIntervalSeconds else { return }
            self.currentScene.batteryRefreshIntervalSeconds = clamped
            self.startPeriodicHardwareSnapshotRefresh()
            self.refreshUI()
        }

        viewModel.onOpenExternalLink = { [weak self] link in
            guard let url = URL(string: link) else { return }
            self?.viewModel.showToast(OmniL10n.tr("toast.openingLink"))
            NSWorkspace.shared.open(url)
        }

        OmniUpdaterController.shared.onNewUpdateAvailableForPrompt = { [weak self] _ in
            self?.presentUpdateSheetWindow()
        }

        viewModel.onCheckForUpdates = { [weak self] in
            let mirror = self?.currentScene.preferredReleaseMirror ?? .direct
            OmniUpdaterController.shared.checkForUpdates(mirror: mirror)
        }

        viewModel.onOpenUpdateSheet = { [weak self] in
            self?.presentUpdateSheetWindow()
        }

        viewModel.onStartInAppUpdateInstall = { [weak self] in
            let mirror = self?.currentScene.preferredReleaseMirror ?? .direct
            OmniUpdaterController.shared.startInAppDownloadAndInstall(mirror: mirror)
        }

        viewModel.onSkipUpdateVersion = { [weak self] in
            guard let self else { return }
            if let skipped = OmniUpdaterController.shared.skipCurrentAvailableUpdate() {
                self.currentScene.skippedUpdateVersion = skipped
                self.refreshUI()
            }
        }

        viewModel.onUpdateAutoCheckUpdates = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.autoCheckUpdatesEnabled = enabled
            OmniUpdaterController.shared.syncPreferences(
                autoCheckEnabled: enabled,
                mirror: self.currentScene.preferredReleaseMirror,
                skippedVersion: self.currentScene.skippedUpdateVersion
            )
            self.refreshUI()
        }

        viewModel.onUpdatePeripheralLowBatteryAlert = { [weak self] enabled, threshold in
            guard let self else { return }
            let clamped = max(10, min(35, threshold))
            self.currentScene.peripheralLowBatteryAlertEnabled = enabled
            self.currentScene.peripheralLowBatteryThresholdPercent = clamped
            let alertCoord = self.lowBatteryAlertCoordinator
            let prefStore = self.preferencesStore
            Task {
                await alertCoord.updateThreshold(clamped)
                var prefs = await prefStore.currentPreferences()
                prefs.lowBatteryPeripheralAlertThresholdPercent = clamped
                await prefStore.save(prefs)
            }
            self.refreshUI()
        }

        viewModel.onUpdateChargeTargetReminder = { [weak self] enabled, targetPercent in
            guard let self else { return }
            let clamped = max(70, min(95, targetPercent))
            self.currentScene.chargeTargetReminderEnabled = enabled
            self.currentScene.chargeTargetPercent = clamped
            let targetCoord = self.chargeTargetAlertCoordinator
            Task {
                await targetCoord.reset()
            }
            self.refreshUI()
        }

        viewModel.onUpdateAwakeCompletionReminder = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.awakeCompletionReminderEnabled = enabled
            self.refreshUI()
        }

        viewModel.onApplySceneProfile = { [weak self] profile in
            self?.applySceneProfile(profile, isAutomatic: false)
        }

        viewModel.onUpdateAutoSwitchSceneProfile = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.autoSwitchSceneProfileEnabled = enabled
            if enabled {
                self.evaluateAutoSceneProfileIfEnabled()
            }
            self.refreshUI()
        }

        viewModel.onUpdateDeskPreferredAudioOutputUID = { [weak self] uid in
            guard let self else { return }
            self.currentScene.deskPreferredAudioOutputUID = uid
            self.refreshUI()
        }

        viewModel.onRunNetworkLatencyDiagnostic = { [weak self] in
            self?.runNetworkLatencyDiagnostic()
        }

        viewModel.onFetchPublicIPDiagnostic = { [weak self] in
            self?.fetchPublicIPDiagnostic()
        }

        viewModel.onFlushDNSCacheDiagnostic = { [weak self] in
            self?.flushDNSCacheDiagnostic()
        }

        viewModel.onExportSettings = { [weak self] in
            self?.exportSettingsDocument()
        }

        viewModel.onImportSettings = { [weak self] in
            self?.importSettingsDocument()
        }

        viewModel.onConfirmPendingSettingsImport = { [weak self] in
            self?.confirmPendingSettingsImport()
        }

        viewModel.onCancelPendingSettingsImport = { [weak self] in
            self?.pendingImportDocument = nil
            self?.viewModel.pendingImportPreview = nil
        }

        viewModel.onUndoSettingsImport = { [weak self] in
            self?.undoLastSettingsImport()
        }

        viewModel.onTogglePopupSection = { [weak self] sec, enabled in
            guard let self else { return }
            OmniModuleResourcePolicy.applySectionToggle(scene: &self.currentScene, section: sec, enabled: enabled)
            self.syncVitalsAndClipboardActivation()
            if enabled && sec == .bluetooth {
                self.triggerBluetoothScan()
            }
            let mapping = self.currentScene.slotMapping
            let needsNet = self.currentScene.showsNetworkCapsule
            let existing = self.backgroundSlotToken
            let coordinator = self.demandCoordinator
            Task { [weak self] in
                let nextToken = await coordinator.syncSlotMapping(
                    mapping,
                    requiresNetworkCapsule: needsNet,
                    existingSlotToken: existing
                )
                await MainActor.run { [weak self] in
                    self?.backgroundSlotToken = nextToken
                }
            }
            self.persistPopupSectionPreferences(
                order: self.currentScene.popupSectionOrder,
                enabled: self.currentScene.enabledPopupSections
            )
            self.refreshUI()
        }

        viewModel.onApplyFeatureSuitePreset = { [weak self] preset in
            guard let self else { return }
            OmniModuleResourcePolicy.applyFeatureSuitePreset(preset, to: &self.currentScene)
            self.syncVitalsAndClipboardActivation()
            if preset.enabledSections.contains(.bluetooth) {
                self.triggerBluetoothScan()
            }
            let mapping = self.currentScene.slotMapping
            let needsNet = self.currentScene.showsNetworkCapsule
            let existing = self.backgroundSlotToken
            let coordinator = self.demandCoordinator
            Task { [weak self] in
                let nextToken = await coordinator.syncSlotMapping(
                    mapping,
                    requiresNetworkCapsule: needsNet,
                    existingSlotToken: existing
                )
                await MainActor.run { [weak self] in
                    self?.backgroundSlotToken = nextToken
                }
            }
            self.persistPopupSectionPreferences(
                order: self.currentScene.popupSectionOrder,
                enabled: self.currentScene.enabledPopupSections
            )
            self.viewModel.showToast(OmniL10n.tr("toast.featurePresetApplied"))
            self.refreshUI()
        }

        viewModel.onUpdatePopupSectionOrder = { [weak self] newOrder in
            guard let self else { return }
            let normalized = OmniPopupSectionOrder.normalized(OmniPopupSectionOrder.rawValues(newOrder))
            guard normalized != self.currentScene.popupSectionOrder else { return }
            self.currentScene.popupSectionOrder = normalized
            self.viewModel.showToast(OmniL10n.tr("toast.sectionOrderUpdated"))
            self.persistPopupSectionPreferences(order: normalized, enabled: self.currentScene.enabledPopupSections)
            self.refreshUI()
        }

        viewModel.onResetPopupSectionOrder = { [weak self] in
            guard let self else { return }
            let defaultOrder = OmniPopupSection.defaultOrder
            let defaultEnabled = OmniPopupSection.defaultEnabledSections
            self.currentScene.popupSectionOrder = defaultOrder
            self.currentScene.enabledPopupSections = defaultEnabled
            self.syncVitalsAndClipboardActivation()
            self.viewModel.showToast(OmniL10n.tr("toast.sectionOrderReset"))
            self.persistPopupSectionPreferences(order: defaultOrder, enabled: defaultEnabled)
            self.refreshUI()
        }

        viewModel.onOpenSettingsWindow = { [weak self] tab in
            self?.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
            self?.triggerAutoAppleIntelligenceProbeIfNeeded()
            self?.viewModel.showToast(OmniL10n.tr("toast.openingSettings"))
            self?.statusController?.panel.dismissPanel()
            self?.settingsWindowController?.showSettings(initialTab: tab)
        }

        viewModel.onOpenIconGuideWindow = { [weak self] in
            self?.viewModel.showToast(OmniL10n.tr("toast.openingIconGuide"))
            self?.statusController?.panel.dismissPanel()
            self?.settingsWindowController?.showIconGuide()
        }

        viewModel.onSelectLanguage = { [weak self] lang in
            guard let self else { return }
            OmniL10n.overrideLanguage = lang
            self.viewModel.notifyLocalizationChanged()
            let displayLang: String = {
                switch lang {
                case "zh-Hans": return OmniL10n.tr("lang.zhHans")
                case "zh-Hant": return OmniL10n.tr("lang.zhHant")
                case "en": return OmniL10n.tr("lang.en")
                case "ja": return OmniL10n.tr("lang.ja")
                case "ko": return OmniL10n.tr("lang.ko")
                default: return OmniL10n.tr("lang.system")
                }
            }()
            self.viewModel.showToast(OmniL10n.trFormat("toast.languageChanged", displayLang))
            let prefStore = self.preferencesStore
            Task {
                var prefs = await prefStore.currentPreferences()
                prefs.preferredLanguage = lang
                await prefStore.save(prefs)
            }
            self.refreshUI()
        }

        viewModel.onOpenSystemSettings = { [weak self] urlString in
            self?.statusController?.panel.dismissPanel()
            self?.viewModel.showToast(OmniL10n.tr("toast.openingSystemSettings"))
            for candidate in OmniSystemSettingsRoute.candidates(for: urlString) {
                guard let url = URL(string: candidate) else { continue }
                if NSWorkspace.shared.open(url) { break }
            }
        }

        viewModel.onPinClipboardEntryToScreen = { [weak self] entry in
            guard let self else { return }
            if entry.contentKind == .image,
               let data = self.clipboardMonitor.loadImageData(for: entry.id),
               let image = NSImage(data: data) {
                self.pinnedOverlayController.pinImage(
                    image,
                    cachedOCRText: entry.ocrText,
                    visualTheme: self.currentScene.visualTheme,
                    accentTheme: self.currentScene.accentTheme
                )
            } else {
                let text = self.clipboardMonitor.loadFullText(for: entry)
                self.pinnedOverlayController.pinText(
                    text,
                    visualTheme: self.currentScene.visualTheme,
                    accentTheme: self.currentScene.accentTheme
                )
            }
            self.clipboardPanel?.dismissPanel()
            self.viewModel.showToast(OmniL10n.tr("toast.pinnedToScreen"))
        }

        viewModel.onCaptureRegionToPin = { [weak self] in
            self?.captureInteractiveScreenshot(mode: .pinToScreen)
        }

        viewModel.onCaptureRegionToOCR = { [weak self] in
            self?.captureInteractiveScreenshot(mode: .ocrToClipboard)
        }

        viewModel.onRefreshStartupItems = { [weak self] in
            self?.refreshStartupItems()
        }

        viewModel.onToggleStartupItemEnabled = { [weak self] item, enabled in
            self?.toggleStartupItemEnabled(item, enabled: enabled)
        }

        viewModel.onMoveStartupItemToTrash = { [weak self] item in
            self?.moveStartupItemToTrash(item)
        }

        viewModel.onRevealStartupItemInFinder = { item in
            let url = URL(fileURLWithPath: item.plistPath)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }

        viewModel.onOpenStartupBackupsFolder = {
            let dirURL = OmniStartupItemsProvider.backupDirectoryURL
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            NSWorkspace.shared.open(dirURL)
        }

        viewModel.onCopyStartupPlistXML = { [weak self] xml in
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(xml, forType: .string)
            self?.viewModel.showToast(OmniL10n.tr("toast.copied"))
        }

        viewModel.onSendMediaControl = { [weak self] command in
            self?.sendMediaControlAndRefresh(command)
        }

        viewModel.onSeekMediaPosition = { [weak self] seconds in
            self?.seekMediaPosition(seconds)
        }

        viewModel.onOpenActiveMediaPlayer = { [weak self] in
            let np = self?.currentScene.nowPlaying
            OmniNowPlayingProvider.openActivePlayerApp(
                preferredPlayer: np?.playerName,
                sourceBundleID: np?.sourceBundleID
            )
        }

        viewModel.onRefreshNowPlayingNow = { [weak self] in
            self?.refreshNowPlayingMetadata()
        }

        viewModel.onUpdateShowsNowPlayingMediaBar = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.showsNowPlayingMediaBar = enabled
            if enabled && (self.currentScene.readsRunningMediaTrackInfo || self.currentScene.showsNowPlayingCapsule) {
                self.refreshNowPlayingMetadata()
            }
            self.refreshUI()
        }

        viewModel.onUpdateReadsRunningMediaTrackInfo = { [weak self] enabled in
            guard let self else { return }
            self.currentScene.readsRunningMediaTrackInfo = enabled
            if enabled {
                self.refreshNowPlayingMetadata()
            } else {
                self.currentScene.showsNowPlayingCapsule = false
                self.currentScene.nowPlaying = .empty
                self.syncVitalsAndClipboardActivation()
            }
            if self.viewModel.route == .nowPlayingDetails {
                self.syncPanelDesignSizeForCurrentRoute(resizeIfVisible: true)
            }
            self.refreshUI()
        }

        viewModel.onQuitApp = {
            NSApp.terminate(nil)
        }
    }

    private func exportSettingsDocument() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Torus-Settings.json"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            let prefs = await preferencesStore.currentPreferences()
            let bundleVer = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.0"
            let document = OmniSettingsTransferDocument(preferences: prefs, appVersion: bundleVer)
            do {
                let data = try OmniSettingsTransferDocument.encode(document)
                try data.write(to: url, options: .atomic)
                viewModel.showToast(OmniL10n.tr("toast.settingsExported"))
            } catch {
                viewModel.showToast(OmniL10n.tr("toast.settingsExportFailed"))
            }
        }
    }

    private func importSettingsDocument() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let document = try OmniSettingsTransferDocument.decode(data)
            let prefStore = preferencesStore
            Task { [weak self] in
                let currentPrefs = await prefStore.currentPreferences()
                let preview = OmniSettingsTransferPreview.build(current: currentPrefs, importedDocument: document)
                await MainActor.run { [weak self] in
                    self?.pendingImportDocument = document
                    self?.viewModel.pendingImportPreview = preview
                }
            }
        } catch {
            viewModel.showToast(OmniL10n.tr("toast.settingsImportFailed"))
        }
    }

    private func confirmPendingSettingsImport() {
        guard let document = pendingImportDocument else { return }
        let prefStore = preferencesStore
        Task { [weak self] in
            let backup = await prefStore.currentPreferences()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.undoImportPreferencesSnapshot = backup
                self.viewModel.canUndoLastImport = true
                self.pendingImportDocument = nil
                self.viewModel.pendingImportPreview = nil
                self.applyImportedPreferences(document.preferences)
                self.viewModel.showToast(OmniL10n.tr("toast.settingsImported"))
            }
        }
    }

    private func undoLastSettingsImport() {
        guard let snapshot = undoImportPreferencesSnapshot else { return }
        undoImportPreferencesSnapshot = nil
        viewModel.canUndoLastImport = false
        applyImportedPreferences(snapshot)
        viewModel.showToast(OmniL10n.tr("toast.settingsImportUndone"))
    }

    private func applyImportedPreferences(_ prefs: OmniPreferencesStore.Preferences) {
        currentScene.slotMapping = prefs.slotMapping
        currentScene.failsafeThresholdPercent = prefs.failsafeBatteryThresholdPercent
        OmniL10n.overrideLanguage = prefs.preferredLanguage
        prefs.appearance.apply(to: &currentScene)
        lastPersistedAppearance = prefs.appearance
        applyPanelSizePreset(currentScene.panelSizePreset)
        currentScene.popupSectionOrder = OmniPopupSectionOrder.normalized(prefs.popupSectionOrderRawValues)
        if prefs.enabledPopupSectionRawValues.isEmpty {
            currentScene.enabledPopupSections = OmniPopupSection.defaultEnabledSections
        } else {
            var seen = Set<OmniPopupSection>()
            let restored = prefs.enabledPopupSectionRawValues
                .compactMap { OmniPopupSection(rawValue: $0) }
                .filter { seen.insert($0).inserted }
            currentScene.enabledPopupSections = restored.isEmpty ? OmniPopupSection.defaultEnabledSections : restored
        }
        applyActivationPolicyForCurrentState(needsOnboarding: viewModel.showsOnboarding)
        applyHotKeysFromPreferences(prefs)
        syncVitalsAndClipboardActivation()
        viewModel.notifyLocalizationChanged()
        startPeriodicHardwareSnapshotRefresh()
        refreshInputSourceSnapshot()
        refreshUI()
        let prefStore = preferencesStore
        let awkProvider = awakeProvider
        let coordinator = demandCoordinator
        let existingToken = backgroundSlotToken
        let alertCoord = lowBatteryAlertCoordinator
        let needsNet = currentScene.showsNetworkCapsule
        Task { [weak self] in
            await awkProvider.setFailsafeThreshold(percent: prefs.failsafeBatteryThresholdPercent)
            await alertCoord.updateThreshold(prefs.lowBatteryPeripheralAlertThresholdPercent)
            await prefStore.save(prefs)
            let nextToken = await coordinator.syncSlotMapping(
                prefs.slotMapping,
                requiresNetworkCapsule: needsNet,
                existingSlotToken: existingToken
            )
            await MainActor.run { [weak self] in
                self?.backgroundSlotToken = nextToken
            }
        }
    }

    func persistAppearanceIfChanged() {
        guard hasLoadedInitialPreferences else { return }
        let snapshot = OmniPreferencesStore.AppearancePreferences(scene: currentScene)
        guard snapshot != lastPersistedAppearance else { return }
        lastPersistedAppearance = snapshot
        let prefStore = preferencesStore
        Task {
            var prefs = await prefStore.currentPreferences()
            prefs.appearance = snapshot
            await prefStore.save(prefs)
        }
    }

    func presentUpdateSheetWindow() {
        if let existing = updateWindowController, let win = existing.window {
            NSRunningApplication.current.activate(options: [.activateAllWindows])
            NSApp.activate()
            win.makeKeyAndOrderFront(nil)
            win.orderFrontRegardless()
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = OmniL10n.tr("updater.sheet.title")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        let usesCrystalDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: currentScene.panelBackdropStyle,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
        window.appearance = usesCrystalDarkGlass
            ? NSAppearance(named: .darkAqua)
            : OmniSystemAppearance.current().nsAppearance
        let controller = NSWindowController(window: window)
        let rootView = OmniUpdateSheetView(viewModel: viewModel) { [weak window] in
            window?.close()
        }
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = [.preferredContentSize]
        window.contentViewController = hostingController
        window.center()
        updateWindowController = controller
        NSRunningApplication.current.activate(options: [.activateAllWindows])
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func evaluateAutoSceneProfileIfEnabled() {
        guard currentScene.autoSwitchSceneProfileEnabled else { return }
        let hasExternalDisplay = currentScene.ddcDisplays.contains { $0.id != currentScene.builtinDisplayID }
        guard let target = OmniSceneProfileAutoSwitchResolver.recommendedProfile(
            isPluggedIn: currentScene.isPluggedIn,
            hasExternalDisplay: hasExternalDisplay,
            currentProfile: currentScene.activeSceneProfile
        ), target != currentScene.activeSceneProfile else {
            return
        }
        applySceneProfile(target, isAutomatic: true)
    }

    func applySceneProfile(_ profile: OmniSceneProfile, isAutomatic: Bool) {
        currentScene.activeSceneProfile = profile
        switch profile {
        case .desk:
            currentScene.hardwareRefreshSchedule = OmniRefreshCadencePreset.responsive.schedule
            currentScene.showsTemperatureMonitoring = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.awakeProvider.engage(mode: .lockScreenAllowed, timeoutSeconds: nil)
                self.currentScene.isAwakeEngaged = await self.awakeProvider.isEngaged
                self.currentScene.awakeMode = .lockScreenAllowed
                self.currentScene.awakeRemainingSeconds = await self.awakeProvider.secondsRemaining
                self.currentScene.awakeTotalSeconds = nil
                self.refreshUI()
            }
            if currentScene.isInputMuted {
                viewModel.onToggleInputMute()
            }
            if clipboardMonitor.isPaused {
                clipboardMonitor.setPaused(false)
            }
            if let preferredUID = currentScene.deskPreferredAudioOutputUID,
               let targetDev = currentScene.outputDevices.first(where: { $0.uid == preferredUID && !$0.isCurrent }) {
                viewModel.onSelectOutputDevice(targetDev.id)
            }
        case .batterySaver:
            currentScene.hardwareRefreshSchedule = OmniRefreshCadencePreset.powerSaver.schedule
            currentScene.showsTemperatureMonitoring = false
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.awakeProvider.disengage()
                self.currentScene.isAwakeEngaged = false
                self.currentScene.awakeRemainingSeconds = nil
                self.currentScene.awakeTotalSeconds = nil
                self.refreshUI()
            }
        case .presentation:
            if !currentScene.isInputMuted {
                viewModel.onToggleInputMute()
            }
            if !clipboardMonitor.isPaused {
                clipboardMonitor.setPaused(true)
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.awakeProvider.engage(mode: .displayAlwaysOn, timeoutSeconds: nil)
                self.currentScene.isAwakeEngaged = await self.awakeProvider.isEngaged
                self.currentScene.awakeMode = .displayAlwaysOn
                self.currentScene.awakeRemainingSeconds = await self.awakeProvider.secondsRemaining
                self.currentScene.awakeTotalSeconds = nil
                self.refreshUI()
            }
        }
        syncVitalsAndClipboardActivation()
        startPeriodicHardwareSnapshotRefresh()
        let titleKey = "profile." + profile.rawValue
        let toastKey = isAutomatic ? "toast.profileAutoSwitched" : "toast.profileApplied"
        let profileMsg = OmniL10n.trFormat(toastKey, OmniL10n.tr(titleKey))
        viewModel.showToast(profileMsg)
        presentLiveHUD(
            OmniLiveHUDNotice(
                symbolName: "sparkles.rectangle.stack.fill",
                title: profileMsg,
                tint: .brand
            )
        )
        refreshUI()
    }

    private func runNetworkLatencyDiagnostic() {
        guard !viewModel.isRunningNetworkLatencyTest else { return }
        viewModel.isRunningNetworkLatencyTest = true
        let gateway = currentScene.linkDetails.router
        viewModel.networkDiagnosticResult.gatewayHost = gateway
        viewModel.networkDiagnosticResult.lastError = nil

        Task { [weak self] in
            async let gwLatency: Double? = {
                guard let gateway, !gateway.isEmpty else { return nil }
                return await OmniNetworkDiagnosticsRunner.runPing(host: gateway)
            }()
            async let dnsLatency = OmniNetworkDiagnosticsRunner.runPing(host: "1.1.1.1")
            let (gwMs, dnsMs) = await (gwLatency, dnsLatency)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.viewModel.isRunningNetworkLatencyTest = false
                self.viewModel.networkDiagnosticResult.gatewayLatencyMs = gwMs
                self.viewModel.networkDiagnosticResult.publicDNSLatencyMs = dnsMs
            }
        }
    }

    private func fetchPublicIPDiagnostic() {
        guard !viewModel.isFetchingPublicIP else { return }
        viewModel.isFetchingPublicIP = true
        viewModel.networkDiagnosticResult.lastError = nil
        Task { [weak self] in
            let outcome = await OmniNetworkDiagnosticsRunner.fetchPublicIP()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.viewModel.isFetchingPublicIP = false
                switch outcome {
                case .success(let info):
                    self.viewModel.networkDiagnosticResult.publicIP = info.ip
                    self.viewModel.networkDiagnosticResult.publicIPLocation = info.location
                case .failure(let error):
                    self.viewModel.networkDiagnosticResult.lastError = error.localizedDescription
                }
            }
        }
    }

    private func flushDNSCacheDiagnostic() {
        guard !viewModel.isFlushingDNSCache else { return }
        viewModel.isFlushingDNSCache = true
        Task { [weak self] in
            let ok = await OmniNetworkDiagnosticsRunner.flushDNSCache()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.viewModel.isFlushingDNSCache = false
                self.viewModel.networkDiagnosticResult.dnsFlushed = ok
                self.viewModel.showToast(
                    OmniL10n.tr(ok ? "toast.dnsFlushed" : "toast.dnsFlushFailed")
                )
            }
        }
    }

    // MARK: - 阶段二：⌘K 快捷命令、自动化规则引擎、AppIntents 与 Apple Intelligence 端侧能力

    func bindAppIntentsBridge() {
        OmniAppIntentsBridge.shared.onEngageAwake = { [weak self] hours in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let durationSec: Int? = {
                guard let hours else { return 1800 }
                return hours <= 0 ? nil : hours * 3600
            }()
            self.executeCommandAction(.engageAwake(mode: self.currentScene.awakeMode, durationSeconds: durationSec))
            return OmniL10n.tr("appIntents.awakeEngaged")
        }
        OmniAppIntentsBridge.shared.onDisengageAwake = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.executeCommandAction(.disengageAwake)
            return OmniL10n.tr("appIntents.awakeDisengaged")
        }
        OmniAppIntentsBridge.shared.onSwitchSceneProfile = { [weak self] profile in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.applySceneProfile(profile, isAutomatic: false)
            return OmniL10n.trFormat("toast.profileApplied", OmniL10n.tr("profile." + profile.rawValue))
        }
        OmniAppIntentsBridge.shared.onToggleMicMute = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let nextMuted = !self.currentScene.isInputMuted
            self.viewModel.onToggleInputMute()
            return OmniL10n.tr(nextMuted ? "appIntents.micMuted" : "appIntents.micUnmuted")
        }
        OmniAppIntentsBridge.shared.onQuerySystemSummary = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let bat = Int((self.currentScene.batteryLevel * 100.0).rounded())
            let cpu = Int(self.currentScene.systemVitals.cpuUsagePercent.rounded())
            let mem = Int((self.currentScene.systemVitals.memoryUsedFraction * 100.0).rounded())
            let watts = self.currentScene.wattage.map { String(format: "%.1fW", $0) } ?? "--"
            return OmniL10n.trFormat("appIntents.summaryFormat", bat, watts, cpu, mem)
        }
        OmniAppIntentsBridge.shared.onToggleNightShift = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.viewModel.onToggleNightShift()
            return OmniL10n.tr("appIntents.nightShiftToggled")
        }
        OmniAppIntentsBridge.shared.onToggleTrueTone = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.viewModel.onToggleTrueTone()
            return OmniL10n.tr("appIntents.trueToneToggled")
        }
        OmniAppIntentsBridge.shared.onSleepDisplay = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.viewModel.onSleepDisplayNow()
            return OmniL10n.tr("appIntents.displaySleepTriggered")
        }
        OmniAppIntentsBridge.shared.onEjectAllVolumes = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let count = OmniVolumeEjector.ejectableVolumes(from: self.currentScene.systemVitals.mountedVolumes).count
            guard count > 0 else {
                return OmniL10n.tr("toast.noEjectableVolumes")
            }
            self.viewModel.onEjectAllExternalVolumes()
            return OmniL10n.trFormat("toast.allVolumesEjected", count)
        }
        OmniAppIntentsBridge.shared.onStartScreenCleaning = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.viewModel.onStartScreenCleaning()
            return OmniL10n.tr("appIntents.screenCleaningStarted")
        }
        OmniAppIntentsBridge.shared.onStartFocusTimer = { [weak self] minutes in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let clamped = max(1, min(360, minutes))
            self.viewModel.onStartFocusTimer(clamped, nil)
            return OmniL10n.trFormat("toast.focusTimerStarted", clamped)
        }
        OmniAppIntentsBridge.shared.onStopFocusTimer = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            self.viewModel.onStopFocusTimer()
            return OmniL10n.tr("appIntents.focusTimerStopped")
        }
        OmniAppIntentsBridge.shared.onRunHardwareAIDiagnosis = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let status = OmniAppleIntelligenceService.currentAvailability()
            self.viewModel.appleIntelligenceStatus = status
            guard status.isAvailable else {
                return OmniL10n.tr("appIntents.aiUnavailable")
            }
            do {
                let advice = try await OmniAppleIntelligenceService.diagnoseSystemHealth(scene: self.currentScene)
                self.viewModel.hardwareAIDiagnosisText = advice
                return advice
            } catch let aiError as OmniAppleIntelligenceError {
                return Self.diagnosticMessage(for: aiError)
            } catch {
                return OmniL10n.trFormat("settings.ai.error.generationFailedFormat", error.localizedDescription)
            }
        }
        OmniAppIntentsBridge.shared.onSummarizeLatestClipboard = { [weak self] in
            guard let self else { return OmniL10n.tr("appIntents.notReady") }
            let status = OmniAppleIntelligenceService.currentAvailability()
            self.viewModel.appleIntelligenceStatus = status
            guard status.isAvailable else {
                return OmniL10n.tr("appIntents.aiUnavailable")
            }
            guard let latestEntry = self.viewModel.clipboardEntries.first(where: {
                !$0.plainTextRepresentation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) else {
                return OmniL10n.tr("appIntents.clipboardEmpty")
            }
            let rawText = self.viewModel.onLoadClipboardFullText(latestEntry)
            do {
                return try await OmniAppleIntelligenceService.transformClipboardText(rawText, mode: .summarize)
            } catch let aiError as OmniAppleIntelligenceError {
                return Self.diagnosticMessage(for: aiError)
            } catch {
                return OmniL10n.trFormat("settings.ai.error.generationFailedFormat", error.localizedDescription)
            }
        }
    }

    func bindStageTwoCallbacks() {
        viewModel.onExecuteCommandAction = { [weak self] action in
            self?.executeCommandAction(action)
        }

        viewModel.onParseAICommandQuery = { [weak self] query in
            guard let self else { return ([], nil) }
            let status = OmniAppleIntelligenceService.currentAvailability()
            self.viewModel.appleIntelligenceStatus = status
            let fallback = OmniCommandPaletteEngine.parseNaturalLanguageFallback(query: query, scene: self.currentScene)

            if status.isAvailable {
                let audioNames = self.currentScene.outputDevices.map(\.name)
                let displayNames = self.currentScene.ddcDisplays.map(\.name)
                if let plan = try? await OmniAppleIntelligenceService.parseCommandIntent(
                    query: query,
                    availableAudioNames: audioNames,
                    availableDisplayNames: displayNames
                ) {
                    var aiActions = plan.toCommandActions(scene: self.currentScene)
                    // 若确定性引擎已明确识别开启防休眠，则剔除模型可能误判的关闭防休眠动作，并将遗漏动作补齐
                    let fallbackWantsAwake = fallback.contains {
                        if case .engageAwake = $0 { return true }
                        return false
                    }
                    if fallbackWantsAwake {
                        aiActions.removeAll { $0 == .disengageAwake }
                    }
                    var merged = aiActions
                    for act in fallback where !merged.contains(act) {
                        if case .engageAwake = act, merged.contains(where: { if case .engageAwake = $0 { return true }; return false }) {
                            continue
                        }
                        merged.append(act)
                    }
                    if !merged.isEmpty {
                        return (merged, plan.summary.isEmpty ? nil : plan.summary)
                    }
                }
            }
            return (fallback, nil)
        }

        viewModel.onRunHardwareAIDiagnosis = { [weak self] in
            self?.runHardwareAIDiagnosis()
        }

        viewModel.onRefreshAppleIntelligenceStatus = { [weak self] in
            guard let self else { return }
            OmniAppleIntelligenceService.resetRuntimeProbeCache()
            let status = OmniAppleIntelligenceService.currentAvailability()
            self.viewModel.appleIntelligenceStatus = status
            self.viewModel.aiSelfTestMessage = nil
            if !status.isAvailable {
                self.triggerAutoAppleIntelligenceProbeIfNeeded(force: true)
            }
        }

        viewModel.onAppearAppleIntelligenceSection = { [weak self] in
            guard let self else { return }
            let status = OmniAppleIntelligenceService.currentAvailability()
            self.viewModel.appleIntelligenceStatus = status
            self.triggerAutoAppleIntelligenceProbeIfNeeded(force: false)
        }

        viewModel.onRunAppleIntelligenceSelfTest = { [weak self] in
            self?.runAppleIntelligenceProbeTask {
                await OmniAppleIntelligenceService.runSelfTest()
            }
        }

        viewModel.onToggleAutomationRule = { [weak self] ruleID, enabled in
            guard let self else { return }
            guard let idx = self.currentScene.automationRules.firstIndex(where: { $0.id == ruleID }) else { return }
            self.currentScene.automationRules[idx].isEnabled = enabled
            if enabled {
                let updatedRule = self.currentScene.automationRules[idx]
                let ctx = self.buildAutomationContext()
                if updatedRule.trigger.isSatisfied(in: ctx) {
                    self.executeAutomationActions(updatedRule.actions, ruleName: updatedRule.name)
                }
            }
            self.refreshUI()
        }

        viewModel.onAddAutomationRule = { [weak self] rule in
            guard let self else { return }
            self.currentScene.automationRules.append(rule)
            if rule.isEnabled {
                let ctx = self.buildAutomationContext()
                if rule.trigger.isSatisfied(in: ctx) {
                    self.executeAutomationActions(rule.actions, ruleName: rule.name)
                }
            }
            self.viewModel.showToast(OmniL10n.tr("toast.automationRuleAdded"))
            self.refreshUI()
        }

        viewModel.onDeleteAutomationRule = { [weak self] ruleID in
            guard let self else { return }
            self.currentScene.automationRules.removeAll { $0.id == ruleID }
            self.refreshUI()
        }

        viewModel.onTransformClipboardEntryWithAI = { [weak self] entry, mode in
            guard let self else { return .failure(.emptyInput) }
            let rawText = self.viewModel.onLoadClipboardFullText(entry)
            do {
                let transformed = try await OmniAppleIntelligenceService.transformClipboardText(rawText, mode: mode)
                return .success(transformed)
            } catch let error as OmniAppleIntelligenceError {
                return .failure(error)
            } catch {
                return .failure(.generationFailed(error.localizedDescription))
            }
        }

        viewModel.onExtractClipboardTagsWithAI = { [weak self] entry in
            guard let self else { return .failure(.emptyInput) }
            let rawText = self.viewModel.onLoadClipboardFullText(entry)
            do {
                let tags = try await OmniAppleIntelligenceService.extractClipboardTags(for: rawText)
                return .success(tags)
            } catch let error as OmniAppleIntelligenceError {
                return .failure(error)
            } catch {
                return .failure(.generationFailed(error.localizedDescription))
            }
        }

        viewModel.onSmartSaveEntryAsSnippetWithAI = { [weak self] entry in
            guard let self else { return nil }
            let rawText = self.viewModel.onLoadClipboardFullText(entry)
            return try? await OmniAppleIntelligenceService.suggestSnippetMetadata(for: rawText)
        }
    }

    func executeCommandAction(_ action: OmniCommandAction) {
        switch action {
        case .selectOutputDevice(let deviceID):
            viewModel.onSelectOutputDevice(deviceID)
        case .toggleOutputMute:
            viewModel.onToggleMute()
        case .selectInputDevice(let deviceID):
            viewModel.onSelectInputDevice(deviceID)
        case .toggleInputMute:
            viewModel.onToggleInputMute()
        case .toggleBluetoothPeripheral(let id, let connect):
            viewModel.onToggleBluetoothDeviceConnection(id, connect)
        case .engageAwake(let mode, let durationSeconds):
            Task { @MainActor [weak self] in
                guard let self else { return }
                let ok = await self.awakeProvider.engage(mode: mode, timeoutSeconds: durationSeconds)
                if ok {
                    self.currentScene.isAwakeEngaged = await self.awakeProvider.isEngaged
                    self.currentScene.awakeMode = mode
                    self.currentScene.awakeSelectedDuration = durationSeconds
                    self.currentScene.awakeTotalSeconds = durationSeconds
                    self.currentScene.awakeRemainingSeconds = await self.awakeProvider.secondsRemaining
                    self.viewModel.showToast(OmniL10n.tr("toast.commandExecuted"))
                } else {
                    self.viewModel.showToast(OmniL10n.tr("toast.awakeFailed"))
                }
                self.refreshUI()
            }
        case .disengageAwake:
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.awakeProvider.disengage()
                self.currentScene.isAwakeEngaged = false
                self.currentScene.awakeRemainingSeconds = nil
                self.currentScene.awakeTotalSeconds = nil
                self.viewModel.showToast(OmniL10n.tr("toast.commandExecuted"))
                self.refreshUI()
            }
        case .setDisplayBrightness(let displayID, let brightness):
            viewModel.onDDCBrightnessChanged(displayID, brightness)
        case .setDisplayInputSource(let displayID, let inputSource):
            viewModel.onDDCInputSourceSelected(displayID, inputSource)
        case .applySceneProfile(let profile):
            applySceneProfile(profile, isAutomatic: false)
        case .applyDeskProfile(let id):
            applyDeskProfile(id: id, isAutomatic: false)
        case .toggleCapsule(let kind):
            viewModel.onUpdateCapsuleEnabled(kind, !currentScene.isCapsuleEnabled(kind))
        case .pasteSnippet(let snippetID):
            if let snippet = viewModel.clipboardSnippets.first(where: { $0.id == snippetID }) {
                viewModel.onActivateClipboardSnippet(snippet, OmniClipboardModifierMask())
            }
        case .openClipboardPanel:
            statusController?.openClipboardPanel(forcedPosition: .statusItem)
        case .openSettings:
            settingsWindowController?.showSettings(initialTab: nil)
        case .lockScreen:
            viewModel.onLockScreenNow()
        case .toggleSystemDarkMode:
            viewModel.onToggleSystemDarkMode()
        case .toggleNightShift:
            viewModel.onToggleNightShift()
        case .toggleTrueTone:
            viewModel.onToggleTrueTone()
        case .sleepDisplay:
            viewModel.onSleepDisplayNow()
        case .startScreenCleaning:
            viewModel.onStartScreenCleaning()
        case .toggleKeyboardCleaning:
            viewModel.onToggleKeyboardCleaning()
        case .pickScreenColor:
            viewModel.onPickScreenColor()
        case .toggleStageManager:
            viewModel.onToggleStageManager()
        case .toggleHiddenFiles:
            viewModel.onToggleHiddenFiles()
        case .toggleDockAutoHide:
            viewModel.onToggleDockAutoHide()
        case .emptyTrash:
            viewModel.onEmptyTrash()
        case .quitAllApps:
            viewModel.onQuitAllApps()
        case .openStorageCleaner:
            viewModel.route = .systemVitalsDetails
            viewModel.onRefreshMaintenanceState()
            viewModel.onScanStorageCleanup()
        case .runHardwareAIDiagnosis:
            viewModel.route = .systemVitalsDetails
            runHardwareAIDiagnosis()
        case .ejectVolume(let mountPath, let name):
            viewModel.onEjectVolume(mountPath, name)
        case .ejectAllExternalVolumes:
            viewModel.onEjectAllExternalVolumes()
        case .startFocusTimer(let minutes):
            viewModel.onStartFocusTimer(minutes, nil)
        case .toggleFocusTimerPause:
            viewModel.onToggleFocusTimerPause()
        case .extendFocusTimer(let minutes):
            viewModel.onExtendFocusTimer(minutes)
        case .stopFocusTimer:
            viewModel.onStopFocusTimer()
        case .focusWindow(let pid, let title):
            statusController?.panel.dismissPanel()
            _ = OmniWindowManagerController.focusWindow(pid: pid, title: title)
        case .applyWindowLayout(let preset):
            statusController?.panel.dismissPanel()
            let outcome = OmniWindowManagerController.applyLayout(preset)
            switch outcome {
            case .applied:
                break
            case .missingAccessibilityPermission:
                viewModel.isAccessibilityTrusted = false
                viewModel.showToast(OmniL10n.tr("toast.windowLayoutRequiresAccessibility"))
            case .noTargetWindow:
                viewModel.showToast(OmniL10n.tr("toast.actionFailed"))
            }
        case .runAutomationRule(let id):
            viewModel.onRunAutomationRuleNow(id)
        }
    }

    func presentLiveHUD(_ notice: OmniLiveHUDNotice) {
        guard currentScene.showsLiveHUDFeedback, !isDisplayAsleep else { return }
        liveHUDController.show(
            notice,
            accentTheme: currentScene.accentTheme,
            visualTheme: currentScene.visualTheme,
            backdropStyle: currentScene.panelBackdropStyle,
            glassIntensity: currentScene.liquidGlassIntensity
        )
    }

    func syncFocusTimerTicker() {
        focusTimerTask?.cancel()
        focusTimerTask = nil
        statusController?.syncFocusTimerStatusItem(snapshot: currentScene.focusTimer, now: Date())
        guard !isDisplayAsleep, currentScene.focusTimer.phase == .running else {
            return
        }
        if currentScene.focusTimer.hasReachedCompletion(at: Date()) {
            completeFocusTimer()
            return
        }
        focusTimerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled, let self, !self.isDisplayAsleep else { return }
                let now = Date()
                if self.currentScene.focusTimer.hasReachedCompletion(at: now) {
                    self.completeFocusTimer()
                    return
                }
                self.statusController?.syncFocusTimerStatusItem(snapshot: self.currentScene.focusTimer, now: now)
                if self.panelDemandToken != nil {
                    self.viewModel.focusTimerNow = now
                }
            }
        }
    }

    private func completeFocusTimer() {
        focusTimerTask?.cancel()
        focusTimerTask = nil
        let finishedSnapshot = currentScene.focusTimer
        NSSound(named: NSSound.Name("Glass"))?.play()

        if finishedSnapshot.mode == .pomodoro {
            let now = Date()
            let nextSnapshot = OmniFocusTimerEngine.advancePomodoroPhase(from: finishedSnapshot, now: now)
            currentScene.focusTimer = nextSnapshot
            viewModel.focusTimerNow = now
            let title = OmniL10n.tr(
                nextSnapshot.isBreakPhase ? "hud.pomodoro.breakStartedTitle" : "hud.pomodoro.workStartedTitle"
            )
            let body = nextSnapshot.formattedRemaining(at: now)
            viewModel.showToast(title)
            presentLiveHUD(
                OmniLiveHUDNotice(
                    symbolName: nextSnapshot.isBreakPhase ? "cup.and.saucer.fill" : "flame.fill",
                    title: title,
                    detail: body,
                    tint: nextSnapshot.isBreakPhase ? .green : .brand,
                    progress: 0.0,
                    durationSeconds: 3.0
                )
            )
            postLocalNotification(
                identifier: "torus.focusTimer.pomodoroPhase",
                title: title,
                body: body
            )
            syncFocusTimerTicker()
            refreshUI()
            return
        }

        currentScene.focusTimer = OmniFocusTimerEngine.markCompleted(finishedSnapshot)
        statusController?.syncFocusTimerStatusItem(snapshot: currentScene.focusTimer)
        viewModel.focusTimerNow = Date()
        let title = OmniL10n.tr("hud.focusTimer.completedTitle")
        let body = OmniL10n.tr("hud.focusTimer.completedBody")
        viewModel.showToast(title)
        presentLiveHUD(
            OmniLiveHUDNotice(
                symbolName: "checkmark.circle.fill",
                title: title,
                detail: body,
                tint: .green,
                progress: 1.0,
                durationSeconds: 3.5
            )
        )
        postLocalNotification(
            identifier: "torus.focusTimer.completed",
            title: title,
            body: body
        )
        refreshUI()
    }

    func applyAppInputSourceRuleIfNeeded(forBundleID bundleID: String) {
        let currentSourceID = currentScene.inputSources.first(where: \.isCurrent)?.id
        var excluded: Set<String> = []
        if let selfBundle = Bundle.main.bundleIdentifier {
            excluded.insert(selfBundle)
        }
        guard let rule = OmniAppInputSourceMatcher.resolveTargetInputSource(
            forBundleID: bundleID,
            rules: currentScene.appInputSourceRules,
            currentInputSourceID: currentSourceID,
            autoSwitchEnabled: currentScene.autoSwitchInputSourceEnabled,
            excludedBundleIDs: excluded
        ) else {
            return
        }
        if OmniSystemHardwareBridge.selectInputSource(id: rule.inputSourceID) {
            refreshInputSourceSnapshot()
        }
    }

    func handleURLRoute(_ route: OmniURLRoute) {
        switch route {
        case .openPanel(let targetRoute):
            if let targetRoute {
                viewModel.route = targetRoute
                statusController?.presentPanelOnStartup()
            } else {
                statusController?.toggleMainPanelFromHotKey()
            }
        case .openClipboard:
            statusController?.openClipboardPanel(forcedPosition: .statusItem)
        case .openSettings:
            settingsWindowController?.showSettings(initialTab: nil)
        case .engageAwake(let mode, let durationSeconds):
            executeCommandAction(.engageAwake(mode: mode, durationSeconds: durationSeconds))
        case .disengageAwake:
            executeCommandAction(.disengageAwake)
        case .applySceneProfile(let profile):
            applySceneProfile(profile, isAutomatic: false)
        case .toggleDarkMode:
            viewModel.onToggleSystemDarkMode()
        case .toggleNightShift:
            viewModel.onToggleNightShift()
        case .toggleTrueTone:
            viewModel.onToggleTrueTone()
        case .toggleMicMute:
            viewModel.onToggleInputMute()
        case .toggleOutputMute:
            viewModel.onToggleMute()
        case .lockScreen:
            viewModel.onLockScreenNow()
        case .sleepDisplay:
            viewModel.onSleepDisplayNow()
        case .startScreenCleaning:
            viewModel.onStartScreenCleaning()
        case .toggleKeyboardCleaning:
            viewModel.onToggleKeyboardCleaning()
        case .pickScreenColor:
            viewModel.onPickScreenColor()
        case .toggleStageManager:
            viewModel.onToggleStageManager()
        case .toggleHiddenFiles:
            viewModel.onToggleHiddenFiles()
        case .toggleDockAutoHide:
            viewModel.onToggleDockAutoHide()
        case .emptyTrash:
            viewModel.onEmptyTrash()
        case .quitAllApps:
            viewModel.onQuitAllApps()
        case .ejectAllExternalVolumes:
            viewModel.onEjectAllExternalVolumes()
        case .startFocusTimer(let minutes):
            viewModel.onStartFocusTimer(minutes, nil)
        case .pauseFocusTimer:
            if currentScene.focusTimer.phase == .running {
                viewModel.onToggleFocusTimerPause()
            }
        case .resumeFocusTimer:
            if currentScene.focusTimer.phase == .paused {
                viewModel.onToggleFocusTimerPause()
            }
        case .extendFocusTimer(let minutes):
            viewModel.onExtendFocusTimer(minutes)
        case .stopFocusTimer:
            viewModel.onStopFocusTimer()
        case .applyWindowLayout(let preset):
            executeCommandAction(.applyWindowLayout(preset))
        case .showLiveHUD(let payload):
            presentLiveHUD(payload.toHUDNotice())
        }
    }

    func triggerAutoAppleIntelligenceProbeIfNeeded(force: Bool = false) {
        let status = OmniAppleIntelligenceService.currentAvailability()
        viewModel.appleIntelligenceStatus = status
        let runningLabel = OmniL10n.tr("settings.ai.selfTest.running")
        if status.isAvailable || status == .requiresMacOS26 {
            if viewModel.aiSelfTestMessage == runningLabel {
                viewModel.aiSelfTestMessage = nil
            }
            return
        }
        guard OmniAppleIntelligenceService.shouldRunAutoProbe(force: force) else {
            return
        }
        runAppleIntelligenceProbeTask {
            await OmniAppleIntelligenceService.autoProbeIfNeeded(force: force)
        }
    }

    private func runAppleIntelligenceProbeTask(
        operation: @escaping @Sendable () async -> Result<TimeInterval, OmniAppleIntelligenceError>?
    ) {
        guard !viewModel.isRunningAISelfTest else { return }
        let runningLabel = OmniL10n.tr("settings.ai.selfTest.running")
        let previousMessage = viewModel.aiSelfTestMessage
        viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
        viewModel.isRunningAISelfTest = true
        viewModel.aiSelfTestMessage = runningLabel
        Task { [weak self] in
            let probeResult = await operation()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.viewModel.isRunningAISelfTest = false
                self.viewModel.appleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
                guard let probeResult else {
                    if self.viewModel.aiSelfTestMessage == runningLabel {
                        self.viewModel.aiSelfTestMessage = (previousMessage == runningLabel) ? nil : previousMessage
                    }
                    return
                }
                switch probeResult {
                case .success(let elapsed):
                    self.viewModel.aiSelfTestMessage = OmniL10n.trFormat("settings.ai.selfTest.passedFormat", elapsed)
                case .failure(let error):
                    self.viewModel.aiSelfTestMessage = Self.diagnosticMessage(for: error)
                }
            }
        }
    }

    private static func diagnosticMessage(for error: OmniAppleIntelligenceError) -> String {
        switch error {
        case .generationFailed(let detail):
            return OmniL10n.trFormat(error.localizedDiagnosticKey, detail)
        case .unavailable(let status):
            let diagSummary = OmniAppleIntelligenceService.runtimeDiagnostics().summaryLine
            switch status {
            case .requiresMacOS26:
                return OmniL10n.tr("settings.ai.error.requiresMacOS26Detail")
            case .deviceNotEligible:
                return OmniL10n.trFormat("settings.ai.error.deviceNotEligibleDetail", diagSummary)
            case .notEnabled:
                return OmniL10n.tr("settings.ai.error.notEnabledDetail")
            case .modelNotReady:
                return OmniL10n.tr("settings.ai.status.modelNotReady")
            case .available, .unavailable:
                return OmniL10n.trFormat("settings.ai.error.generationFailedFormat", diagSummary)
            }
        case .contextTooLong, .guardrailBlocked, .modelBusy, .timedOut, .emptyInput:
            return OmniL10n.tr(error.localizedDiagnosticKey)
        }
    }

    private func runHardwareAIDiagnosis() {
        guard !viewModel.isRunningHardwareAIDiagnosis else { return }
        let status = OmniAppleIntelligenceService.currentAvailability()
        viewModel.appleIntelligenceStatus = status
        guard status.isAvailable else {
            viewModel.hardwareAIDiagnosisText = nil
            viewModel.showToast(OmniL10n.tr("toast.aiUnavailable"))
            return
        }
        viewModel.isRunningHardwareAIDiagnosis = true
        viewModel.hardwareAIDiagnosisText = ""
        let sceneSnapshot = currentScene
        Task { [weak self] in
            guard let self else { return }
            do {
                let advice = try await OmniAppleIntelligenceService.streamDiagnoseSystemHealth(
                    scene: sceneSnapshot,
                    onPartialText: { [weak self] partial in
                        await MainActor.run { [weak self] in
                            self?.viewModel.hardwareAIDiagnosisText = partial
                        }
                    }
                )
                await MainActor.run { [weak self] in
                    self?.viewModel.isRunningHardwareAIDiagnosis = false
                    self?.viewModel.hardwareAIDiagnosisText = advice
                }
            } catch let aiError as OmniAppleIntelligenceError {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.viewModel.isRunningHardwareAIDiagnosis = false
                    if (self.viewModel.hardwareAIDiagnosisText ?? "").isEmpty {
                        self.viewModel.hardwareAIDiagnosisText = nil
                    }
                    self.viewModel.showToast(Self.diagnosticMessage(for: aiError))
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.viewModel.isRunningHardwareAIDiagnosis = false
                    if (self.viewModel.hardwareAIDiagnosisText ?? "").isEmpty {
                        self.viewModel.hardwareAIDiagnosisText = nil
                    }
                    self.viewModel.showToast(OmniL10n.trFormat("settings.ai.error.generationFailedFormat", error.localizedDescription))
                }
            }
        }
    }

    func buildAutomationContext() -> OmniAutomationContext {
        var runningNames = Set<String>()
        for app in NSWorkspace.shared.runningApplications {
            if let localizedName = app.localizedName, !localizedName.isEmpty {
                runningNames.insert(localizedName)
            }
            if let bundleID = app.bundleIdentifier, !bundleID.isEmpty {
                runningNames.insert(bundleID)
            }
        }
        let activeSSID: String? = (currentScene.wifiPowerOn && currentScene.activeInterfaceType == .wifi)
            ? currentScene.ssid
            : nil
        let hasExternalDisplay = currentScene.ddcDisplays.contains { $0.id != currentScene.builtinDisplayID }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return OmniAutomationContext(
            activeWifiSSID: activeSSID,
            runningAppNames: runningNames,
            isPluggedIn: currentScene.isPluggedIn,
            hasInternalBattery: currentScene.isInternalBatteryPresent,
            batteryPercent: Int((currentScene.batteryLevel * 100.0).rounded()),
            hasExternalDisplay: hasExternalDisplay,
            currentHour: comps.hour,
            currentMinute: comps.minute,
            lastLaunchedAppName: lastLaunchedAppNameForWorkflow,
            focusTimerPhase: currentScene.focusTimer.phase
        )
    }

    func evaluateAutomationRulesIfNeeded() {
        guard hasLoadedInitialPreferences, !isEvaluatingAutomationRules else { return }
        isEvaluatingAutomationRules = true
        defer { isEvaluatingAutomationRules = false }

        let currentCtx = buildAutomationContext()
        let previousCtx = lastAutomationContext
        lastAutomationContext = currentCtx
        guard previousCtx != nil else { return }

        let triggered = OmniAutomationEvaluator.matchingRules(
            rules: currentScene.automationRules,
            previousContext: previousCtx,
            currentContext: currentCtx
        )
        for rule in triggered {
            executeAutomationActions(rule.actions, ruleID: rule.id, ruleName: rule.name)
        }
    }

    func executeAutomationActions(_ actions: [OmniAutomationAction], ruleID: UUID = UUID(), ruleName: String) {
        activeWorkflowTasks[ruleID]?.cancel()
        let normalized = OmniWorkflowExecutionPlan.normalize(actions)
        guard !normalized.isEmpty else { return }

        viewModel.showToast(OmniL10n.trFormat("toast.automationTriggered", ruleName))
        let task = Task { @MainActor [weak self] in
            for action in normalized {
                guard !Task.isCancelled, let self else { return }
                switch action {
                case .muteOutput(let mute):
                    if self.currentScene.isMuted != mute {
                        self.viewModel.onToggleMute()
                    }
                case .muteMicrophone(let mute):
                    if self.currentScene.isInputMuted != mute {
                        self.viewModel.onToggleInputMute()
                    }
                case .selectAudioOutputUID(let uid):
                    if let dev = self.currentScene.outputDevices.first(where: { $0.uid == uid && !$0.isCurrent }) {
                        self.viewModel.onSelectOutputDevice(dev.id)
                    }
                case .engageAwake(let mode):
                    if !self.currentScene.isAwakeEngaged || self.currentScene.awakeMode != mode {
                        self.executeCommandAction(.engageAwake(mode: mode, durationSeconds: nil))
                    }
                case .disengageAwake:
                    if self.currentScene.isAwakeEngaged {
                        self.executeCommandAction(.disengageAwake)
                    }
                case .pauseClipboard(let pause):
                    if self.clipboardMonitor.isPaused != pause {
                        self.clipboardMonitor.setPaused(pause)
                    }
                case .applySceneProfile(let profile):
                    if self.currentScene.activeSceneProfile != profile {
                        self.applySceneProfile(profile, isAutomatic: true)
                    }
                case .setRefreshCadence(let preset):
                    self.currentScene.hardwareRefreshSchedule = preset.schedule
                    self.startPeriodicHardwareSnapshotRefresh()
                case .delaySeconds(let seconds):
                    try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                case .setDarkMode(let dark):
                    if self.viewModel.isSystemDarkMode != dark {
                        self.viewModel.onToggleSystemDarkMode()
                    }
                case .setNightShift(let enabled):
                    if self.viewModel.isNightShiftEnabled != enabled {
                        self.viewModel.onToggleNightShift()
                    }
                case .setTrueTone(let enabled):
                    if self.viewModel.isTrueToneEnabled != enabled {
                        self.viewModel.onToggleTrueTone()
                    }
                case .startFocusTimer(let minutes):
                    self.viewModel.onStartFocusTimer(minutes, nil)
                case .ejectAllExternalVolumes:
                    self.viewModel.onEjectAllExternalVolumes()
                case .showLiveHUD(let title, let detail):
                    self.presentLiveHUD(
                        OmniLiveHUDNotice(
                            symbolName: "bolt.fill",
                            title: title,
                            detail: detail,
                            tint: .brand
                        )
                    )
                }
            }
            self?.activeWorkflowTasks.removeValue(forKey: ruleID)
        }
        activeWorkflowTasks[ruleID] = task
    }

    // MARK: - 阶段三：5 套内置 JSON 插件模板库与多外接屏工作台快照 (Desk Profiles)

    func bindStageThreeCallbacks() {
        viewModel.onInstallPluginTemplate = { [weak self] template in
            guard let self else { return }
            let dir = OmniLocalIconPluginLoader.defaultPluginsDirectory
            let preferredID = template.manifest.id
            // 立即在主线程同步生效首选插件 ID 并开启菜单栏胶囊，确保开关瞬间反馈且状态一致
            self.currentScene.preferredLocalPluginID = preferredID
            self.currentScene.setCapsuleEnabled(.plugin, true)
            self.currentScene.localPluginSnapshot = OmniLocalIconPluginSnapshot(
                pluginID: template.manifest.id,
                pluginName: template.manifest.name,
                topLabel: template.initialData.title ?? template.manifest.label,
                bottomValue: template.initialData.value,
                accentHex: template.initialData.accentHex,
                tooltip: template.initialData.tooltip,
                folderName: template.folderName
            )
            self.syncVitalsAndClipboardActivation()
            self.refreshUI()

            Task.detached(priority: .userInitiated) { [weak self] in
                let ok = OmniLocalIconPluginLoader.installTemplate(template, in: dir, overwrite: false)
                let inspection = OmniLocalIconPluginLoader.inspectPlugins(in: dir, preferredPluginID: preferredID)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if let snap = inspection.snapshot {
                        self.currentScene.localPluginSnapshot = snap
                    }
                    self.viewModel.localPluginDiagnostic = inspection.diagnostic
                    self.viewModel.availableLocalPlugins = inspection.availableSnapshots
                    self.viewModel.showToast(
                        OmniL10n.tr(ok ? "toast.pluginTemplateInstalled" : "toast.pluginSampleInstallFailed")
                    )
                    self.refreshUI()
                }
            }
        }

        viewModel.onSelectPreferredLocalPlugin = { [weak self] pluginID in
            guard let self else { return }
            self.currentScene.preferredLocalPluginID = pluginID
            if !self.currentScene.showsPluginCapsule {
                self.currentScene.setCapsuleEnabled(.plugin, true)
                self.syncVitalsAndClipboardActivation()
            }
            self.refreshLocalIconPluginNow(showToast: false)
            self.refreshUI()
        }

        viewModel.onCopyPluginTemplateCommand = { [weak self] template in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(template.shellUpdateExample, forType: .string)
            self?.viewModel.showToast(OmniL10n.tr("toast.pluginCommandCopied"))
        }

        viewModel.onUpdateActivePluginValue = { [weak self] pluginID, newValue in
            guard let self else { return }
            let dir = OmniLocalIconPluginLoader.defaultPluginsDirectory
            Task.detached(priority: .userInitiated) { [weak self] in
                let ok = OmniLocalIconPluginLoader.updatePluginValue(pluginID: pluginID, newValue: newValue, in: dir)
                let inspection = OmniLocalIconPluginLoader.inspectPlugins(in: dir, preferredPluginID: pluginID)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if let snap = inspection.snapshot {
                        self.currentScene.localPluginSnapshot = snap
                    }
                    self.viewModel.localPluginDiagnostic = inspection.diagnostic
                    self.viewModel.availableLocalPlugins = inspection.availableSnapshots
                    if ok {
                        self.viewModel.showToast(OmniL10n.tr("toast.pluginValueUpdated"))
                    }
                    self.refreshUI()
                }
            }
        }

        viewModel.onCaptureDeskProfile = { [weak self] name, bindCurrentDisplays in
            guard let self else { return }
            let profile = OmniDeskProfileMatcher.captureCurrentDeskProfile(
                name: name,
                scene: self.currentScene,
                bindCurrentDisplays: bindCurrentDisplays
            )
            self.currentScene.deskProfiles.append(profile)
            self.currentScene.activeDeskProfileID = profile.id
            self.viewModel.showToast(OmniL10n.trFormat("toast.deskProfileSaved", profile.name))
            self.refreshUI()
        }

        viewModel.onApplyDeskProfile = { [weak self] profileID in
            self?.applyDeskProfile(id: profileID, isAutomatic: false)
        }

        viewModel.onDeleteDeskProfile = { [weak self] profileID in
            guard let self else { return }
            self.currentScene.deskProfiles.removeAll { $0.id == profileID }
            if self.currentScene.activeDeskProfileID == profileID {
                self.currentScene.activeDeskProfileID = nil
            }
            self.refreshUI()
        }
    }

    func applyDeskProfile(id: UUID, isAutomatic: Bool) {
        guard let profile = currentScene.deskProfiles.first(where: { $0.id == id }) else { return }

        // 1. 按 displayID 优先、displayName 回退恢复受控外接显示器亮度
        let controllableExternals = currentScene.ddcDisplays.filter {
            $0.isControlSupported && $0.id != currentScene.builtinDisplayID
        }
        var appliedDisplayIDs = Set<UInt32>()
        for preset in profile.displayBrightnesses {
            let matched = controllableExternals.first(where: { $0.id == preset.displayID && !appliedDisplayIDs.contains($0.id) })
                ?? controllableExternals.first(where: { $0.name == preset.displayName && !appliedDisplayIDs.contains($0.id) })
            if let matched {
                appliedDisplayIDs.insert(matched.id)
                viewModel.onDDCBrightnessChanged(matched.id, preset.brightness)
            }
        }

        // 2. 恢复工作台首选音频输出
        if let audioUID = profile.audioOutputUID,
           let targetAudio = currentScene.outputDevices.first(where: { $0.uid == audioUID && !$0.isCurrent }) {
            viewModel.onSelectOutputDevice(targetAudio.id)
        }

        // 3. 恢复麦克风静音状态与防休眠模式
        if let muteMic = profile.muteMicrophone, currentScene.isInputMuted != muteMic {
            viewModel.onToggleInputMute()
        }
        if let awakeMode = profile.awakeMode,
           (!currentScene.isAwakeEngaged || currentScene.awakeMode != awakeMode) {
            executeCommandAction(.engageAwake(mode: awakeMode, durationSeconds: nil))
        }

        currentScene.activeDeskProfileID = profile.id
        let toastKey = isAutomatic ? "toast.deskProfileAutoApplied" : "toast.deskProfileApplied"
        viewModel.showToast(OmniL10n.trFormat(toastKey, profile.name))
        refreshUI()
    }

    func evaluateDeskProfileAutoApplyIfNeeded() {
        guard hasLoadedInitialPreferences, !isEvaluatingDeskProfileAutoApply else { return }
        isEvaluatingDeskProfileAutoApply = true
        defer { isEvaluatingDeskProfileAutoApply = false }

        let nextSignature = OmniDeskProfileMatcher.displaySignature(
            for: currentScene.ddcDisplays,
            builtinDisplayID: currentScene.builtinDisplayID
        )
        let previousSignature = lastDeskDisplaySignature
        lastDeskDisplaySignature = nextSignature

        guard let nextSignature,
              nextSignature != previousSignature,
              let matched = OmniDeskProfileMatcher.matchedProfile(
                  for: currentScene.ddcDisplays,
                  builtinDisplayID: currentScene.builtinDisplayID,
                  profiles: currentScene.deskProfiles
              ) else {
            return
        }
        applyDeskProfile(id: matched.id, isAutomatic: true)
    }
}
#endif
