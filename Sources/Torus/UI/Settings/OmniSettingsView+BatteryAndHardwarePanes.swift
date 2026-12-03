import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

// MARK: - 左侧分组侧栏设置：电池与硬件控制分页
extension OmniSettingsView {
    // MARK: 2. 电池与功耗（含顶栏双态实时预览）
    var batteryAndPowerSettingsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.battery.section.detailsAndAwake"), hintKey: "settings.hint.powerFlowSection") {
                HStack {
                    Text(OmniL10n.tr("label.lowBatteryThreshold"))
                    Spacer()
                    OmniPrecisionSlider(
                        value: Binding(
                            get: { Double(scene.lowBatteryRedThresholdPercent) },
                            set: { viewModel.onUpdateLowBatteryThreshold(Int($0.rounded())) }
                        ),
                        in: 10...40,
                        step: 5,
                        accentColor: brandAccent
                    )
                    .frame(width: 150)
                    Text("\(scene.lowBatteryRedThresholdPercent)%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                settingsHint("settings.hint.lowBatteryThreshold")
                Divider()
                HStack {
                    Text(OmniL10n.tr("label.fullRingThreshold"))
                    Spacer()
                    OmniPrecisionSlider(
                        value: Binding(
                            get: { Double(scene.fullRingThresholdPercent) },
                            set: { viewModel.onUpdateFullRingThreshold(Int($0.rounded())) }
                        ),
                        in: 60...100,
                        step: 5,
                        accentColor: brandAccent
                    )
                    .frame(width: 150)
                    Text("\(scene.fullRingThresholdPercent)%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                settingsHint("settings.hint.fullRingThreshold")
                Divider()
                HStack {
                    Text(OmniL10n.tr("settings.battery.label.awakeFailsafe"))
                    Spacer()
                    OmniPrecisionSlider(
                        value: Binding(
                            get: { Double(scene.failsafeThresholdPercent) },
                            set: { viewModel.onUpdateFailsafeThreshold(Int($0.rounded())) }
                        ),
                        in: 10...45,
                        step: 5,
                        accentColor: brandAccent
                    )
                    .frame(width: 150)
                    Text("\(scene.failsafeThresholdPercent)%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                settingsHint("settings.hint.failsafe")
                Divider()
                labeledToggle("settings.battery.toggle.powerFlow", hintKey: "settings.hint.powerFlow", isOn: Binding(
                    get: { scene.showsPowerFlowInBatteryCard },
                    set: { viewModel.onUpdateShowsPowerFlow($0) }
                ))
                Divider()
                labeledToggle("settings.battery.toggle.highEnergyApps", hintKey: "settings.hint.highEnergyApps", isOn: Binding(
                    get: { scene.showsHighEnergyAppsInBatteryDetails },
                    set: { viewModel.onUpdateShowsHighEnergyApps($0) }
                ))
            }

            settingsCard(title: OmniL10n.tr("settings.general.section.refresh"), hintKey: "settings.hint.refreshInterval") {
                Picker(OmniL10n.tr("label.refreshIntervalAC"), selection: Binding(
                    get: { scene.hardwareRefreshIntervalSeconds },
                    set: { viewModel.onUpdateHardwareRefreshInterval($0) }
                )) {
                    ForEach([5, 10, 15, 30, 60], id: \.self) { seconds in
                        Text(OmniL10n.trFormat("settings.general.seconds", seconds)).tag(seconds)
                    }
                }
                .frame(maxWidth: 300, alignment: .leading)
                Divider()
                Picker(OmniL10n.tr("label.refreshIntervalBattery"), selection: Binding(
                    get: { scene.batteryRefreshIntervalSeconds },
                    set: { viewModel.onUpdateBatteryRefreshInterval($0) }
                )) {
                    ForEach([5, 10, 15, 20, 30, 60], id: \.self) { seconds in
                        Text(OmniL10n.trFormat("settings.general.seconds", seconds)).tag(seconds)
                    }
                }
                .frame(maxWidth: 300, alignment: .leading)
            }

            settingsCard(title: OmniL10n.tr("settings.battery.section.chargeLimit"), hintKey: "settings.hint.chargeLimit") {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text(OmniL10n.tr("settings.battery.chargeLimit.unavailable"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            settingsCard(title: OmniL10n.tr("settings.powerHelper.section"), hintKey: "settings.powerHelper.hint") {
                HStack(spacing: 8) {
                    Circle()
                        .fill(scene.privilegedHelperStatus == .enabled ? brandAccent : (scene.privilegedHelperStatus == .requiresApproval ? Color.orange : Color.secondary.opacity(0.45)))
                        .frame(width: 7, height: 7)
                    Text(OmniL10n.tr("powerHelper.status." + scene.privilegedHelperStatus.rawValue))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button(OmniL10n.tr("settings.powerHelper.btn.refresh")) {
                        viewModel.onRefreshPrivilegedHelperStatus()
                    }
                    .controlSize(.mini)
                }

                HStack(spacing: 8) {
                    if scene.privilegedHelperStatus == .enabled {
                        Button(OmniL10n.tr("settings.powerHelper.btn.unregister")) {
                            viewModel.onUnregisterPrivilegedHelper()
                        }
                        .tint(.orange)
                    } else if scene.privilegedHelperStatus == .requiresApproval {
                        Button(OmniL10n.tr("settings.powerHelper.btn.openLoginItems")) {
                            viewModel.onOpenLoginItemsSettings()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    } else {
                        Button(OmniL10n.tr("settings.powerHelper.btn.register")) {
                            viewModel.onRegisterPrivilegedHelper()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(brandAccent)
                    }
                    Spacer()
                }
                .controlSize(.small)

                if let errMsg = viewModel.powerHelperLastError, !errMsg.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Text(OmniL10n.trFormat("settings.powerHelper.lastError", errMsg))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: 3. 硬件与控制
    var hardwareAndControlsSettingsPane: some View {
        let wifiAuth = scene.wifiScanState.locationAuthorization
        let wifiGranted = wifiAuth.isUsableForWiFiScan
        let btAuth = scene.bluetoothAuthorization
        let btGranted = btAuth.isGranted

        return VStack(alignment: .leading, spacing: 12) {
            if !wifiGranted {
                permissionNoticeBanner(
                    icon: "location.slash.fill",
                    tint: .orange,
                    title: OmniL10n.tr("onboarding.permission.wifi.title"),
                    message: OmniL10n.tr("onboarding.permission.wifi.desc"),
                    buttonTitle: (wifiAuth == .denied || wifiAuth == .restricted)
                        ? OmniL10n.tr("console.drill.wifi.scan.btn.locationSettings")
                        : OmniL10n.tr("onboarding.btn.grant")
                ) {
                    if wifiAuth == .denied || wifiAuth == .restricted {
                        viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
                    } else {
                        viewModel.onRequestWiFiLocationPermission()
                    }
                }
            }

            if !btGranted {
                permissionNoticeBanner(
                    icon: "antenna.radiowaves.left.and.right.slash",
                    tint: .orange,
                    title: OmniL10n.tr("onboarding.permission.bluetooth.title"),
                    message: OmniL10n.tr("onboarding.permission.bluetooth.desc"),
                    buttonTitle: (btAuth == .denied || btAuth == .restricted)
                        ? OmniL10n.tr("onboarding.btn.openSettings")
                        : OmniL10n.tr("onboarding.btn.grant")
                ) {
                    if btAuth == .denied || btAuth == .restricted {
                        viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
                    } else {
                        viewModel.onRequestBluetoothPermission()
                    }
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.bluetoothAudio"), hintKey: "settings.hint.bluetoothAudio") {
                labeledToggle("toggle.btIconTakeover", hintKey: "settings.hint.btTakeover", isOn: Binding(
                    get: { scene.usesBluetoothAudioIconTakeover },
                    set: { viewModel.onUpdateBluetoothIconTakeover($0) }
                ))
                Picker(OmniL10n.tr("picker.btTakeoverGlyph"), selection: Binding(
                    get: { scene.bluetoothTakeoverGlyph },
                    set: { viewModel.onUpdateBluetoothTakeoverGlyph($0) }
                )) {
                    ForEach(OmniBluetoothTakeoverGlyph.allCases) { glyph in
                        Text(OmniL10n.tr("btGlyph." + glyph.rawValue)).tag(glyph)
                    }
                }
                .disabled(!scene.usesBluetoothAudioIconTakeover)
                Divider()
                Text(OmniL10n.tr("settings.bt.label.volumeTintMode"))
                    .font(.system(size: 12))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.bluetoothVolumeTintMode },
                        set: { viewModel.onUpdateBluetoothVolumeTintMode($0) }
                    ),
                    options: OmniBluetoothVolumeTintMode.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("btTint." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                settingsHint("settings.hint.btTintMode")
                Divider()
                labeledToggle("toggle.btNetworkPriority", hintKey: "settings.hint.btNetworkPriority", isOn: Binding(
                    get: { scene.prefersNetworkIssueOverBluetoothIcon },
                    set: { viewModel.onUpdatePrefersNetworkIssueOverBluetoothIcon($0) }
                ))
                Divider()
                labeledToggle("settings.bt.toggle.showBatteryPercent", hintKey: "settings.hint.btBattery", isOn: Binding(
                    get: { scene.showsPeripheralBatteryPercentage },
                    set: { viewModel.onUpdateShowsPeripheralBattery($0) }
                ))
                Divider()
                HStack {
                    Text(OmniL10n.tr("settings.bt.label.maxVisibleDevices"))
                    Spacer()
                    Stepper(
                        "\(scene.maxVisibleBluetoothDevices)",
                        value: Binding(
                            get: { scene.maxVisibleBluetoothDevices },
                            set: { viewModel.onUpdateMaxVisibleBluetoothDevices($0) }
                        ),
                        in: 2...8
                    )
                    .monospacedDigit()
                }
                if !scene.connectedPeripherals.isEmpty {
                    Divider()
                    let btOrdered = OmniDeviceListOrganizer.organizeBluetoothDevices(
                        scene.connectedPeripherals,
                        orderIDs: scene.bluetoothDeviceOrderIDs,
                        hiddenIDs: []
                    )
                    let btHiddenSet = Set(scene.hiddenBluetoothDeviceIDs)
                    OmniDeviceOrganizerSection(
                        title: OmniL10n.tr("settings.bt.organizerTitle"),
                        rows: btOrdered.map { dev in
                            OmniDeviceOrganizerRowData(
                                id: dev.id,
                                name: dev.name,
                                subtitle: dev.isConnected ? OmniL10n.tr("console.bt.connectedTag") : nil,
                                isLockedVisible: false,
                                isHidden: btHiddenSet.contains(dev.id)
                            )
                        },
                        theme: scene.accentTheme,
                        onToggleHidden: { id, hidden in
                            viewModel.onToggleHiddenBluetoothDevice(id, hidden)
                        },
                        onMove: { id, delta in
                            viewModel.onMoveBluetoothDeviceOrder(id, delta)
                        },
                        onReset: {
                            viewModel.onResetBluetoothCustomization()
                        }
                    )
                }
            }

            settingsCard(title: OmniL10n.tr("settings.audio.section.output"), hintKey: "settings.hint.nativeControlDesc") {
                labeledToggle("toggle.alwaysExpandAudioDevices", hintKey: "settings.hint.alwaysExpand", isOn: Binding(
                    get: { scene.alwaysExpandsAudioDeviceList },
                    set: { viewModel.onUpdateAlwaysExpandsAudioDeviceList($0) }
                ))
                Divider()
                HStack {
                    Text(OmniL10n.tr("settings.audio.label.maxVisibleDevices"))
                    Spacer()
                    Stepper(
                        "\(scene.maxVisibleAudioDevices)",
                        value: Binding(
                            get: { scene.maxVisibleAudioDevices },
                            set: { viewModel.onUpdateMaxVisibleAudioDevices($0) }
                        ),
                        in: 2...8
                    )
                    .monospacedDigit()
                }
                Divider()
                HStack {
                    Text(OmniL10n.tr("label.currentAudioOutput"))
                        .font(.system(size: 12))
                    Spacer()
                    Text(scene.currentOutputDeviceName)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                }
                HStack {
                    Text(OmniL10n.tr("label.outputControlMethod"))
                        .font(.system(size: 12))
                    Spacer()
                    Text(OmniL10n.tr("label.nativeDDCControl"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                if !scene.outputDevices.isEmpty {
                    Divider()
                    let orderedOutputs = OmniDeviceListOrganizer.organizeAudioOutputs(
                        scene.outputDevices,
                        orderUIDs: scene.audioOutputOrderUIDs,
                        hiddenUIDs: []
                    )
                    let hiddenOutputSet = Set(scene.hiddenAudioOutputUIDs)
                    OmniDeviceOrganizerSection(
                        title: OmniL10n.tr("settings.audio.outputsOrganizerTitle"),
                        rows: orderedOutputs.map { dev in
                            OmniDeviceOrganizerRowData(
                                id: dev.uid,
                                name: dev.name,
                                subtitle: dev.isCurrent ? OmniL10n.tr("console.audio.inUse") : nil,
                                isLockedVisible: dev.isCurrent,
                                isHidden: hiddenOutputSet.contains(dev.uid) && !dev.isCurrent
                            )
                        },
                        theme: scene.accentTheme,
                        onToggleHidden: { uid, hidden in
                            viewModel.onToggleHiddenAudioOutput(uid, hidden)
                        },
                        onMove: { uid, delta in
                            viewModel.onMoveAudioOutputOrder(uid, delta)
                        },
                        onReset: {
                            viewModel.onResetAudioOutputCustomization()
                        }
                    )
                }
                if !scene.inputDevices.isEmpty {
                    Divider()
                    let orderedInputs = OmniDeviceListOrganizer.organizeAudioInputs(
                        scene.inputDevices,
                        orderUIDs: scene.audioInputOrderUIDs,
                        hiddenUIDs: []
                    )
                    let hiddenInputSet = Set(scene.hiddenAudioInputUIDs)
                    OmniDeviceOrganizerSection(
                        title: OmniL10n.tr("settings.audio.inputsOrganizerTitle"),
                        rows: orderedInputs.map { dev in
                            OmniDeviceOrganizerRowData(
                                id: dev.uid,
                                name: dev.name,
                                subtitle: dev.isCurrent ? OmniL10n.tr("console.audio.inUse") : nil,
                                isLockedVisible: dev.isCurrent,
                                isHidden: hiddenInputSet.contains(dev.uid) && !dev.isCurrent
                            )
                        },
                        theme: scene.accentTheme,
                        onToggleHidden: { uid, hidden in
                            viewModel.onToggleHiddenAudioInput(uid, hidden)
                        },
                        onMove: { uid, delta in
                            viewModel.onMoveAudioInputOrder(uid, delta)
                        },
                        onReset: {
                            viewModel.onResetAudioInputCustomization()
                        }
                    )
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.displays"), hintKey: "settings.hint.displays") {
                if let builtinID = scene.builtinDisplayID {
                    let rawBuiltinName = scene.builtinDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let builtinTitle = rawBuiltinName.isEmpty ? OmniL10n.tr("console.audio.builtinDisplayName") : rawBuiltinName
                    let isVisible = !scene.hiddenDisplayIDs.contains(builtinID)
                    Toggle(isOn: Binding(
                        get: { isVisible },
                        set: { show in viewModel.onToggleHiddenDisplay(builtinID, !show) }
                    )) {
                        HStack(spacing: 6) {
                            Text(builtinTitle)
                                .font(.system(size: 12))
                            Text(OmniL10n.tr("console.audio.builtinBadge"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(brandAccent.opacity(0.14))
                                .foregroundStyle(brandAccent)
                                .clipShape(Capsule())
                        }
                    }
                    .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                }
                ForEach(scene.ddcDisplays) { display in
                    let isVisible = !scene.hiddenDisplayIDs.contains(display.id)
                    Toggle(isOn: Binding(
                        get: { isVisible },
                        set: { show in viewModel.onToggleHiddenDisplay(display.id, !show) }
                    )) {
                        HStack(spacing: 6) {
                            Text(display.name)
                                .font(.system(size: 12))
                            Text(display.isControlSupported ? "DDC/CI" : OmniL10n.tr("console.audio.softwareDimmingBadge"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.08))
                                .foregroundStyle(.secondary)
                                .clipShape(Capsule())
                        }
                    }
                    .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                }
                if scene.builtinDisplayID == nil && scene.ddcDisplays.isEmpty {
                    Text(OmniL10n.tr("settings.displays.noneDetected"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Text(OmniL10n.tr("settings.displays.backendLabel"))
                        .font(.system(size: 12))
                    OmniSegmentedControl(
                        selection: Binding(
                            get: { scene.externalDisplayBackendMode },
                            set: { viewModel.onUpdateExternalDisplayBackendMode($0) }
                        ),
                        options: OmniExternalDisplayBackendMode.allCases.map {
                            OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("settings.displays.backend." + $0.rawValue))
                        },
                        theme: scene.accentTheme
                    )
                    settingsHint("settings.displays.backendHint")
                }
                Divider()
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: scene.isBetterDisplayRunning ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                        .foregroundStyle(scene.isBetterDisplayRunning ? Color.orange : Color.green)
                    Text(OmniL10n.tr(scene.isBetterDisplayRunning ? "settings.displays.betterDisplayRunning" : "settings.displays.nativeReady"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            settingsCard(title: OmniL10n.tr("section.network"), hintKey: "settings.hint.localIP") {
                labeledToggle("settings.network.toggle.showLocalIP", hintKey: "settings.hint.localIP", isOn: Binding(
                    get: { scene.showsLocalIPInNetworkCard },
                    set: { viewModel.onUpdateShowsLocalIPInNetworkCard($0) }
                ))
                Divider()
                labeledToggle("settings.network.toggle.confirmWiFiOff", hintKey: "settings.hint.confirmWiFiOff", isOn: Binding(
                    get: { scene.confirmsWiFiPowerOff },
                    set: { viewModel.onUpdateConfirmsWiFiPowerOff($0) }
                ))
            }
        }
    }

}
#endif
