import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

// MARK: - 左侧分组侧栏设置：频道 3 电源与防休眠 & 频道 4 外设、显示与网络
extension OmniSettingsView {
    // MARK: 3. 电源与防休眠（单页高内聚：实时流向 + 防休眠 + 充电保护 + 唯一特权守护进程卡）
    var powerAndAwakeSettingsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                let batteryPct = Int((scene.batteryLevel * 100).rounded())
                Label("\(batteryPct)%", systemImage: scene.isCharging ? "battery.100.bolt" : "battery.75")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background((scene.isCharging ? brandAccent : Color.primary).opacity(0.10), in: Capsule())

                if let watts = scene.wattage {
                    Text(String(format: "%.1f W", watts))
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
                if let health = scene.batteryHealthPercent {
                    Text(OmniL10n.trFormat("settings.power.healthChip", health))
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
                if scene.isAwakeEngaged {
                    Label(OmniL10n.tr("settings.power.awakeEngagedChip"), systemImage: "cup.and.saucer.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                }
                Spacer()
            }

            settingsCard(title: OmniL10n.tr("settings.battery.section.detailsAndAwake"), hintKey: "settings.hint.powerFlowSection") {
                HStack {
                    Text(OmniL10n.tr("label.lowBatteryThreshold"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                    .frame(minWidth: 96, idealWidth: 140, maxWidth: 156)
                    Text("\(scene.lowBatteryRedThresholdPercent)%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                settingsHint("settings.hint.lowBatteryThreshold")
                Divider()
                HStack {
                    Text(OmniL10n.tr("label.fullRingThreshold"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                    .frame(minWidth: 96, idealWidth: 140, maxWidth: 156)
                    Text("\(scene.fullRingThresholdPercent)%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                settingsHint("settings.hint.fullRingThreshold")
                Divider()
                HStack {
                    Text(OmniL10n.tr("settings.battery.label.awakeFailsafe"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                    .frame(minWidth: 96, idealWidth: 140, maxWidth: 156)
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
                Divider()
                labeledToggle("settings.awake.toggle.completionReminder", hintKey: "settings.awake.hint.completionReminder", isOn: Binding(
                    get: { scene.awakeCompletionReminderEnabled },
                    set: { viewModel.onUpdateAwakeCompletionReminder($0) }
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
                labeledToggle("settings.battery.toggle.chargeTargetReminder", hintKey: "settings.battery.hint.chargeTargetReminder", isOn: Binding(
                    get: { scene.chargeTargetReminderEnabled },
                    set: { viewModel.onUpdateChargeTargetReminder($0, scene.chargeTargetPercent) }
                ))
                if scene.chargeTargetReminderEnabled {
                    HStack {
                        Text(OmniL10n.tr("settings.battery.label.chargeTargetPercent"))
                            .font(.system(size: 12))
                        Spacer()
                        OmniPrecisionSlider(
                            value: Binding(
                                get: { Double(scene.chargeTargetPercent) },
                                set: { viewModel.onUpdateChargeTargetReminder(true, Int($0.rounded())) }
                            ),
                            in: 70...95,
                            step: 5,
                            accentColor: brandAccent
                        )
                        .frame(minWidth: 96, idealWidth: 140, maxWidth: 156)
                        Text("\(scene.chargeTargetPercent)%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 38, alignment: .trailing)
                    }
                }
                Divider()
                if !scene.isInternalBatteryPresent {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "desktopcomputer")
                            .foregroundStyle(.secondary)
                        Text(OmniL10n.tr("settings.battery.chargeLimit.noInternalBattery"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if !scene.privilegedHelperStatus.isReadyForXPC {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(.secondary)
                        Text(OmniL10n.tr("settings.battery.chargeLimit.requiresHelper"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if scene.privilegedHelperStatus == .requiresApproval {
                            Button(OmniL10n.tr("settings.powerHelper.btn.openLoginItems")) {
                                viewModel.onOpenLoginItemsSettings()
                            }
                            .controlSize(.small)
                            .fixedSize()
                        } else {
                            Button(OmniL10n.tr("settings.powerHelper.btn.register")) {
                                viewModel.onRegisterPrivilegedHelper()
                            }
                            .controlSize(.small)
                            .fixedSize()
                        }
                    }
                } else {
                    labeledToggle("settings.battery.toggle.hardwareChargeLimit", hintKey: "settings.battery.hint.hardwareChargeLimit", isOn: Binding(
                        get: { scene.hardwareChargeLimitEnabled },
                        set: { viewModel.onUpdateHardwareChargeLimit($0, scene.hardwareChargeLimitPercent) }
                    ))
                    if scene.hardwareChargeLimitEnabled {
                        HStack {
                            Text(OmniL10n.tr("settings.battery.label.hardwareChargeLimitPercent"))
                                .font(.system(size: 12))
                            Spacer()
                            OmniPrecisionSlider(
                                value: Binding(
                                    get: { Double(scene.hardwareChargeLimitPercent) },
                                    set: { viewModel.onUpdateHardwareChargeLimit(true, Int($0.rounded())) }
                                ),
                                in: 50...95,
                                step: 5,
                                accentColor: brandAccent
                            )
                            .frame(minWidth: 96, idealWidth: 140, maxWidth: 156)
                            Text("\(scene.hardwareChargeLimitPercent)%")
                                .font(.caption.monospacedDigit())
                                .frame(width: 38, alignment: .trailing)
                        }
                        labeledToggle("settings.battery.toggle.temporaryFullCharge", hintKey: "settings.battery.hint.temporaryFullCharge", isOn: Binding(
                            get: { scene.isTemporaryFullChargeActive },
                            set: { viewModel.onToggleFullCharge($0) }
                        ))
                        HStack(spacing: 6) {
                            let st = scene.hardwareChargeLimitStatus
                            let statusKey = st.supported
                                ? (st.chargingInhibited ? "settings.battery.chargeLimit.statusInhibited" : "settings.battery.chargeLimit.statusCharging")
                                : "settings.battery.chargeLimit.statusUnknown"
                            Image(systemName: st.chargingInhibited ? "pause.circle.fill" : "bolt.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(st.chargingInhibited ? Color.orange : brandAccent)
                            Text(OmniL10n.tr(statusKey))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let backendKey = st.backendKey, !backendKey.isEmpty {
                                Text("SMC \(backendKey)")
                                    .font(.system(size: 9.5, weight: .semibold).monospaced())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.08))
                                    .clipShape(Capsule())
                            }
                            Spacer()
                        }
                    }
                }
            }

            // 合并后的全应用唯一特权电源守护进程卡片
            privilegedHelperSettingsCard
        }
    }

    // MARK: 4. 外设、显示与网络（3 段式分段：音频与蓝牙 / 外接显示器 / 网络与代理）
    var hardwareAndNetworkSettingsPane: some View {
        let wifiAuth = scene.wifiScanState.locationAuthorization
        let wifiGranted = wifiAuth.isUsableForWiFiScan
        let btAuth = scene.bluetoothAuthorization
        let btGranted = btAuth.isGranted

        return VStack(alignment: .leading, spacing: 14) {
            OmniSegmentedControl(
                selection: $viewModel.selectedHardwareSegment,
                options: OmniSettingsHardwareNetworkSegment.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr($0.l10nKey))
                },
                theme: scene.accentTheme
            )

            switch viewModel.selectedHardwareSegment {
            case .audioBluetooth:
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
                bluetoothAndAudioSettingsCards

            case .displays:
                externalDisplaysSettingsCard

            case .network:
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
                networkSettingsCard
            }
        }
    }

    @ViewBuilder
    private var bluetoothAndAudioSettingsCards: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                labeledToggle("settings.bt.toggle.lowBatteryAlert", hintKey: "settings.bt.hint.lowBatteryAlert", isOn: Binding(
                    get: { scene.peripheralLowBatteryAlertEnabled },
                    set: { viewModel.onUpdatePeripheralLowBatteryAlert($0, scene.peripheralLowBatteryThresholdPercent) }
                ))
                if scene.peripheralLowBatteryAlertEnabled {
                    HStack {
                        Text(OmniL10n.tr("settings.bt.label.lowBatteryThreshold"))
                            .font(.system(size: 12))
                        Spacer()
                        OmniPrecisionSlider(
                            value: Binding(
                                get: { Double(scene.peripheralLowBatteryThresholdPercent) },
                                set: { viewModel.onUpdatePeripheralLowBatteryAlert(true, Int($0.rounded())) }
                            ),
                            in: 10...35,
                            step: 5,
                            accentColor: brandAccent
                        )
                        .frame(minWidth: 96, idealWidth: 140, maxWidth: 156)
                        Text("\(scene.peripheralLowBatteryThresholdPercent)%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 38, alignment: .trailing)
                    }
                }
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
                labeledToggle("settings.audio.toggle.nowPlayingBar", hintKey: "settings.audio.hint.nowPlayingBar", isOn: Binding(
                    get: { scene.showsNowPlayingMediaBar },
                    set: { viewModel.onUpdateShowsNowPlayingMediaBar($0) }
                ))
                if scene.showsNowPlayingMediaBar {
                    labeledToggle("settings.audio.toggle.readTrackInfo", hintKey: "settings.audio.hint.readTrackInfo", isOn: Binding(
                        get: { scene.readsRunningMediaTrackInfo },
                        set: { viewModel.onUpdateReadsRunningMediaTrackInfo($0) }
                    ))
                }
                labeledToggle("settings.audio.toggle.nowPlayingCapsule", hintKey: "capsule.hint.nowPlaying", isOn: Binding(
                    get: { scene.isCapsuleEnabled(.nowPlaying) },
                    set: { viewModel.onUpdateCapsuleEnabled(.nowPlaying, $0) }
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
        }
    }

    @ViewBuilder
    private var externalDisplaysSettingsCard: some View {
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
    }

    @ViewBuilder
    private var networkSettingsCard: some View {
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
#endif
