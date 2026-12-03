import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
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

        viewModel.onApplyCapsulePreset = { [weak self] preset in
            guard let self else { return }
            self.currentScene.applyCapsulePreset(preset)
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
            if action == .toggleClipboard {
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
            self.refreshUI()
        }

        viewModel.onUpdatePreferredReleaseMirror = { [weak self] mirror in
            guard let self else { return }
            self.currentScene.preferredReleaseMirror = mirror
            OmniUpdaterController.shared.syncPreferredMirror(mirror)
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
            self.currentScene.enablesHoverToOpenPanel = enabled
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

        viewModel.onCheckForUpdates = { [weak self] in
            let mirror = self?.currentScene.preferredReleaseMirror ?? .direct
            OmniUpdaterController.shared.checkForUpdates(mirror: mirror)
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
            if enabled {
                if !self.currentScene.enabledPopupSections.contains(sec) {
                    self.currentScene.enabledPopupSections.append(sec)
                }
            } else if self.currentScene.enabledPopupSections.count > 1 {
                self.currentScene.enabledPopupSections.removeAll { $0 == sec }
            }
            self.syncVitalsAndClipboardActivation()
            self.persistPopupSectionPreferences(
                order: self.currentScene.popupSectionOrder,
                enabled: self.currentScene.enabledPopupSections
            )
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
            let defaultOrder = OmniPopupSectionOrder.normalized([])
            self.currentScene.popupSectionOrder = defaultOrder
            self.currentScene.enabledPopupSections = OmniPopupSection.allCases
            self.viewModel.showToast(OmniL10n.tr("toast.sectionOrderReset"))
            self.persistPopupSectionPreferences(order: defaultOrder, enabled: OmniPopupSection.allCases)
            self.refreshUI()
        }

        viewModel.onOpenSettingsWindow = { [weak self] tab in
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
            let document = OmniSettingsTransferDocument(preferences: prefs)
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
            currentScene.enabledPopupSections = OmniPopupSection.allCases
        } else {
            var seen = Set<OmniPopupSection>()
            let restored = prefs.enabledPopupSectionRawValues
                .compactMap { OmniPopupSection(rawValue: $0) }
                .filter { seen.insert($0).inserted }
            currentScene.enabledPopupSections = restored.isEmpty ? OmniPopupSection.allCases : restored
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
}
#endif
