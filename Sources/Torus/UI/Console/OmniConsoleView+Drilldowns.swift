import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// MARK: - 控制台二级钻取页面与快捷定制页
extension OmniConsoleView {
    // MARK: 二级钻取页面 1：电池详情页
    var batteryDetailsDrilldownView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Label(OmniL10n.tr("console.drill.battery.title"), systemImage: "battery.100.bolt")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                if scene.isInternalBatteryPresent {
                    detailKVRow(OmniL10n.tr("console.drill.battery.currentLevel"), "\(Int((scene.batteryLevel * 100).rounded()))%")
                }
                let powerStateStr = scene.isPluggedIn
                    ? ((scene.isInternalBatteryPresent && scene.isCharging) ? OmniL10n.tr("console.drill.battery.stateCharging") : OmniL10n.tr("console.drill.battery.statePlugged"))
                    : OmniL10n.tr("console.drill.battery.stateDischarging")
                detailKVRow(OmniL10n.tr("console.drill.battery.powerState"), powerStateStr)
                if scene.isInternalBatteryPresent, let remaining = formattedBatteryRemaining {
                    detailKVRow(OmniL10n.tr("console.drill.battery.remaining"), remaining)
                }
                if scene.isInternalBatteryPresent, let temperature = scene.batteryTemperatureCelsius {
                    detailKVRow(
                        OmniL10n.tr("console.drill.battery.temperature"),
                        String(format: "%.1f °C", temperature)
                    )
                }
                if scene.isInternalBatteryPresent, let health = scene.batteryHealthPercent {
                    detailKVRow(OmniL10n.tr("console.drill.battery.maxCapacity"), "\(health)%")
                }
                if scene.isInternalBatteryPresent, let condition = scene.batteryCondition, !condition.isEmpty {
                    detailKVRow(OmniL10n.tr("console.drill.battery.condition"), localizedBatteryCondition(condition))
                }
                if scene.isInternalBatteryPresent, let cycles = scene.cycleCount {
                    detailKVRow(OmniL10n.tr("console.drill.battery.cycleCount"), OmniL10n.trFormat("console.drill.battery.cyclesFormat", cycles))
                }
                if let rating = scene.adapterRatingWatts, rating > 0 {
                    detailKVRow(OmniL10n.tr("console.drill.battery.adapterWattsRating"), "\(rating) W")
                }
                if scene.isInternalBatteryPresent, let voltage = scene.batteryVoltageVolts {
                    detailKVRow(OmniL10n.tr("console.drill.battery.voltage"), String(format: "%.2f V", voltage))
                }
                if scene.isInternalBatteryPresent, let amperage = scene.batteryAmperageMilliamps {
                    detailKVRow(OmniL10n.tr("console.drill.battery.amperage"), String(format: "%+d mA", amperage))
                }
                if let flow = scene.powerFlow {
                    detailKVRow(OmniL10n.tr("console.drill.battery.adapterWatts"), String(format: "%.2f W", flow.adapterInputWatts))
                    if scene.isInternalBatteryPresent {
                        detailKVRow(OmniL10n.tr("console.drill.battery.batteryWatts"), String(format: "%+.2f W", flow.batteryChargeWatts))
                        if scene.isPluggedIn && flow.batteryChargeWatts < -0.2 {
                            detailKVRow(OmniL10n.tr("console.drill.battery.supplementWatts"), String(format: "%.2f W", abs(flow.batteryChargeWatts)))
                        }
                    }
                    detailKVRow(OmniL10n.tr("console.drill.battery.systemWatts"), String(format: "%.2f W", flow.systemLoadWatts))
                    if let bl = flow.backlightWatts, bl >= 0.05 {
                        detailKVRow(OmniL10n.tr("console.drill.battery.backlightWatts"), String(format: "%.2f W", bl))
                    }
                    if let usb = flow.usbExternalOutputWatts {
                        detailKVRow(OmniL10n.tr("console.drill.battery.usbOutputWatts"), String(format: "%.2f W", usb))
                    }
                    ForEach(flow.usbPorts) { port in
                        let title = port.name ?? OmniL10n.trFormat("console.drill.battery.usbPort", port.channel)
                        detailKVRow(title, String(format: "%.2f W", port.watts))
                    }
                }
                let lowPowerStr = scene.isLowPowerModeEnabled
                    ? OmniL10n.tr("console.drill.battery.stateEnabled")
                    : OmniL10n.tr("console.drill.battery.stateDisabled")
                detailKVRow(OmniL10n.tr("console.drill.battery.lowPowerMode"), lowPowerStr)
                detailKVRow(OmniL10n.tr("console.drill.battery.uptime"), formattedSystemUptime)
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(OmniL10n.tr("console.drill.battery.powerHelperControls"), systemImage: "bolt.shield.fill")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Text(OmniL10n.tr("powerHelper.status." + scene.privilegedHelperStatus.rawValue))
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((scene.privilegedHelperStatus == .enabled ? brandAccent : Color.secondary).opacity(0.14))
                        .foregroundStyle(scene.privilegedHelperStatus == .enabled ? brandAccent : Color.secondary)
                        .clipShape(Capsule())
                }
                Divider()
                Toggle(OmniL10n.tr("console.drill.battery.lowPowerMode"), isOn: Binding(
                    get: { scene.isLowPowerModeEnabled },
                    set: { viewModel.onToggleLowPowerMode($0) }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                Toggle(OmniL10n.tr("console.drill.battery.highPowerMode"), isOn: Binding(
                    get: { scene.isHighPowerModeEnabled },
                    set: { viewModel.onToggleHighPowerMode($0) }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                .disabled(!scene.highPowerModeSupported)
                if !scene.highPowerModeSupported {
                    Text(OmniL10n.tr("console.drill.battery.highPowerUnsupported"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Toggle(OmniL10n.tr("console.drill.battery.clamshellMode"), isOn: Binding(
                    get: { scene.isClamshellSleepDisabled },
                    set: { viewModel.onToggleClamshellDisableSleep($0) }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                Text(OmniL10n.tr("console.drill.battery.clamshellSafetyHint"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if scene.isInternalBatteryPresent && scene.hardwareChargeLimitEnabled && scene.privilegedHelperStatus.isReadyForXPC {
                    Divider()
                    HStack(spacing: 6) {
                        Text(OmniL10n.trFormat("console.drill.battery.hardwareChargeLimitBadge", scene.hardwareChargeLimitPercent))
                            .font(.system(size: 11, weight: .semibold))
                        Spacer()
                        Text(OmniL10n.tr(scene.hardwareChargeLimitStatus.chargingInhibited
                            ? "settings.battery.chargeLimit.statusInhibited"
                            : "settings.battery.chargeLimit.statusCharging"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(scene.hardwareChargeLimitStatus.chargingInhibited ? Color.orange : brandAccent)
                    }
                    Toggle(OmniL10n.tr("settings.battery.toggle.temporaryFullCharge"), isOn: Binding(
                        get: { scene.isTemporaryFullChargeActive },
                        set: { viewModel.onToggleFullCharge($0) }
                    ))
                    .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            if scene.showsHighEnergyAppsInBatteryDetails {
                let energyApps = scene.systemVitals.topEnergyApps.isEmpty ? scene.highEnergyApps : scene.systemVitals.topEnergyApps
                let visibleLimit = scene.expandsHighEnergyAppsList ? 10 : 5
                let visibleApps = Array(energyApps.prefix(visibleLimit))
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Label(OmniL10n.tr("console.drill.battery.topEnergyTitle"), systemImage: "flame.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.orange)
                        Spacer()
                        Text(OmniL10n.tr("console.drill.battery.topEnergyWindow"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if visibleApps.isEmpty {
                        Text(OmniL10n.tr("console.drill.battery.topEnergyEmpty"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(visibleApps) { app in
                            let metricLabel: String = app.gpuScore > 0.5
                                ? String(format: "%.1f%% CPU · %.0f GPU", app.cpuPercent, app.gpuScore)
                                : String(format: "%.1f%% CPU", app.cpuPercent)
                            Button {
                                #if canImport(AppKit)
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("\(app.name) (\(metricLabel))", forType: .string)
                                #endif
                                viewModel.showToast(OmniL10n.trFormat("toast.copied", app.name))
                            } label: {
                                HStack(spacing: 7) {
                                    #if canImport(AppKit)
                                    if let appIcon = OmniRunningAppIconCache.icon(forPID: app.pid, fallbackName: app.name) {
                                        Image(nsImage: appIcon)
                                            .resizable()
                                            .frame(width: 16, height: 16)
                                            .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                                    } else {
                                        Image(systemName: "app.fill")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .frame(width: 16, height: 16)
                                    }
                                    #else
                                    Image(systemName: "app.fill")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 16, height: 16)
                                    #endif
                                    Text(app.name)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(metricLabel)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        if energyApps.count > 5 {
                            Button {
                                viewModel.onToggleHighEnergyAppsExpanded(!scene.expandsHighEnergyAppsList)
                            } label: {
                                HStack {
                                    Spacer()
                                    Text(
                                        scene.expandsHighEnergyAppsList
                                            ? OmniL10n.tr("console.drill.battery.topEnergyCollapse")
                                            : OmniL10n.trFormat("console.drill.battery.topEnergyExpand", min(10, energyApps.count))
                                    )
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(brandAccent)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 2)
                        }
                    }
                }
                .padding(12)
                .omniGlassCard(cornerRadius: 12)
            }

            HStack {
                Button(OmniL10n.tr("console.drill.battery.btn.openSystem")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Battery-Settings.extension")
                }
                .controlSize(.small)
                Spacer()
                Button(OmniL10n.tr("console.drill.battery.btn.openAppearance")) {
                    viewModel.navigateToSettings(channel: .powerAndAwake)
                    viewModel.onOpenSettingsWindow(.powerAndAwake)
                }
                .controlSize(.small)
            }
        }
        .onAppear {
            viewModel.onRefreshBatteryDetails()
        }
    }

    // MARK: 二级钻取页面 2：Wi-Fi 网络列表与深度链路详情页
    var wifiDetailsDrilldownView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Toggle(OmniL10n.tr("console.drill.wifi.powerToggle"), isOn: Binding(
                        get: { scene.wifiPowerOn },
                        set: { newValue in
                            if !newValue && OmniWiFiPowerPolicy.requiresConfirmation(
                                networkAssociated: scene.wifiLinkState.isNetworkAssociated,
                                confirmationEnabled: scene.confirmsWiFiPowerOff
                            ) {
                                showingWiFiPowerOffConfirmation = true
                            } else {
                                viewModel.onToggleWiFiPower(newValue)
                            }
                        }
                    ))
                    .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityLabel(OmniL10n.tr("console.drill.wifi.powerToggle"))
                    .accessibilityValue(scene.wifiPowerOn ? "1" : "0")
                    if scene.wifiScanState.isScanning {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button(OmniL10n.tr("console.drill.wifi.btn.rescan")) {
                        viewModel.onScanWiFiNetworks()
                    }
                    .disabled(scene.wifiScanState.isScanning)
                    .controlSize(.small)
                    .fixedSize()
                }
                Text(OmniL10n.tr("console.drill.wifi.state." + scene.wifiLinkState.rawValue))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .omniGlassCard(cornerRadius: 12)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(OmniL10n.tr("console.drill.wifi.linkTitle"), systemImage: "wifi.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button(viewModel.showsWiFiLinkAdvanced ? OmniL10n.tr("console.drill.wifi.btn.collapse") : OmniL10n.tr("console.drill.wifi.btn.expand")) {
                        viewModel.showsWiFiLinkAdvanced.toggle()
                    }
                    .controlSize(.mini)
                }
                if viewModel.showsWiFiLinkAdvanced {
                    Divider()
                    let d = scene.linkDetails
                    if wifiNamesAuthorized {
                        detailKVRow(OmniL10n.tr("console.drill.wifi.ssid"), d.ssid ?? OmniL10n.tr("console.drill.wifi.notConnected"))
                    }
                    if let bssid = d.bssid { detailKVRow(OmniL10n.tr("console.drill.wifi.bssid"), bssid) }
                    if let band = d.band, let ch = d.channel {
                        detailKVRow(OmniL10n.tr("console.drill.wifi.channel"), "\(band) · Channel \(ch) (\(d.channelWidth ?? "—"))")
                    }
                    if let phy = d.phyMode { detailKVRow(OmniL10n.tr("console.drill.wifi.phy"), phy) }
                    if let rate = d.transmitRateMbps { detailKVRow(OmniL10n.tr("console.drill.wifi.rate"), String(format: "%.0f Mbps", rate)) }
                    if let rssi = d.rssi {
                        detailKVRow(OmniL10n.tr("console.drill.wifi.rssiNoise"), "\(rssi) dBm / \(d.noise.map { "\($0) dBm" } ?? "—")")
                        if let noise = d.noise {
                            detailKVRow(OmniL10n.tr("console.drill.wifi.snr"), "\(rssi - noise) dB")
                        }
                    }
                    if let sec = d.security { detailKVRow(OmniL10n.tr("console.drill.wifi.security"), sec) }
                    if let cc = d.countryCode, !cc.isEmpty {
                        detailKVRow(OmniL10n.tr("console.drill.wifi.countryCode"), cc)
                    }
                    detailKVRow(OmniL10n.tr("console.drill.wifi.ipv4"), d.ipv4Addresses.first ?? (scene.localIPAddress ?? "—"))
                    if let ipv6 = d.ipv6Addresses.first {
                        detailKVRow(OmniL10n.tr("console.drill.wifi.ipv6"), ipv6)
                    }
                    if let router = d.router { detailKVRow(OmniL10n.tr("console.drill.wifi.router"), router) }
                    if !d.dnsServers.isEmpty { detailKVRow(OmniL10n.tr("console.drill.wifi.dns"), d.dnsServers.joined(separator: ", ")) }
                    if let mac = d.hardwareMAC { detailKVRow(OmniL10n.tr("console.drill.wifi.mac"), mac) }
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            networkDiagnosticsCard(routerHost: scene.linkDetails.router)

            if wifiNamesAuthorized {
                let visibleNetworks = OmniWiFiAuthorizedListFilter.visibleNetworks(scene.wifiNetworks)
                VStack(alignment: .leading, spacing: 8) {
                    Text(OmniL10n.trFormat("console.drill.wifi.availableCount", visibleNetworks.count))
                        .font(.system(size: 12, weight: .bold))

                    wifiScanStatusView

                    let sections = OmniWiFiNetworkPartitioner.partition(
                        networks: visibleNetworks,
                        knownSSIDs: scene.wifiKnownSSIDs,
                        linkState: scene.wifiLinkState
                    )
                    if !sections.personalHotspot.isEmpty {
                        wifiNetworkSection(
                            title: OmniL10n.tr("console.drill.wifi.section.hotspot"),
                            rows: sections.personalHotspot
                        )
                    }
                    if !sections.known.isEmpty {
                        wifiNetworkSection(
                            title: OmniL10n.tr("console.drill.wifi.section.known"),
                            rows: sections.known
                        )
                    }
                    if !sections.other.isEmpty {
                        wifiNetworkSection(
                            title: OmniL10n.tr("console.drill.wifi.section.other"),
                            rows: sections.other
                        )
                    }

                    HStack(spacing: 10) {
                        Button(OmniL10n.tr("console.drill.wifi.btn.wifiSettings")) {
                            viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.wifi-settings-extension")
                        }
                        .controlSize(.small)
                        Button(OmniL10n.tr("console.drill.wifi.btn.sharingSettings")) {
                            viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Sharing-Settings.extension")
                        }
                        .controlSize(.small)
                    }
                    .padding(.top, 2)
                }
                .padding(12)
                .omniGlassCard(cornerRadius: 12)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(OmniL10n.tr("onboarding.wifi.namesHidden"))
                        .font(.system(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(OmniL10n.tr("onboarding.permission.wifi.desc"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(OmniL10n.tr("onboarding.btn.grant")) {
                        viewModel.onRequestWiFiLocationPermission()
                    }
                    .controlSize(.small)
                    Button(OmniL10n.tr("console.drill.wifi.scan.btn.locationSettings")) {
                        viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
                    }
                    .controlSize(.small)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .omniGlassCard(cornerRadius: 12)
            }
        }
        .onAppear {
            if scene.wifiScanState.status == .idle {
                viewModel.onScanWiFiNetworks()
            }
        }
    }

    private func wifiNetworkSection(title: String, rows: [OmniWiFiNetworkItem]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            ForEach(rows) { net in
                wifiNetworkRow(net)
            }
        }
    }

    private func wifiNetworkRow(_ net: OmniWiFiNetworkItem) -> some View {
        let action = OmniWiFiNetworkRowPresentation.action(for: net)
        let isConnected = net.isConnected
        let isConnecting = (viewModel.connectingWiFiSSID == net.ssid)
        let isPromptingPassword = (viewModel.passwordPromptWiFiSSID == net.ssid)
        let marker = Color.omniWiFiConnectedMarker(dark: colorScheme == .dark)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    switch action {
                    case .connect:
                        if !isPromptingPassword {
                            wifiPasswordInput = ""
                        }
                        viewModel.onConnectWiFi(net, nil)
                    case .openSettings:
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.wifi-settings-extension")
                    case .disconnect:
                        break
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isConnected
                              ? "checkmark.circle.fill"
                              : (net.isNameRedacted ? "eye.slash" : "wifi"))
                            .foregroundStyle(isConnected ? marker : Color.secondary)
                            .frame(width: 16)
                            .accessibilityHidden(true)
                        if net.isNameRedacted {
                            Text(OmniL10n.tr("console.drill.wifi.nameHidden"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .italic()
                                .lineLimit(1)
                        } else {
                            Text(net.ssid)
                                .font(.system(size: 12, weight: isConnected ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        Spacer()
                        if isConnecting {
                            ProgressView()
                                .controlSize(.mini)
                        }
                        if OmniWiFiNetworkRowPresentation.showsPersonalHotspotSymbol(
                            for: net,
                            linkState: scene.wifiLinkState
                        ) {
                            Image(systemName: "personalhotspot")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(marker)
                                .accessibilityHidden(true)
                        }
                        if let b = net.band {
                            Text(b)
                                .font(.system(size: 9))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.08))
                                .clipShape(Capsule())
                        }
                        if net.isSecure {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        Text("\(net.rssi) dBm")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isConnected || viewModel.connectingWiFiSSID != nil)

                if isConnected {
                    Button(OmniL10n.tr("console.drill.wifi.btn.disconnect")) {
                        viewModel.onDisconnectWiFi()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.07))
                    .clipShape(Capsule())
                    .disabled(viewModel.connectingWiFiSSID != nil)
                }
            }
            .accessibilityLabel(wifiRowAccessibilityLabel(net))

            if isPromptingPassword {
                VStack(alignment: .leading, spacing: 6) {
                    OmniGlassControlGroup(spacing: 6) {
                        HStack(spacing: 6) {
                            SecureField(OmniL10n.tr("console.drill.wifi.passwordPlaceholder"), text: $wifiPasswordInput)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11.5))
                                .onSubmit {
                                    guard !wifiPasswordInput.isEmpty, viewModel.connectingWiFiSSID == nil else { return }
                                    viewModel.onConnectWiFi(net, wifiPasswordInput)
                                }

                            Button(OmniL10n.tr("console.drill.wifi.btn.join")) {
                                viewModel.onConnectWiFi(net, wifiPasswordInput)
                            }
                            .controlSize(.small)
                            .omniGlassActionButton(prominent: true, tint: brandAccent)
                            .disabled(wifiPasswordInput.isEmpty || viewModel.connectingWiFiSSID != nil)

                            Button(OmniL10n.tr("console.drill.wifi.btn.cancel")) {
                                wifiPasswordInput = ""
                                viewModel.passwordPromptWiFiSSID = nil
                            }
                            .controlSize(.small)
                            .omniGlassActionButton(prominent: false)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(OmniL10n.tr("console.drill.wifi.passwordHint"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.wifi-settings-extension")
                        } label: {
                            Text(OmniL10n.tr("console.drill.wifi.btn.wifiSettings"))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(brandAccent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .background(Color.primary.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .onChange(of: viewModel.passwordPromptWiFiSSID) { _, newValue in
            if newValue == nil {
                wifiPasswordInput = ""
            }
        }
    }

    private func wifiRowAccessibilityLabel(_ net: OmniWiFiNetworkItem) -> String {
        if net.isConnected {
            return OmniL10n.tr("console.drill.wifi.row.connected")
        }
        if net.isNameRedacted {
            let hint = OmniL10n.tr("console.drill.wifi.row.openSettingsHint")
            return OmniL10n.tr("console.drill.wifi.row.nameHidden") + ", " + hint
        }
        return net.ssid + ", " + OmniL10n.tr("console.drill.wifi.row.connectHint")
    }

    @ViewBuilder
    private var wifiScanStatusView: some View {
        let state = scene.wifiScanState
        switch state.status {
        case .idle:
            Text(OmniL10n.tr("console.drill.wifi.scanHint"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .scanning:
            Text(OmniL10n.tr("console.drill.wifi.scan.scanning"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .success:
            EmptyView()
        case .empty:
            Text(OmniL10n.tr("console.drill.wifi.scan.empty"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .locationRequired:
            wifiLocationGuidance(
                text: OmniL10n.trFormat("console.drill.wifi.scan.locationRequired", state.rawScanCount),
                showGrantButton: true
            )
        case .locationDenied:
            wifiLocationGuidance(
                text: OmniL10n.tr("console.drill.wifi.scan.locationDenied"),
                showGrantButton: false
            )
        case .locationDisabled:
            wifiLocationGuidance(
                text: OmniL10n.tr("console.drill.wifi.scan.locationDisabled"),
                showGrantButton: false
            )
        case .powerOff:
            Text(OmniL10n.tr("console.drill.wifi.scan.powerOff"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .noInterface:
            Text(OmniL10n.tr("console.drill.wifi.scan.noInterface"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .failed:
            Text(OmniL10n.trFormat("console.drill.wifi.scan.failed", state.failureMessage ?? "Unknown error"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func wifiLocationGuidance(text: String, showGrantButton: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                if showGrantButton {
                    Button(OmniL10n.tr("console.drill.wifi.scan.btn.grant")) {
                        viewModel.onRequestWiFiLocationPermission()
                    }
                    .controlSize(.small)
                }
                Button(OmniL10n.tr("console.drill.wifi.scan.btn.locationSettings")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
                }
                .controlSize(.small)
            }
            Text(OmniL10n.tr("console.drill.wifi.scan.hint.afterGrant"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 二级钻取页面 3：以太网详情页
    var ethernetDetailsDrilldownView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Label(OmniL10n.tr("console.drill.eth.title"), systemImage: "network")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                let d = scene.linkDetails
                detailKVRow(OmniL10n.tr("console.drill.eth.interface"), scene.activeInterfaceName)
                detailKVRow(OmniL10n.tr("console.drill.wifi.ipv4"), d.ipv4Addresses.first ?? (scene.localIPAddress ?? "—"))
                if let router = d.router { detailKVRow(OmniL10n.tr("console.drill.wifi.router"), router) }
                if !d.dnsServers.isEmpty { detailKVRow(OmniL10n.tr("console.drill.wifi.dns"), d.dnsServers.joined(separator: ", ")) }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            networkDiagnosticsCard(routerHost: scene.linkDetails.router)

            HStack(spacing: 10) {
                Button(OmniL10n.tr("console.drill.eth.btn.networkSettings")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Network-Settings.extension")
                }
                .controlSize(.small)
                Button(OmniL10n.tr("console.drill.wifi.btn.sharingSettings")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Sharing-Settings.extension")
                }
                .controlSize(.small)
                Spacer()
            }
        }
    }

    private func networkDiagnosticsCard(routerHost: String?) -> some View {
        let diag = viewModel.networkDiagnosticResult
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(OmniL10n.tr("console.drill.netDiag.title"), systemImage: "stethoscope")
                    .font(.system(size: 12.5, weight: .bold))
                Spacer()
                if viewModel.isRunningNetworkLatencyTest || viewModel.isFetchingPublicIP || viewModel.isFlushingDNSCache {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            HStack(spacing: 6) {
                Button(OmniL10n.tr("console.drill.netDiag.btn.latency")) {
                    viewModel.onRunNetworkLatencyDiagnostic()
                }
                .controlSize(.mini)
                .disabled(viewModel.isRunningNetworkLatencyTest)

                Button(OmniL10n.tr("console.drill.netDiag.btn.publicIP")) {
                    viewModel.onFetchPublicIPDiagnostic()
                }
                .controlSize(.mini)
                .disabled(viewModel.isFetchingPublicIP)

                Button(OmniL10n.tr("console.drill.netDiag.btn.flushDNS")) {
                    viewModel.onFlushDNSCacheDiagnostic()
                }
                .controlSize(.mini)
                .disabled(viewModel.isFlushingDNSCache)
            }

            if diag.gatewayLatencyMs != nil || diag.publicDNSLatencyMs != nil || diag.publicIP != nil || diag.dnsFlushed != nil || diag.lastError != nil {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    if let gw = diag.gatewayLatencyMs {
                        detailKVRow(
                            "\(OmniL10n.tr("console.drill.netDiag.gateway")) (\(diag.gatewayHost ?? routerHost ?? "GW"))",
                            String(format: "%.1f ms", gw)
                        )
                    }
                    if let dns = diag.publicDNSLatencyMs {
                        detailKVRow(OmniL10n.tr("console.drill.netDiag.publicDNS"), String(format: "%.1f ms", dns))
                    }
                    if let ip = diag.publicIP {
                        detailKVRow(
                            OmniL10n.tr("console.drill.netDiag.publicIPValue"),
                            diag.publicIPLocation.map { "\(ip) (\($0))" } ?? ip
                        )
                    }
                    if let flushed = diag.dnsFlushed {
                        detailKVRow(
                            OmniL10n.tr("console.drill.netDiag.dnsStatus"),
                            OmniL10n.tr(flushed ? "console.drill.netDiag.dnsOK" : "console.drill.netDiag.dnsFailed")
                        )
                    }
                    if let err = diag.lastError {
                        Text(err)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text(OmniL10n.tr("console.drill.netDiag.onDemandHint"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 12)
    }

    // MARK: 二级钻取页面 4：声音输出、麦克风输入与显示亮度控制详情页
    var audioDetailsDrilldownView: some View {
        let effectiveVolume = localDraggingVolume ?? (scene.isMuted ? 0.0 : scene.masterVolume)
        let volAccent = audioAccentColor
        let effectiveInVol = localDraggingInputVolume ?? (scene.isInputMuted ? 0.0 : scene.inputVolume)
        let micAccent: Color = scene.isInputMuted ? .red : .orange
        let outputs = organizedOutputDevices
        let inputs = organizedInputDevices

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Button {
                        viewModel.onToggleMute()
                    } label: {
                        Image(systemName: scene.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .foregroundStyle(volAccent)
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    Label(OmniL10n.tr("console.drill.audio.outputSection"), systemImage: "speaker.wave.2")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Text(scene.isMuted ? OmniL10n.tr("console.audio.muted") : "\(Int((effectiveVolume * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(scene.isMuted ? .red : .primary)
                }
                Divider()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { effectiveVolume },
                        set: { newVal in
                            localDraggingVolume = newVal
                            viewModel.onVolumeChanged(newVal)
                        }
                    ),
                    in: 0.0...1.0,
                    accentColor: volAccent,
                    scrollStepPercent: scene.scrollWheelStepPercent,
                    invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                    onEditingChanged: { editing in
                        if !editing { localDraggingVolume = nil }
                    }
                )
                if !outputs.isEmpty {
                    Divider()
                    outputDevicesListView(alwaysExpandAll: true)
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Button {
                        viewModel.onToggleInputMute()
                    } label: {
                        Image(systemName: scene.isInputMuted ? "mic.slash.fill" : "mic.fill")
                            .foregroundStyle(micAccent)
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    Label(OmniL10n.tr("console.drill.audio.inputSection"), systemImage: "mic")
                        .font(.system(size: 13, weight: .bold))
                    if scene.isMicrophoneInUse && !scene.isInputMuted {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 5, height: 5)
                            Text(OmniL10n.tr("console.mic.inUseBadge"))
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16))
                        .foregroundStyle(Color.orange)
                        .clipShape(Capsule())
                    }
                    Spacer()
                    Text(scene.isInputMuted ? OmniL10n.tr("console.mic.muted") : "\(Int((effectiveInVol * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(scene.isInputMuted ? .red : .primary)
                }
                Divider()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { effectiveInVol },
                        set: { newVal in
                            localDraggingInputVolume = newVal
                            viewModel.onInputVolumeChanged(newVal)
                        }
                    ),
                    in: 0.0...1.0,
                    accentColor: micAccent,
                    scrollStepPercent: scene.scrollWheelStepPercent,
                    invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                    onEditingChanged: { editing in
                        if !editing { localDraggingInputVolume = nil }
                    }
                )
                Divider()
                if inputs.isEmpty {
                    Text(OmniL10n.tr("console.drill.audio.noInputDevices"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(inputs) { inDev in
                        Button {
                            viewModel.onSelectInputDevice(inDev.id)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: inDev.isCurrent ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(inDev.isCurrent ? brandAccent : Color.secondary)
                                Text(inDev.name)
                                    .font(.system(size: 12, weight: inDev.isCurrent ? .semibold : .regular))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer()
                                if inDev.isCurrent {
                                    Text(OmniL10n.tr("console.audio.inUse"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(brandAccent)
                                        .fixedSize()
                                }
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            if showsBuiltinDisplayBrightnessRow || !visibleExternalDisplays.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label(OmniL10n.tr("console.drill.audio.displaySection"), systemImage: "display")
                        .font(.system(size: 13, weight: .bold))
                    Divider()
                    if showsBuiltinDisplayBrightnessRow {
                        builtinDisplayBrightnessRow
                    }
                    if !visibleExternalDisplays.isEmpty {
                        ddcDisplaysList
                    }
                }
                .padding(12)
                .omniGlassCard(cornerRadius: 12)
            }

            HStack {
                Button(OmniL10n.tr("btn.soundSettings")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Sound-Settings.extension")
                }
                .controlSize(.small)
                Spacer()
                Button(OmniL10n.tr("console.drill.audio.btn.openHardwareSettings")) {
                    viewModel.navigateToSettings(
                        channel: .hardwareAndNetwork,
                        segmentID: OmniSettingsHardwareNetworkSegment.audioBluetooth.rawValue
                    )
                    viewModel.onOpenSettingsWindow(.hardwareAndNetwork)
                }
                .controlSize(.small)
            }
        }
    }

    // MARK: 二级钻取页面 4B：正在播放曲目详情与控制页
    var nowPlayingDetailsDrilldownView: some View {
        OmniNowPlayingDrilldownCard(viewModel: viewModel)
    }

    // MARK: 二级钻取页面 5：键盘输入法切换列表页
    var inputSourceDrilldownView: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Label(OmniL10n.tr("console.drill.input.title"), systemImage: "keyboard")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                ForEach(scene.inputSources) { src in
                    Button {
                        viewModel.onSelectInputSource(src.id)
                    } label: {
                        HStack(spacing: 10) {
                            Text(src.shortLabel)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .frame(width: 24, height: 19)
                                .background(src.isCurrent ? brandAccent : Color.primary.opacity(0.12))
                                .foregroundStyle(src.isCurrent ? brandContrast : Color.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            Text(src.localizedName)
                                .font(.system(size: 13, weight: src.isCurrent ? .semibold : .regular))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer()
                            if src.isCurrent {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(brandAccent)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Label(OmniL10n.tr("console.drill.input.autoSwitchTitle"), systemImage: "app.badge.checkmark")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { scene.autoSwitchInputSourceEnabled },
                            set: { viewModel.onUpdateAutoSwitchInputSourceEnabled($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }

                if let recentApp = viewModel.lastActiveExternalApp,
                   let activeSource = scene.inputSources.first(where: \.isCurrent) {
                    Button {
                        let rule = OmniAppInputSourceRule(
                            bundleIdentifier: recentApp.bundleID,
                            appName: recentApp.name,
                            inputSourceID: activeSource.id,
                            inputSourceName: activeSource.localizedName,
                            isEnabled: true
                        )
                        if !scene.autoSwitchInputSourceEnabled {
                            viewModel.onUpdateAutoSwitchInputSourceEnabled(true)
                        }
                        viewModel.onUpsertAppInputSourceRule(rule)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.caption)
                                .foregroundStyle(brandAccent)
                            Text(
                                OmniL10n.trFormat(
                                    "console.drill.input.bindRecentApp",
                                    recentApp.name,
                                    activeSource.localizedName
                                )
                            )
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(brandAccent.opacity(colorScheme == .dark ? 0.14 : 0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                if scene.appInputSourceRules.isEmpty {
                    Text(OmniL10n.tr("console.drill.input.autoSwitchEmpty"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Divider()
                    ForEach(scene.appInputSourceRules) { rule in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(rule.appName)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Text("\(rule.bundleIdentifier) -> \(rule.inputSourceName)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Toggle(
                                "",
                                isOn: Binding(
                                    get: { rule.isEnabled },
                                    set: { viewModel.onToggleAppInputSourceRule(rule.id, $0) }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            Button {
                                viewModel.onRemoveAppInputSourceRule(rule.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("console.drill.input.deleteRule"))
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)

            HStack {
                Button(OmniL10n.tr("btn.keyboardSettings")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: false)
                Spacer()
            }
        }
    }

    private func detailKVRow(_ key: String, _ value: String) -> some View {
        OmniDetailKVRow(key: key, value: value, accent: brandAccent) {
            #if canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            #endif
            viewModel.showToast(OmniL10n.trFormat("toast.copied", value))
        }
    }

    @ViewBuilder
    private var liquidGlassQuickSliderRow: some View {
        let profile = OmniLiquidGlassProfile.resolve(
            backdropStyle: scene.panelBackdropStyle,
            intensity: scene.liquidGlassIntensity,
            isClassicTheme: scene.visualTheme == .classic,
            reduceTransparency: false
        )
        let percent = Int((profile.effectiveIntensity * 100).rounded())
        let tierTitle = OmniL10n.tr("settings.panel.liquidGlass.tier." + profile.tier.rawValue)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(OmniL10n.tr("settings.panel.liquidGlass.title"))
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("\(tierTitle) · \(percent)%")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(brandAccent.opacity(colorScheme == .dark ? 0.20 : 0.12))
                    .foregroundStyle(brandAccent)
                    .clipShape(Capsule())
            }
            OmniPrecisionSlider(
                value: Binding(
                    get: { profile.effectiveIntensity },
                    set: { viewModel.onUpdateLiquidGlassIntensity($0) }
                ),
                in: 0.0...OmniLiquidGlassProfile.maxGlassTransparency,
                step: 0.01,
                accentColor: brandAccent
            )
        }
    }

    // MARK: 面板内快捷槽位与外观定制页
    var quickCustomizeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(OmniL10n.tr("console.quick.title"), systemImage: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button(OmniL10n.tr("console.quick.btn.openSettings")) {
                        viewModel.navigateToSettings(
                            channel: .menuBarAndIcons,
                            segmentID: OmniSettingsMenuBarSegment.primaryIcon.rawValue
                        )
                        viewModel.onOpenSettingsWindow(.menuBarAndIcons)
                    }
                    .omniGlassActionButton(prominent: true, tint: brandAccent)
                    .controlSize(.small)
                }

                Divider()
                Text(OmniL10n.tr("settings.section.primaryIconStyle"))
                    .font(.caption.weight(.semibold))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.primaryIconStyle },
                        set: { viewModel.onUpdatePrimaryIconStyle($0) }
                    ),
                    options: OmniPrimaryIconStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("primaryIconStyle.\($0.rawValue).title"))
                    },
                    theme: scene.accentTheme
                )

                Divider()
                Text(OmniL10n.tr("settings.general.section.visualTheme"))
                    .font(.caption.weight(.semibold))
                OmniVisualThemePickerView(
                    selectedTheme: scene.visualTheme,
                    accentTheme: scene.accentTheme,
                    compact: true
                ) { nextTheme in
                    viewModel.onUpdateVisualTheme(nextTheme)
                }

                if scene.visualTheme == .classic {
                    Divider()
                    Text(OmniL10n.tr("settings.general.section.accentTheme"))
                        .font(.caption.weight(.semibold))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], spacing: 6) {
                        ForEach(OmniAccentTheme.allCases) { theme in
                            let selected = (scene.accentTheme == theme)
                            let swatch = OmniDesign.accent(for: theme, colorScheme: colorScheme)
                            Button {
                                viewModel.onUpdateAccentTheme(theme)
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(swatch)
                                        .frame(width: 8, height: 8)
                                    Text(OmniL10n.tr("accentTheme." + theme.rawValue))
                                        .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(selected ? swatch.opacity(0.18) : Color.primary.opacity(0.05))
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(selected ? swatch.opacity(0.55) : Color.clear, lineWidth: 0.9)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Divider()
                liquidGlassQuickSliderRow

                Divider()
                Text(OmniL10n.tr("settings.panel.section.sizePreset"))
                    .font(.caption.weight(.semibold))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.panelSizePreset },
                        set: { viewModel.onUpdatePanelSizePreset($0) }
                    ),
                    options: OmniPanelSizePreset.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("panelSize." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )

                Divider()
                Text(OmniL10n.tr("console.quick.centerSlot"))
                    .font(.caption.weight(.semibold))
                Picker("", selection: Binding(
                    get: { scene.slotMapping.centerFocal },
                    set: { newVal in
                        var next = scene.slotMapping
                        next.centerFocal = newVal
                        viewModel.onSlotMappingChanged(next)
                    }
                )) {
                    Text(OmniL10n.tr("label.center.adaptive")).tag(OmniSlotMapping.CenterFocalMetric.adaptiveNetworkOrAudioGlyph)
                    Text(OmniL10n.tr("label.center.inputSource")).tag(OmniSlotMapping.CenterFocalMetric.inputSource)
                    Text(OmniL10n.tr("label.center.battery")).tag(OmniSlotMapping.CenterFocalMetric.batteryPercentage)
                    Text(OmniL10n.tr("label.center.download")).tag(OmniSlotMapping.CenterFocalMetric.liveDownloadThroughput)
                    Text(OmniL10n.tr("label.center.watts")).tag(OmniSlotMapping.CenterFocalMetric.liveSystemWatts)
                }
                .labelsHidden()

                Divider()
                Text(OmniL10n.tr("console.quick.volumeStyle"))
                    .font(.caption.weight(.semibold))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.volumeIndicatorStyle },
                        set: { viewModel.onUpdateVolumeIndicatorStyle($0) }
                    ),
                    options: OmniVolumeIndicatorStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("volStyle." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )

                Divider()
                HStack(spacing: 8) {
                    Text(OmniL10n.tr("console.quick.dockBackground"))
                        .font(.caption.weight(.semibold))
                    Spacer(minLength: 4)
                    Picker("", selection: Binding(
                        get: { scene.dockBackgroundStyle },
                        set: { viewModel.onUpdateDockBackgroundStyle($0) }
                    )) {
                        ForEach(OmniDockBackgroundStyle.allCases, id: \.self) { style in
                            Text(OmniL10n.tr("dockBg." + style.rawValue)).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                Divider()
                Text(OmniL10n.tr("settings.section.language"))
                    .font(.caption.weight(.semibold))
                Picker("", selection: Binding(
                    get: { OmniL10n.overrideLanguage ?? "system" },
                    set: { selected in
                        let lang = selected == "system" ? nil : selected
                        viewModel.onSelectLanguage(lang)
                    }
                )) {
                    Text(OmniL10n.tr("lang.system")).tag("system")
                    Text(OmniL10n.tr("lang.zhHans")).tag("zh-Hans")
                    Text(OmniL10n.tr("lang.zhHant")).tag("zh-Hant")
                    Text(OmniL10n.tr("lang.en")).tag("en")
                    Text(OmniL10n.tr("lang.ja")).tag("ja")
                    Text(OmniL10n.tr("lang.ko")).tag("ko")
                }
                .pickerStyle(.menu)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .omniGlassCard(cornerRadius: 12)

            HStack(spacing: 8) {
                Button {
                    viewModel.onOpenIconGuideWindow()
                } label: {
                    Label(OmniL10n.tr("console.quick.btn.openGuide"), systemImage: "book")
                }
                .controlSize(.small)
                Spacer()
                Button {
                    viewModel.onOpenSettingsWindow(nil)
                } label: {
                    Label(OmniL10n.tr("console.quick.btn.openFullSettings"), systemImage: "gearshape")
                }
                .controlSize(.small)
            }
            .padding(10)
            .omniGlassCard(cornerRadius: 12)

            OmniPopupSectionOrderEditor(viewModel: viewModel)
        }
    }

    var formattedSystemUptime: String {
        let totalSeconds = max(0, Int(ProcessInfo.processInfo.systemUptime))
        let days = totalSeconds / 86_400
        let hours = (totalSeconds % 86_400) / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        if days > 0 {
            return "\(days)d \(hours)h \(minutes)m"
        } else if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(max(1, minutes))m"
        }
    }

    // MARK: 二级钻取页面 5：设备性能与健康详情页
    var systemVitalsDrilldownView: some View {
        let vitals = scene.systemVitals
        let pressureLabel: String = {
            switch vitals.memoryPressure {
            case .normal: return OmniL10n.tr("console.vitals.pressure.normal")
            case .warning: return OmniL10n.tr("console.vitals.pressure.warning")
            case .critical: return OmniL10n.tr("console.vitals.pressure.critical")
            case .unknown: return OmniL10n.tr("console.vitals.pressure.unknown")
            }
        }()
        return VStack(alignment: .leading, spacing: 12) {
            OmniSegmentedControl(
                selection: $vitalsDrilldownTab,
                options: [
                    .init(value: .hardware, title: OmniL10n.tr("console.drill.vitals.tab.hardware")),
                    .init(value: .startupItems, title: OmniL10n.tr("console.drill.vitals.tab.startupItems"))
                ],
                theme: scene.accentTheme,
                compact: true
            )
            if vitalsDrilldownTab == .startupItems {
                OmniStartupItemsDrilldownView(viewModel: viewModel)
            } else {
            if viewModel.appleIntelligenceStatus.isAvailable || viewModel.hardwareAIDiagnosisText != nil {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Label(OmniL10n.tr("console.drill.vitals.aiTitle"), systemImage: "sparkles")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(brandAccent)
                        Spacer()
                        Button {
                            viewModel.onRunHardwareAIDiagnosis()
                        } label: {
                            HStack(spacing: 4) {
                                if viewModel.isRunningHardwareAIDiagnosis {
                                    ProgressView()
                                        .controlSize(.mini)
                                }
                                Text(OmniL10n.tr(
                                    viewModel.isRunningHardwareAIDiagnosis
                                        ? "console.drill.vitals.aiRunning"
                                        : "console.drill.vitals.aiAction"
                                ))
                            }
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        .disabled(viewModel.isRunningHardwareAIDiagnosis)
                    }
                    if let diagText = viewModel.hardwareAIDiagnosisText, !diagText.isEmpty {
                        Text(diagText)
                            .font(.system(size: 11))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(OmniL10n.tr("console.drill.vitals.aiHint"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(11)
                .omniGlassCard(cornerRadius: 12, tint: brandAccent.opacity(0.08))
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(OmniL10n.tr("console.drill.vitals.cpuSection"), systemImage: "cpu")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    Button(OmniL10n.tr("console.drill.vitals.refresh")) {
                        viewModel.onRefreshSystemVitals()
                    }
                    .controlSize(.mini)
                }
                Divider()
                if let chip = vitals.chipModelName, !chip.isEmpty {
                    detailKVRow(OmniL10n.tr("console.drill.vitals.chipModel"), chip)
                }
                if let ghz = vitals.estimatedCPUFrequencyGHz {
                    detailKVRow(OmniL10n.tr("console.drill.vitals.cpuFreq"), String(format: "%.2f GHz", ghz))
                }
                detailKVRow(OmniL10n.tr("console.drill.vitals.cpuTotal"), String(format: "%.1f%%", vitals.cpuUsagePercent))
                if let maxTemp = vitals.cpuMaxTemperatureCelsius {
                    detailKVRow(OmniL10n.tr("console.drill.vitals.cpuMaxTemp"), String(format: "%.0f°C", maxTemp))
                }
                if vitals.performanceCoreCount > 0 || vitals.efficiencyCoreCount > 0 {
                    HStack(spacing: 8) {
                        if vitals.performanceCoreCount > 0 {
                            vitalsClusterMiniCard(
                                title: OmniL10n.tr("console.drill.vitals.pCores"),
                                coreCount: vitals.performanceCoreCount,
                                usagePercent: vitals.performanceCoreUsagePercent,
                                tint: brandAccent
                            )
                        }
                        if vitals.efficiencyCoreCount > 0 {
                            vitalsClusterMiniCard(
                                title: OmniL10n.tr("console.drill.vitals.eCores"),
                                coreCount: vitals.efficiencyCoreCount,
                                usagePercent: vitals.efficiencyCoreUsagePercent,
                                tint: .cyan
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                detailKVRow(
                    OmniL10n.tr("console.drill.vitals.cpuBreakdown"),
                    String(format: "User %.1f%% / Sys %.1f%%", vitals.cpuUserPercent, vitals.cpuSystemPercent)
                )
                let coresValue: String = {
                    if let summary = vitals.coreCompositionSummary {
                        return "\(vitals.cpuCoreCount) (\(summary))"
                    }
                    return "\(vitals.cpuCoreCount)"
                }()
                detailKVRow(OmniL10n.tr("console.drill.vitals.cores"), coresValue)
                detailKVRow(
                    OmniL10n.tr("console.drill.vitals.loadAvg"),
                    String(format: "%.2f / %.2f / %.2f", vitals.loadAverage1m, vitals.loadAverage5m, vitals.loadAverage15m)
                )
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(vitals.cpuHistory.enumerated()), id: \.offset) { _, val in
                        let h = max(3.0, min(28.0, CGFloat(val / 100.0) * 28.0))
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(val >= 80 ? Color.red : (val >= 50 ? Color.orange : brandAccent))
                            .frame(maxWidth: .infinity)
                            .frame(height: h)
                    }
                }
                .frame(height: 30, alignment: .bottom)
                .padding(.top, 2)
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)
            .id(OmniVitalsFocusSection.cpu)

            VStack(alignment: .leading, spacing: 8) {
                Label(OmniL10n.tr("console.drill.vitals.memSection"), systemImage: "memorychip")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                let effectiveMemUsed = vitals.effectiveMemoryUsedBytes(includingPurgeable: scene.includesPurgeableInUsedMemory)
                let effectiveMemFrac = vitals.effectiveMemoryUsedFraction(includingPurgeable: scene.includesPurgeableInUsedMemory)
                detailKVRow(
                    OmniL10n.tr("console.drill.vitals.memUsed"),
                    "\(OmniSystemVitalsSnapshot.formatByteSize(effectiveMemUsed)) / \(OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryTotalBytes))"
                )
                ProgressView(value: effectiveMemFrac)
                    .tint(vitals.memoryPressure == .critical ? .red : (vitals.memoryPressure == .warning ? .orange : .green))
                OmniMiniSparklineBars(values: vitals.memoryHistory, maxScale: 100, tint: vitals.memoryPressure == .critical ? .red : brandAccent)
                detailKVRow(OmniL10n.tr("console.drill.vitals.memApp"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryAppBytes))
                detailKVRow(OmniL10n.tr("console.drill.vitals.memWired"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryWiredBytes))
                detailKVRow(OmniL10n.tr("console.drill.vitals.memCompressed"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryCompressedBytes))
                detailKVRow(OmniL10n.tr("console.drill.vitals.memCached"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryCachedBytes))
                let purgeableText = scene.includesPurgeableInUsedMemory
                    ? "\(OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryPurgeableBytes)) · \(OmniL10n.tr("console.drill.vitals.memPurgeableIncluded"))"
                    : OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryPurgeableBytes)
                detailKVRow(OmniL10n.tr("console.drill.vitals.memPurgeable"), purgeableText)
                detailKVRow(
                    OmniL10n.tr("console.drill.vitals.memSwap"),
                    "\(OmniSystemVitalsSnapshot.formatByteSize(vitals.swapUsedBytes)) / \(OmniSystemVitalsSnapshot.formatByteSize(vitals.swapTotalBytes))"
                )
                let pressureText: String = vitals.memoryPressurePercent.map { "\(pressureLabel) · \($0)%" } ?? pressureLabel
                detailKVRow(OmniL10n.tr("console.drill.vitals.memPressure"), pressureText)
                if let pressurePct = vitals.memoryPressurePercent {
                    let fraction = max(0.0, min(1.0, Double(pressurePct) / 100.0))
                    ProgressView(value: fraction)
                        .tint(vitals.memoryPressure == .critical ? .red : (vitals.memoryPressure == .warning ? .orange : brandAccent))
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)
            .id(OmniVitalsFocusSection.memory)

            VStack(alignment: .leading, spacing: 8) {
                Label(OmniL10n.tr("console.drill.vitals.gpuFpsSection"), systemImage: "display")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                if let gpu = vitals.gpuUsagePercent {
                    detailKVRow(OmniL10n.tr("console.drill.vitals.gpuUsage"), String(format: "%.0f%%", gpu))
                    OmniMiniSparklineBars(values: vitals.gpuHistory, maxScale: 100, tint: brandAccent)
                } else {
                    Text(OmniL10n.tr("console.drill.vitals.gpuUnsupported"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Divider()
                if vitals.isDisplayFPSSupported {
                    let fpsStr = vitals.displayFPS.map { String(format: "%.0f FPS", $0) } ?? "--"
                    detailKVRow(OmniL10n.tr("console.drill.vitals.displayFPS"), fpsStr)
                    OmniMiniSparklineBars(
                        values: vitals.fpsHistory,
                        maxScale: max(60.0, vitals.fpsHistory.max() ?? 120.0),
                        tint: brandAccent
                    )
                    Text(OmniL10n.tr("console.drill.vitals.fpsHint"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(OmniL10n.tr("console.drill.vitals.fpsUnsupported"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)
            .id(OmniVitalsFocusSection.gpu)

            VStack(alignment: .leading, spacing: 8) {
                Label(OmniL10n.tr("console.drill.vitals.tempSection"), systemImage: "thermometer.medium")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                if scene.showsTemperatureMonitoring {
                    let hasAnyThermal = vitals.cpuTemperatureCelsius != nil
                        || vitals.gpuTemperatureCelsius != nil
                        || vitals.socTemperatureCelsius != nil
                        || !vitals.fanRPMs.isEmpty
                    if let cpuTemp = vitals.cpuTemperatureCelsius {
                        detailKVRow(OmniL10n.tr("console.drill.vitals.cpuTemp"), String(format: "%.1f °C", cpuTemp))
                    }
                    if let gpuTemp = vitals.gpuTemperatureCelsius {
                        detailKVRow(OmniL10n.tr("console.drill.vitals.gpuTemp"), String(format: "%.1f °C", gpuTemp))
                    }
                    if let socTemp = vitals.socTemperatureCelsius {
                        detailKVRow(OmniL10n.tr("console.drill.vitals.socTemp"), String(format: "%.1f °C", socTemp))
                    }
                    if vitals.temperatureHistory.contains(where: { $0 > 0 }) {
                        OmniMiniSparklineBars(values: vitals.temperatureHistory, maxScale: 100, tint: .orange)
                    }
                    ForEach(Array(vitals.fanRPMs.enumerated()), id: \.offset) { idx, rpm in
                        detailKVRow(
                            OmniL10n.trFormat("console.drill.vitals.fanSpeed", idx + 1),
                            String(format: "%.0f RPM", rpm)
                        )
                    }
                    if !hasAnyThermal {
                        Text(OmniL10n.tr("console.drill.vitals.tempNoSensor"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(OmniL10n.tr("console.drill.vitals.tempDisabled"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Button(OmniL10n.tr("console.drill.vitals.openSettings")) {
                            viewModel.navigateToSettings(channel: .performanceAndSensors)
                            viewModel.onOpenSettingsWindow(.performanceAndSensors)
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: false)
                    }
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)
            .id(OmniVitalsFocusSection.temperature)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Label(OmniL10n.tr("console.drill.vitals.diskSection"), systemImage: "internaldrive")
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                    let ejectableVolumes = OmniVolumeEjector.ejectableVolumes(from: vitals.mountedVolumes)
                    if !ejectableVolumes.isEmpty {
                        Button {
                            viewModel.onEjectAllExternalVolumes()
                        } label: {
                            Label(OmniL10n.tr("console.drill.vitals.ejectAllExternal"), systemImage: "eject.fill")
                                .font(.caption2.weight(.semibold))
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: false)
                    }
                }
                Divider()
                if vitals.mountedVolumes.isEmpty {
                    if vitals.diskTotalBytes > 0 {
                        let usedDisk = vitals.diskTotalBytes >= vitals.diskAvailableBytes
                            ? (vitals.diskTotalBytes - vitals.diskAvailableBytes)
                            : 0
                        detailKVRow(
                            OmniL10n.tr("console.drill.vitals.diskUsage"),
                            "\(OmniSystemVitalsSnapshot.formatByteSize(usedDisk)) / \(OmniSystemVitalsSnapshot.formatByteSize(vitals.diskTotalBytes))"
                        )
                        ProgressView(value: vitals.diskUsedFraction)
                            .tint(vitals.diskUsedFraction >= 0.85 ? .red : brandAccent)
                    } else {
                        detailKVRow(OmniL10n.tr("console.drill.vitals.diskUsage"), "--")
                    }
                } else {
                    ForEach(Array(vitals.mountedVolumes.enumerated()), id: \.element.id) { idx, vol in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: vol.isEjectable ? "externaldrive.fill" : "internaldrive.fill")
                                    .font(.caption2)
                                    .foregroundStyle(vol.isRootVolume ? brandAccent : Color.secondary)
                                Text(vol.name)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                if let bsd = vol.bsdDevice {
                                    Text(bsd)
                                        .font(.system(size: 9).monospaced())
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.primary.opacity(0.06))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                }
                                Spacer()
                                Text("\(OmniSystemVitalsSnapshot.formatByteSize(vol.usedBytes)) / \(OmniSystemVitalsSnapshot.formatByteSize(vol.totalBytes))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                if vol.isEjectable {
                                    let isEjecting = viewModel.ejectingVolumePaths.contains(vol.mountPath)
                                    if isEjecting {
                                        ProgressView()
                                            .controlSize(.mini)
                                            .frame(width: 18, height: 18)
                                    } else {
                                        Button {
                                            viewModel.onEjectVolume(vol.mountPath, vol.name)
                                        } label: {
                                            Image(systemName: "eject.fill")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(brandAccent)
                                                .frame(width: 20, height: 18)
                                                .background(brandAccent.opacity(colorScheme == .dark ? 0.16 : 0.10))
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .help(OmniL10n.tr("console.drill.vitals.ejectVolume"))
                                    }
                                }
                            }
                            ProgressView(value: vol.usedFraction)
                                .tint(vol.usedFraction >= 0.85 ? .red : brandAccent)
                            HStack(spacing: 10) {
                                Text("R \(OmniNetworkThroughput.formatSpeed(vol.readBytesPerSec, style: scene.speedUnitStyle))")
                                Text("W \(OmniNetworkThroughput.formatSpeed(vol.writeBytesPerSec, style: scene.speedUnitStyle))")
                                Spacer()
                                Text(OmniL10n.trFormat("console.drill.vitals.volumeFree", OmniSystemVitalsSnapshot.formatByteSize(vol.availableBytes)))
                            }
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                        if idx + 1 < vitals.mountedVolumes.count {
                            Divider()
                        }
                    }
                }
                detailKVRow(OmniL10n.tr("console.drill.vitals.diskRead"), OmniNetworkThroughput.formatSpeed(vitals.diskReadBytesPerSec, style: scene.speedUnitStyle))
                detailKVRow(OmniL10n.tr("console.drill.vitals.diskWrite"), OmniNetworkThroughput.formatSpeed(vitals.diskWriteBytesPerSec, style: scene.speedUnitStyle))
                OmniMiniSparklineBars(
                    values: zip(vitals.diskReadHistory, vitals.diskWriteHistory).map(+),
                    maxScale: max(1024, zip(vitals.diskReadHistory, vitals.diskWriteHistory).map(+).max() ?? 1024),
                    tint: brandAccent
                )
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)
            .id(OmniVitalsFocusSection.disk)

            OmniTopProcessesCardView(
                cpuProcesses: vitals.topCPUProcesses,
                memoryProcesses: vitals.topMemoryProcesses,
                gpuProcesses: vitals.topGPUProcesses,
                networkProcesses: vitals.topNetworkProcesses,
                lastSampleAt: vitals.lastProcessSampleAt,
                theme: scene.accentTheme,
                onRefreshNow: { viewModel.onForceRefreshProcesses() },
                onTerminateProcess: { pids, name in
                    viewModel.onTerminateProcess(pids, name, true)
                },
                onOpenActivityMonitor: { viewModel.onOpenActivityMonitor() }
            )
            .id(OmniVitalsFocusSection.processes)

            OmniSystemMaintenanceAndCleanupCardView(
                viewModel: viewModel,
                brandAccent: brandAccent
            )
            }
        }
        .onAppear {
            viewModel.onRefreshMaintenanceState()
        }
    }

    private func localizedBatteryCondition(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "good", "normal":
            return OmniL10n.tr("console.drill.battery.condition.good")
        case "fair":
            return OmniL10n.tr("console.drill.battery.condition.fair")
        case "poor", "check battery", "replace soon", "replace now", "service battery":
            return OmniL10n.tr("console.drill.battery.condition.poor")
        default:
            return raw
        }
    }

    @ViewBuilder
    private func vitalsClusterMiniCard(
        title: String,
        coreCount: Int,
        usagePercent: Double?,
        tint: Color
    ) -> some View {
        let clampedFraction = max(0.0, min(1.0, (usagePercent ?? 0.0) / 100.0))
        let pctText = usagePercent.map { String(format: "%.0f%%", $0) } ?? "--"
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(OmniL10n.trFormat("console.drill.vitals.coreCountBadge", coreCount))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(pctText)
                .font(.system(size: 15, weight: .bold).monospacedDigit())
                .foregroundStyle(.primary)
            ProgressView(value: clampedFraction)
                .tint(tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
        )
    }
}

@MainActor
private struct OmniSystemMaintenanceAndCleanupCardView: View {
    @ObservedObject var viewModel: OmniConsoleViewModel
    let brandAccent: Color

    @State private var selectedCleanupPaths: Set<String> = []
    @State private var confirmEmptyTrash = false
    @State private var confirmQuitAll = false
    @State private var isDropTargeted = false

    var body: some View {
        let entries = viewModel.storageCleanupEntries
        let selectedEntries = entries.filter { selectedCleanupPaths.contains($0.id) }
        let selectedTotalBytes = selectedEntries.reduce(UInt64(0)) { $0 &+ $1.byteSize }

        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Label(OmniL10n.tr("maintenance.section.title"), systemImage: "wrench.and.screwdriver.fill")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button {
                    viewModel.onScanStorageCleanup()
                } label: {
                    if viewModel.isScanningStorageCleanup {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Text(OmniL10n.tr("maintenance.storage.scanButton"))
                            .font(.caption2.weight(.semibold))
                    }
                }
                .controlSize(.mini)
                .disabled(viewModel.isScanningStorageCleanup)
            }

            Divider()

            // 系统开关维护快捷操作网格
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                maintenanceToggleButton(
                    title: OmniL10n.tr("maintenance.action.stageManager"),
                    symbol: "squares.leading.rectangle",
                    isActive: viewModel.maintenanceState.isStageManagerEnabled
                ) {
                    viewModel.onToggleStageManager()
                }
                maintenanceToggleButton(
                    title: OmniL10n.tr("maintenance.action.hiddenFiles"),
                    symbol: "eye",
                    isActive: viewModel.maintenanceState.showsHiddenFiles
                ) {
                    viewModel.onToggleHiddenFiles()
                }
                maintenanceToggleButton(
                    title: OmniL10n.tr("maintenance.action.dockAutoHide"),
                    symbol: "dock.rectangle",
                    isActive: viewModel.maintenanceState.isDockAutoHideEnabled
                ) {
                    viewModel.onToggleDockAutoHide()
                }
                maintenanceToggleButton(
                    title: OmniL10n.tr("maintenance.action.colorPicker"),
                    symbol: "eyedropper",
                    isActive: false
                ) {
                    viewModel.onPickScreenColor()
                }
            }

            HStack(spacing: 6) {
                if confirmEmptyTrash {
                    Button(OmniL10n.tr("maintenance.action.emptyTrashConfirm")) {
                        confirmEmptyTrash = false
                        viewModel.onEmptyTrash()
                    }
                    .omniGlassActionButton(prominent: true, tint: .red, placement: .listRow)
                    .controlSize(.mini)
                    Button(OmniL10n.tr("console.bt.powerOffConfirm.btn.cancel")) {
                        confirmEmptyTrash = false
                    }
                    .controlSize(.mini)
                } else {
                    Button {
                        confirmEmptyTrash = true
                    } label: {
                        Label(
                            OmniL10n.trFormat(
                                "maintenance.action.emptyTrashWithSize",
                                OmniSystemVitalsSnapshot.formatByteSize(viewModel.maintenanceState.trashByteSize)
                            ),
                            systemImage: "trash"
                        )
                        .font(.caption2.weight(.semibold))
                    }
                    .controlSize(.mini)
                    .omniGlassActionButton(prominent: false)
                }

                Spacer(minLength: 4)

                if confirmQuitAll {
                    Button(OmniL10n.tr("maintenance.action.quitAllConfirm")) {
                        confirmQuitAll = false
                        viewModel.onQuitAllApps()
                    }
                    .omniGlassActionButton(prominent: true, tint: .orange, placement: .listRow)
                    .controlSize(.mini)
                    Button(OmniL10n.tr("console.bt.powerOffConfirm.btn.cancel")) {
                        confirmQuitAll = false
                    }
                    .controlSize(.mini)
                } else {
                    Button {
                        confirmQuitAll = true
                    } label: {
                        Label(OmniL10n.tr("maintenance.action.quitAllApps"), systemImage: "xmark.rectangle.portrait")
                            .font(.caption2.weight(.semibold))
                    }
                    .controlSize(.mini)
                    .omniGlassActionButton(prominent: false)
                }
            }

            Divider()

            // 应用隔离属性 (com.apple.quarantine) 检查与修复
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(OmniL10n.tr("maintenance.quarantine.title"))
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button(OmniL10n.tr("maintenance.quarantine.chooseApp")) {
                        viewModel.onBrowseQuarantineApp()
                    }
                    .controlSize(.mini)
                }
                if let inspection = viewModel.quarantinedInspection {
                    HStack(spacing: 6) {
                        Image(systemName: inspection.hasQuarantineAttribute ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                            .foregroundStyle(inspection.hasQuarantineAttribute ? .orange : .green)
                            .font(.caption)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(inspection.appName)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            if inspection.hasQuarantineAttribute {
                                Text(
                                    OmniL10n.trFormat(
                                        "maintenance.quarantine.detected",
                                        inspection.agentName ?? "macOS Gatekeeper"
                                    )
                                )
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            } else {
                                Text(OmniL10n.tr("maintenance.quarantine.clean"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if inspection.hasQuarantineAttribute {
                            Button(OmniL10n.tr("maintenance.quarantine.repairButton")) {
                                viewModel.onRepairQuarantine(URL(fileURLWithPath: inspection.targetPath))
                            }
                            .omniGlassActionButton(prominent: true, tint: .orange, placement: .listRow)
                            .controlSize(.mini)
                        }
                    }
                    .padding(7)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Text(OmniL10n.tr("maintenance.quarantine.dropHint"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    isDropTargeted ? brandAccent : Color.primary.opacity(0.15),
                                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                                )
                        )
                }
            }
            .onDrop(of: ["public.file-url"], isTargeted: $isDropTargeted) { providers in
                guard let first = providers.first else { return false }
                first.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
                    if let data = item as? Data,
                       let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            viewModel.onInspectQuarantineURL(url)
                        }
                    }
                }
                return true
            }

            // 开发缓存与下载大文件扫描结果列表
            if !entries.isEmpty {
                Divider()
                HStack(spacing: 6) {
                    Text(OmniL10n.trFormat("maintenance.storage.foundCount", entries.count))
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button(
                        selectedCleanupPaths.count == entries.count
                            ? OmniL10n.tr("maintenance.storage.deselectAll")
                            : OmniL10n.tr("maintenance.storage.selectAll")
                    ) {
                        if selectedCleanupPaths.count == entries.count {
                            selectedCleanupPaths.removeAll()
                        } else {
                            selectedCleanupPaths = Set(entries.map(\.id))
                        }
                    }
                    .controlSize(.mini)
                }

                VStack(spacing: 4) {
                    ForEach(entries.prefix(15)) { entry in
                        let checked = selectedCleanupPaths.contains(entry.id)
                        Button {
                            if checked {
                                selectedCleanupPaths.remove(entry.id)
                            } else {
                                selectedCleanupPaths.insert(entry.id)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                    .font(.caption)
                                    .foregroundStyle(checked ? brandAccent : .secondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.name)
                                        .font(.caption2.weight(.medium))
                                        .lineLimit(1)
                                    Text(OmniL10n.tr("maintenance.storage.cat." + entry.category.rawValue))
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(OmniSystemVitalsSnapshot.formatByteSize(entry.byteSize))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(checked ? 0.07 : 0.03), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !selectedEntries.isEmpty {
                    Button {
                        let targets = selectedEntries
                        selectedCleanupPaths.removeAll()
                        viewModel.onTrashStorageCleanupEntries(targets)
                    } label: {
                        Text(
                            OmniL10n.trFormat(
                                "maintenance.storage.trashSelected",
                                selectedEntries.count,
                                OmniSystemVitalsSnapshot.formatByteSize(selectedTotalBytes)
                            )
                        )
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    }
                    .omniGlassActionButton(prominent: true, tint: .red)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 12)
    }

    @ViewBuilder
    private func maintenanceToggleButton(
        title: String,
        symbol: String,
        isActive: Bool,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isActive ? brandAccent : .secondary)
                Text(title)
                    .font(.caption2.weight(isActive ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 2)
                if isActive {
                    Circle()
                        .fill(brandAccent)
                        .frame(width: 5, height: 5)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background((isActive ? brandAccent.opacity(0.14) : Color.primary.opacity(0.05)), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isActive ? brandAccent.opacity(0.35) : Color.primary.opacity(0.08), lineWidth: 0.7)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private struct OmniDetailKVRow: View {
    let key: String
    let value: String
    let accent: Color
    let onCopy: @MainActor () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 6) {
                Text(key)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.primary)
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 9))
                    .foregroundStyle(accent)
                    .opacity(isHovered ? 0.9 : 0.0)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(isHovered ? accent.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(OmniL10n.tr("console.drill.tapToCopy"))
    }
}

@MainActor
private struct OmniMiniSparklineBars: View {
    let values: [Double]
    let maxScale: Double
    let tint: Color

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, val in
                let ratio = maxScale > 0 ? max(0.0, min(1.0, val / maxScale)) : 0
                let barH = max(2.5, CGFloat(ratio) * 20.0)
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(tint.opacity(ratio >= 0.8 ? 0.95 : 0.72))
                    .frame(maxWidth: .infinity)
                    .frame(height: barH)
            }
        }
        .frame(height: 22, alignment: .bottom)
        .padding(.top, 2)
    }
}

@MainActor
private struct OmniTopProcessesCardView: View {
    enum Mode: String, CaseIterable {
        case cpu
        case memory
        case gpu
        case network
    }

    let cpuProcesses: [OmniTopProcessItem]
    let memoryProcesses: [OmniTopProcessItem]
    let gpuProcesses: [OmniTopProcessItem]
    let networkProcesses: [OmniTopProcessItem]
    let lastSampleAt: Date?
    let theme: OmniAccentTheme
    let onRefreshNow: @MainActor () -> Void
    let onTerminateProcess: @MainActor ([Int32], String) -> Void
    let onOpenActivityMonitor: @MainActor () -> Void

    @State private var mode: Mode = .cpu
    @State private var armedProcessID: String? = nil
    @State private var nowTick: Date = Date()
    @Environment(\.colorScheme) private var colorScheme
    private let tickTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    private var activeList: [OmniTopProcessItem] {
        switch mode {
        case .cpu: return cpuProcesses
        case .memory: return memoryProcesses
        case .gpu: return gpuProcesses
        case .network: return networkProcesses
        }
    }

    private var remainingRefreshSeconds: Int {
        guard let lastSampleAt else { return 0 }
        let elapsed = nowTick.timeIntervalSince(lastSampleAt)
        return max(0, Int(ceil(4.0 - elapsed)))
    }

    @Environment(\.omniVisualTheme) private var visualTheme

    var body: some View {
        let accent = OmniDesign.accent(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label(OmniL10n.tr("console.drill.vitals.processesSection"), systemImage: "flame.fill")
                    .font(.system(size: 13, weight: .bold))
                Spacer(minLength: 4)
                if remainingRefreshSeconds > 0 {
                    Text("\(remainingRefreshSeconds)s")
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                OmniGlassControlGroup(spacing: 5) {
                    HStack(spacing: 5) {
                        Button {
                            armedProcessID = nil
                            onRefreshNow()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption2.weight(.semibold))
                        }
                        .omniGlassActionButton(prominent: false)
                        .controlSize(.mini)
                        .help(OmniL10n.tr("console.drill.vitals.refresh"))

                        Button {
                            onOpenActivityMonitor()
                        } label: {
                            Image(systemName: "waveform.path.ecg")
                                .font(.caption2.weight(.semibold))
                        }
                        .omniGlassActionButton(prominent: false)
                        .controlSize(.mini)
                        .help(OmniL10n.tr("console.drill.vitals.openActivityMonitor"))
                    }
                }
            }

            OmniSegmentedControl(
                selection: $mode,
                options: [
                    OmniSegmentedControl.Option(value: .cpu, title: OmniL10n.tr("console.drill.vitals.processesCPU")),
                    OmniSegmentedControl.Option(value: .memory, title: OmniL10n.tr("console.drill.vitals.processesMemory")),
                    OmniSegmentedControl.Option(value: .gpu, title: OmniL10n.tr("console.drill.vitals.processesGPU")),
                    OmniSegmentedControl.Option(value: .network, title: OmniL10n.tr("console.drill.vitals.processesNetwork"))
                ],
                theme: theme
            )

            Divider()
            if activeList.isEmpty {
                Text(OmniL10n.tr("console.drill.vitals.processesEmpty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(activeList) { item in
                    let isArmed = (armedProcessID == item.id)
                    HStack(spacing: 6) {
                        #if canImport(AppKit)
                        if let appIcon = OmniRunningAppIconCache.icon(forPID: item.primaryPID, fallbackName: item.name) {
                            Image(nsImage: appIcon)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 14, height: 14)
                                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                        } else {
                            Image(systemName: "app.fill")
                                .font(.caption2)
                                .foregroundStyle(accent)
                                .frame(width: 14, height: 14)
                        }
                        #else
                        Image(systemName: "app.fill")
                            .font(.caption2)
                            .foregroundStyle(accent)
                            .frame(width: 14, height: 14)
                        #endif
                        Text(item.name)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let pid = item.primaryPID {
                            Text("#\(pid)")
                                .font(.system(size: 9.5).monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Text(formattedMetric(for: item))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)

                        if !item.pids.isEmpty {
                            if isArmed {
                                Button(OmniL10n.tr("console.drill.vitals.forceQuitConfirm")) {
                                    armedProcessID = nil
                                    onTerminateProcess(item.pids, item.name)
                                }
                                .omniGlassActionButton(prominent: true, tint: .red, placement: .listRow)
                                .controlSize(.mini)
                                Button {
                                    armedProcessID = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 18, height: 18)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button {
                                    armedProcessID = item.id
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20, height: 20)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .help(OmniL10n.tr("console.drill.vitals.forceQuitArm"))
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 12)
        .onReceive(tickTimer) { date in
            nowTick = date
        }
        .onChange(of: mode) { _, _ in
            armedProcessID = nil
        }
    }

    private func formattedMetric(for item: OmniTopProcessItem) -> String {
        switch mode {
        case .cpu:
            return String(format: "%.1f%%", item.cpuPercent)
        case .memory:
            return OmniSystemVitalsSnapshot.formatByteSize(item.memoryBytes)
        case .gpu:
            return String(format: "%.0f pt", item.gpuScore)
        case .network:
            return "\(OmniNetworkThroughput.formatHumanReadable(item.networkTotalBytesPerSec))/s"
        }
    }
}

#if canImport(AppKit)
@MainActor
private enum OmniRunningAppIconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(forPID pid: Int32?, fallbackName: String) -> NSImage? {
        if let pid, let app = NSRunningApplication(processIdentifier: pid), let img = app.icon {
            let key = "\(pid):\(fallbackName)"
            cache[key] = img
            if cache.count > 64 { cache.removeAll(keepingCapacity: true) }
            return img
        }
        let lower = fallbackName.lowercased()
        let key = "name:\(lower)"
        if let cached = cache[key] {
            return cached
        }
        if let app = NSWorkspace.shared.runningApplications.first(where: {
            ($0.localizedName?.lowercased() == lower) || ($0.executableURL?.lastPathComponent.lowercased() == lower)
        }), let img = app.icon {
            cache[key] = img
            if cache.count > 64 { cache.removeAll(keepingCapacity: true) }
            return img
        }
        return nil
    }
}
#endif

// MARK: - 启动项与后台代理审查视图

private struct OmniStartupItemsDrilldownView: View {
    @ObservedObject var viewModel: OmniConsoleViewModel
    @State private var selectedDomainFilter: OmniStartupItemDomain? = nil
    @State private var filterMode: OmniStartupFilterMode = .all
    @State private var searchText: String = ""
    @State private var pendingTrashID: String?
    @State private var expandedPlistItemID: String?
    @State private var expandedPlistXML: String?

    private var filteredItems: [OmniStartupItem] {
        OmniStartupItemsParser.filterItems(
            viewModel.startupItems,
            query: searchText,
            domain: selectedDomainFilter,
            mode: filterMode
        )
    }

    private var masqueradingCount: Int {
        viewModel.startupItems.filter(\.isMasquerading).count
    }

    private var riskOrUnsignedCount: Int {
        viewModel.startupItems.filter { $0.signatureTrust.isRiskyOrUnverified }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Label(OmniL10n.tr("console.startup.title"), systemImage: "checklist")
                    .font(.system(size: 13, weight: .bold))
                if masqueradingCount > 0 {
                    Text(OmniL10n.trFormat("console.startup.masqueradingBadge", masqueradingCount))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.red.opacity(0.14)))
                }
                if riskOrUnsignedCount > 0 {
                    Text(OmniL10n.trFormat("console.startup.unsignedBadge", riskOrUnsignedCount))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                }
                Spacer()
                Button {
                    viewModel.onRefreshStartupItems()
                } label: {
                    Label(OmniL10n.tr("console.drill.vitals.refresh"), systemImage: "arrow.clockwise")
                }
                .controlSize(.mini)
                .disabled(viewModel.isLoadingStartupItems)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                TextField(OmniL10n.tr("console.startup.searchPlaceholder"), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            HStack(spacing: 5) {
                ForEach(OmniStartupFilterMode.allCases) { mode in
                    modeFilterPill(title: modeLabel(mode), mode: mode)
                }
                Spacer()
                Text(OmniL10n.trFormat("console.startup.totalCount", filteredItems.count))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 5) {
                domainFilterPill(title: OmniL10n.tr("console.startup.filter.all"), domain: nil)
                ForEach(OmniStartupItemDomain.allCases, id: \.self) { domain in
                    domainFilterPill(title: domainLabel(domain), domain: domain)
                }
                Spacer()
            }

            if viewModel.isLoadingStartupItems && viewModel.startupItems.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(OmniL10n.tr("console.startup.loading"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            } else if filteredItems.isEmpty {
                Text(OmniL10n.tr("console.startup.empty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(filteredItems) { item in
                        startupRow(item)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.onOpenStartupBackupsFolder()
                } label: {
                    Label(OmniL10n.tr("console.startup.openBackups"), systemImage: "externaldrive.badge.timemachine")
                        .font(.system(size: 10.5))
                }
                .controlSize(.mini)

                Button {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
                } label: {
                    Label(OmniL10n.tr("console.startup.openLoginItemsSettings"), systemImage: "gearshape")
                        .font(.system(size: 10.5))
                }
                .controlSize(.mini)

                Spacer()
            }

            Text(OmniL10n.tr("console.startup.rootBoundaryHint"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 12)
        .onAppear {
            if viewModel.startupItems.isEmpty {
                viewModel.onRefreshStartupItems()
            }
        }
    }

    private func modeFilterPill(title: String, mode: OmniStartupFilterMode) -> some View {
        let selected = filterMode == mode
        let tint: Color = (mode == .alerts && masqueradingCount > 0) ? .red : .accentColor
        return Button {
            filterMode = mode
        } label: {
            Text(title)
                .font(.system(size: 10, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(selected ? tint.opacity(0.22) : Color.primary.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }

    private func modeLabel(_ mode: OmniStartupFilterMode) -> String {
        switch mode {
        case .all: return OmniL10n.tr("console.startup.mode.all")
        case .running: return OmniL10n.tr("console.startup.mode.running")
        case .alerts: return OmniL10n.tr("console.startup.mode.alerts")
        }
    }

    private func domainFilterPill(title: String, domain: OmniStartupItemDomain?) -> some View {
        let selected = selectedDomainFilter == domain
        return Button {
            selectedDomainFilter = domain
        } label: {
            Text(title)
                .font(.system(size: 10, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }

    private func domainLabel(_ domain: OmniStartupItemDomain) -> String {
        switch domain {
        case .userAgent: return OmniL10n.tr("console.startup.domain.userAgent")
        case .globalAgent: return OmniL10n.tr("console.startup.domain.globalAgent")
        case .systemDaemon: return OmniL10n.tr("console.startup.domain.systemDaemon")
        }
    }

    private func signatureBadge(for item: OmniStartupItem) -> some View {
        let (title, color): (String, Color) = {
            switch item.signatureTrust {
            case .apple:
                return (OmniL10n.tr("console.startup.sig.apple"), .blue)
            case .appStore:
                return (OmniL10n.tr("console.startup.sig.appStore"), .teal)
            case .signedThirdParty:
                let team = item.signingAuthority ?? OmniL10n.tr("console.startup.sig.signed")
                return (team, .green)
            case .untrustedCertificate:
                return (OmniL10n.tr("console.startup.sig.untrusted"), .red)
            case .invalid:
                return (OmniL10n.tr("console.startup.sig.invalid"), .red)
            case .adhocOrUnsigned:
                return (OmniL10n.tr("console.startup.sig.unsigned"), .orange)
            case .unknown:
                return (OmniL10n.tr("console.startup.sig.unknown"), .secondary)
            }
        }()
        return Text(title)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    private func runDotColor(for item: OmniStartupItem) -> Color {
        switch item.runState {
        case .running:
            return .green
        case .loadedIdle:
            return .orange
        case .notLoaded:
            return .secondary
        }
    }

    private func togglePlistInspector(for item: OmniStartupItem) {
        if expandedPlistItemID == item.id {
            expandedPlistItemID = nil
            expandedPlistXML = nil
        } else {
            expandedPlistItemID = item.id
            expandedPlistXML = OmniStartupItemsProvider.loadReadablePlistXML(atPath: item.plistPath)
        }
    }

    private func startupRow(_ item: OmniStartupItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(runDotColor(for: item))
                    .frame(width: 7, height: 7)
                Text(item.label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                signatureBadge(for: item)
                if item.isMasquerading {
                    Text(OmniL10n.tr("console.startup.masqueradingTag"))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.red.opacity(0.15)))
                }
                if item.isExecutableMissing {
                    Text(OmniL10n.tr("console.startup.missingExecutableTag"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                }
                Spacer(minLength: 4)
                if case .running(let pid) = item.runState {
                    Text("PID \(pid)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.green)
                } else if item.runState == .loadedIdle {
                    Text(OmniL10n.tr("console.startup.state.loadedIdle"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.orange)
                } else {
                    Text(domainLabel(item.domain))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                Text(item.executablePath ?? item.plistPath)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let sched = item.scheduleSummary {
                    Text(sched)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
                Spacer(minLength: 4)
                Button {
                    togglePlistInspector(for: item)
                } label: {
                    Image(systemName: expandedPlistItemID == item.id ? "doc.text.fill" : "doc.text")
                        .font(.system(size: 10.5))
                        .foregroundStyle(expandedPlistItemID == item.id ? Color.accentColor : Color.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("console.startup.viewPlist"))

                Button {
                    viewModel.onRevealStartupItemInFinder(item)
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10.5))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("console.startup.revealFinder"))

                if item.domain == .userAgent {
                    Toggle("", isOn: Binding(
                        get: { !item.isDisabled },
                        set: { enabled in
                            viewModel.onToggleStartupItemEnabled(item, enabled)
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)

                    if pendingTrashID == item.id {
                        Button(OmniL10n.tr("console.startup.confirmTrash")) {
                            pendingTrashID = nil
                            viewModel.onMoveStartupItemToTrash(item)
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.red)
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            pendingTrashID = item.id
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("console.startup.moveToTrash"))
                    }
                } else {
                    Text(OmniL10n.tr("console.startup.readOnly"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
            }

            if expandedPlistItemID == item.id {
                plistInspectorBox(for: item)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(item.isMasquerading ? Color.red.opacity(0.06) : Color.primary.opacity(0.04))
        )
    }

    @ViewBuilder
    private func plistInspectorBox(for item: OmniStartupItem) -> some View {
        let xml = expandedPlistXML ?? ""
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.plistPath)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if !xml.isEmpty {
                    Button(OmniL10n.tr("console.startup.plistCopy")) {
                        viewModel.onCopyStartupPlistXML(xml)
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
            }
            if !xml.isEmpty {
                ScrollView {
                    Text(xml)
                        .font(.system(size: 9.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 140)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}

// MARK: - 正在播放曲目详情下钻卡片

private struct OmniNowPlayingDrilldownCard: View {
    @ObservedObject var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSeeking: Bool = false
    @State private var dragPosition: Double = 0
    @State private var localDraggingVolume: Double?

    private var scene: OmniSceneState { viewModel.scene }
    private var track: OmniNowPlayingSnapshot { scene.nowPlaying }
    private var brandAccent: Color {
        OmniDesign.accent(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }

    private var effectiveVolume: Double {
        localDraggingVolume ?? (scene.isMuted ? 0.0 : scene.masterVolume)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !scene.readsRunningMediaTrackInfo {
                disabledOnboardingCard
            } else {
                playerHeaderCard
                playbackProgressAndControlsCard
                if scene.enablesSyncedLyrics {
                    syncedLyricsCard
                }
                quickPreferencesCard
            }
        }
        .onAppear {
            if scene.readsRunningMediaTrackInfo || scene.showsNowPlayingCapsule {
                viewModel.onRefreshNowPlayingNow()
            }
            if scene.enablesSyncedLyrics {
                viewModel.onRefreshSyncedLyrics()
            }
        }
        .onChange(of: track.title) { _, _ in
            if scene.enablesSyncedLyrics {
                viewModel.onRefreshSyncedLyrics()
            }
        }
    }

    private var disabledOnboardingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(brandAccent.opacity(0.14))
                        .frame(width: 48, height: 48)
                    Image(systemName: "music.note.list")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(brandAccent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(OmniL10n.tr("console.drill.nowPlaying.disabledTitle"))
                        .font(.system(size: 13.5, weight: .bold))
                    Text(OmniL10n.tr("console.drill.nowPlaying.disabledDesc"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            OmniGlassControlGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        viewModel.onUpdateReadsRunningMediaTrackInfo(true)
                        viewModel.onRefreshNowPlayingNow()
                    } label: {
                        Label(OmniL10n.tr("console.audio.btn.enableTrackSync"), systemImage: "music.note")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .omniGlassActionButton(prominent: true, tint: brandAccent)

                    Button {
                        viewModel.onUpdateReadsRunningMediaTrackInfo(true)
                        viewModel.onUpdateCapsuleEnabled(.nowPlaying, true)
                        viewModel.onRefreshNowPlayingNow()
                    } label: {
                        Text(OmniL10n.tr("console.drill.nowPlaying.enableWithCapsule"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .omniGlassActionButton(prominent: false, tint: brandAccent)
                }
            }
        }
        .padding(14)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    private var playerHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                artworkView

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(
                            track.playerName.isEmpty
                                ? OmniL10n.tr("console.drill.nowPlaying.noPlayer")
                                : track.playerName
                        )
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(brandAccent.opacity(0.14))
                        .foregroundStyle(brandAccent)
                        .clipShape(Capsule())

                        if track.hasMetadata {
                            Text(
                                track.isPlaying
                                    ? OmniL10n.tr("console.drill.nowPlaying.statePlaying")
                                    : OmniL10n.tr("console.drill.nowPlaying.statePaused")
                            )
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(track.isPlaying ? Color.green : Color.secondary)
                        }

                        Spacer(minLength: 4)

                        Button {
                            viewModel.onRefreshNowPlayingNow()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("console.drill.nowPlaying.refresh"))
                    }

                    Text(
                        track.hasMetadata
                            ? track.title
                            : OmniL10n.tr("console.drill.nowPlaying.idleTitle")
                    )
                    .font(.system(size: 14.5, weight: .bold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                    Text(
                        track.hasMetadata && !track.subtitleText.isEmpty
                            ? track.subtitleText
                            : OmniL10n.tr("console.drill.nowPlaying.idleSubtitle")
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.onOpenActiveMediaPlayer()
                } label: {
                    Label(OmniL10n.tr("console.drill.nowPlaying.openPlayer"), systemImage: "arrow.up.forward.app")
                        .font(.system(size: 11, weight: .medium))
                }
                .omniGlassActionButton(prominent: false, tint: brandAccent)

                Spacer()
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    @ViewBuilder
    private var artworkView: some View {
        let size: CGFloat = 84
        #if canImport(AppKit)
        if let data = track.artworkData, let nsImage = NSImage(data: data) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
        } else if let bundleID = track.sourceBundleID,
                  !bundleID.isEmpty,
                  let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [brandAccent.opacity(0.20), brandAccent.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 56, height: 56)
            }
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
            )
        } else {
            placeholderArtwork(size: size)
        }
        #else
        placeholderArtwork(size: size)
        #endif
    }

    private func placeholderArtwork(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [brandAccent.opacity(0.24), brandAccent.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: track.isVideoPlatform ? "play.tv.fill" : (track.isPlaying ? "waveform" : "music.note"))
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(brandAccent)
        }
        .frame(width: size, height: size)
    }

    private var playbackProgressAndControlsCard: some View {
        let duration = track.durationSeconds ?? 0
        let currentPos = isSeeking ? dragPosition : (track.positionSeconds ?? 0)
        let canSeek = track.hasMetadata && duration > 1.0

        return VStack(alignment: .leading, spacing: 10) {
            if canSeek {
                VStack(spacing: 4) {
                    OmniPrecisionSlider(
                        value: Binding(
                            get: { min(duration, max(0, currentPos)) },
                            set: { newVal in
                                dragPosition = newVal
                            }
                        ),
                        in: 0.0...max(1.0, duration),
                        accentColor: brandAccent,
                        onEditingChanged: { editing in
                            isSeeking = editing
                            if !editing {
                                viewModel.onSeekMediaPosition(dragPosition)
                            }
                        }
                    )

                    HStack {
                        Text(OmniNowPlayingSnapshot.formatTimestamp(currentPos))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(track.formattedDuration)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            } else if track.hasMetadata {
                HStack(spacing: 6) {
                    Circle()
                        .fill(track.isPlaying ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 6, height: 6)
                    Text(OmniL10n.tr("console.drill.nowPlaying.liveAudioSource"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !track.playerName.isEmpty {
                        Text(track.playerName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(brandAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(brandAccent.opacity(0.12), in: Capsule())
                    }
                }
            }

            OmniGlassControlGroup(spacing: 16) {
                HStack(spacing: 16) {
                    Spacer()
                    Button {
                        viewModel.onSendMediaControl(.previous)
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .frame(width: 36, height: 36)
                            .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                            .omniHoverInteractive(isCapsule: true)
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr("console.audio.media.prev"))

                    Button {
                        viewModel.onSendMediaControl(.playPause)
                    } label: {
                        Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(brandAccent)
                            .frame(width: 46, height: 46)
                            .omniGlassCapsule(
                                tint: brandAccent.opacity(colorScheme == .dark ? 0.28 : 0.16),
                                interactive: true,
                                fallbackFillOpacity: 0.16
                            )
                            .omniHoverInteractive(isCapsule: true)
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr("console.audio.media.playPause"))

                    Button {
                        viewModel.onSendMediaControl(.next)
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.primary.opacity(0.88))
                            .frame(width: 36, height: 36)
                            .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                            .omniHoverInteractive(isCapsule: true)
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr("console.audio.media.next"))
                    Spacer()
                }
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    private var quickPreferencesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: scene.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(scene.isMuted ? .red : brandAccent)
                Text(scene.currentOutputDeviceName)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
                Text(scene.isMuted ? OmniL10n.tr("console.audio.muted") : "\(Int((effectiveVolume * 100).rounded()))%")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            OmniPrecisionSlider(
                value: Binding(
                    get: { effectiveVolume },
                    set: { newVal in
                        localDraggingVolume = newVal
                        viewModel.onVolumeChanged(newVal)
                    }
                ),
                in: 0.0...1.0,
                accentColor: brandAccent,
                scrollStepPercent: scene.scrollWheelStepPercent,
                invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                onEditingChanged: { editing in
                    if !editing { localDraggingVolume = nil }
                }
            )

            Divider()

            Toggle(OmniL10n.tr("console.drill.nowPlaying.showMenuBarCapsule"), isOn: Binding(
                get: { scene.showsNowPlayingCapsule },
                set: { enabled in
                    viewModel.onUpdateCapsuleEnabled(.nowPlaying, enabled)
                }
            ))
            .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            .font(.system(size: 12))

            Toggle(OmniL10n.tr("console.drill.nowPlaying.syncTrackToggle"), isOn: Binding(
                get: { scene.readsRunningMediaTrackInfo },
                set: { enabled in
                    viewModel.onUpdateReadsRunningMediaTrackInfo(enabled)
                }
            ))
            .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            .font(.system(size: 12))

            Toggle(OmniL10n.tr("console.drill.nowPlaying.syncedLyricsToggle"), isOn: Binding(
                get: { scene.enablesSyncedLyrics },
                set: { enabled in
                    viewModel.onUpdateEnablesSyncedLyrics(enabled)
                }
            ))
            .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            .font(.system(size: 12))
        }
        .padding(12)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    @ViewBuilder
    private var syncedLyricsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(OmniL10n.tr("console.drill.nowPlaying.syncedLyricsTitle"), systemImage: "text.quote")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if viewModel.isLoadingSyncedLyrics {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            if let doc = viewModel.activeSyncedLyrics, !doc.lines.isEmpty {
                let pos = isSeeking ? dragPosition : (track.positionSeconds ?? 0)
                let activeIdx = doc.activeLineIndex(at: pos) ?? 0
                let startIdx = max(0, activeIdx - 1)
                let endIdx = min(doc.lines.count - 1, activeIdx + 2)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(startIdx...endIdx, id: \.self) { idx in
                        let isCurrent = (idx == activeIdx)
                        Text(doc.lines[idx].text)
                            .font(.system(size: isCurrent ? 12.5 : 11, weight: isCurrent ? .bold : .regular))
                            .foregroundStyle(isCurrent ? brandAccent : Color.secondary)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 2)
            } else if !viewModel.isLoadingSyncedLyrics {
                Text(OmniL10n.tr("console.drill.nowPlaying.syncedLyricsEmpty"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }
}

extension OmniConsoleView {
    // MARK: 二级钻取页面 8：本地只读 JSON 图标插件详情与实时写入工作台
    var pluginDetailsDrilldownView: some View {
        let activeSnap = scene.localPluginSnapshot
        let activeColor: Color = activeSnap?.accentHex
            .flatMap { OmniHexColorParser.parse($0) }
            .map { Color(red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.alpha) }
            ?? brandAccent
        let matchedTemplate = activeSnap.flatMap { snap in
            OmniLocalIconPluginTemplate.builtInTemplates.first { $0.manifest.id == snap.pluginID }
        }

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(activeColor)
                    Text(OmniL10n.tr("console.drill.plugin.title"))
                        .font(.system(size: 13.5, weight: .bold))
                    Spacer()
                    Button(OmniL10n.tr("settings.plugin.btn.reload")) {
                        viewModel.onReloadLocalIconPlugins()
                    }
                    .controlSize(.mini)
                    .omniGlassActionButton(prominent: false)
                }

                Divider()

                if let snap = activeSnap {
                    HStack(spacing: 12) {
                        VStack(spacing: 2) {
                            Text(snap.topLabel)
                                .font(.system(size: 10, weight: .bold).monospaced())
                                .foregroundStyle(.secondary)
                            Text(snap.bottomValue)
                                .font(.system(size: 14, weight: .bold).monospacedDigit())
                                .foregroundStyle(activeColor)
                        }
                        .frame(minWidth: 68)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(activeColor.opacity(0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(activeColor.opacity(0.36), lineWidth: 0.9)
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(snap.pluginName)
                                .font(.system(size: 13, weight: .semibold))
                            if let tip = snap.tooltip, !tip.isEmpty {
                                Text(tip)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            let folder = snap.folderName ?? snap.pluginID
                            Text("~/Library/Application Support/Torus/IconPlugins/\(folder)/data.json")
                                .font(.system(size: 10).monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 0)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(OmniL10n.tr("console.drill.plugin.liveTestTitle"))
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(OmniL10n.tr("console.drill.plugin.liveTestHint"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            TextField(OmniL10n.tr("console.drill.plugin.valuePlaceholder"), text: $draftPluginValue)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                            Button(OmniL10n.tr("console.drill.plugin.writeValueButton")) {
                                let trimmed = draftPluginValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                viewModel.onUpdateActivePluginValue(snap.pluginID, trimmed)
                                draftPluginValue = ""
                            }
                            .controlSize(.small)
                            .omniGlassActionButton(prominent: true, tint: activeColor)
                            .disabled(draftPluginValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(OmniL10n.tr("console.drill.plugin.emptyHint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(OmniL10n.tr("console.drill.plugin.openSettings")) {
                            viewModel.navigateToSettings(
                                channel: .automationAndAI,
                                segmentID: OmniSettingsAutomationAISegment.aiAndPlugins.rawValue
                            )
                            viewModel.onOpenSettingsWindow(.automationAndAI)
                        }
                        .controlSize(.small)
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                    }
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)

            if !viewModel.availableLocalPlugins.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(OmniL10n.tr("console.drill.plugin.installedListTitle"))
                        .font(.system(size: 12, weight: .semibold))

                    ForEach(viewModel.availableLocalPlugins, id: \.pluginID) { item in
                        let isSelected = (activeSnap?.pluginID == item.pluginID)
                        let itemColor = item.accentHex
                            .flatMap { OmniHexColorParser.parse($0) }
                            .map { Color(red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.alpha) }
                            ?? brandAccent

                        Button {
                            viewModel.onSelectPreferredLocalPlugin(item.pluginID)
                        } label: {
                            HStack(spacing: 10) {
                                Text(item.topLabel)
                                    .font(.system(size: 9.5, weight: .bold).monospaced())
                                    .foregroundStyle(itemColor)
                                    .frame(width: 44)
                                    .padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(itemColor.opacity(0.14)))

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.pluginName)
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                        .foregroundStyle(.primary)
                                    Text(item.bottomValue)
                                        .font(.system(size: 10.5).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Text(OmniL10n.tr("settings.plugin.gallery.activeBadge"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(brandAccent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(brandAccent.opacity(0.15)))
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? brandAccent.opacity(0.08) : Color.primary.opacity(0.035))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
            }

            OmniGlassControlGroup(spacing: 8) {
                HStack(spacing: 8) {
                    if let matchedTemplate {
                        Button(OmniL10n.tr("settings.plugin.copyCommand")) {
                            viewModel.onCopyPluginTemplateCommand(matchedTemplate)
                        }
                        .controlSize(.small)
                        .omniGlassActionButton(prominent: false)
                    }
                    Button(OmniL10n.tr("settings.plugin.btn.openFolder")) {
                        viewModel.onOpenLocalPluginFolder()
                    }
                    .controlSize(.small)
                    .omniGlassActionButton(prominent: false)
                    Spacer()
                    Button(OmniL10n.tr("console.drill.plugin.openSettings")) {
                        viewModel.navigateToSettings(
                            channel: .automationAndAI,
                            segmentID: OmniSettingsAutomationAISegment.aiAndPlugins.rawValue
                        )
                        viewModel.onOpenSettingsWindow(.automationAndAI)
                    }
                    .controlSize(.small)
                    .omniGlassActionButton(prominent: false)
                }
            }
        }
    }
}
#endif
