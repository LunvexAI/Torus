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
                    viewModel.onOpenSettingsWindow(.batteryAndPower)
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
        let marker = Color.omniWiFiConnectedMarker(dark: colorScheme == .dark)

        return Button {
            switch action {
            case .openSettings:
                viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.wifi-settings-extension")
            case .none:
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
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isConnected)
        .overlay(alignment: .leading) {
            if isConnected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(marker)
                    .frame(width: 16)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel(wifiRowAccessibilityLabel(net))
    }

    private func wifiRowAccessibilityLabel(_ net: OmniWiFiNetworkItem) -> String {
        if net.isConnected {
            return OmniL10n.tr("console.drill.wifi.row.connected")
        }
        let hint = OmniL10n.tr("console.drill.wifi.row.openSettingsHint")
        if net.isNameRedacted {
            return OmniL10n.tr("console.drill.wifi.row.nameHidden") + ", " + hint
        }
        return net.ssid + ", " + hint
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
                    viewModel.onOpenSettingsWindow(.hardwareAndControls)
                }
                .controlSize(.small)
            }
        }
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

            HStack {
                Button(OmniL10n.tr("btn.keyboardSettings")) {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                }
                .controlSize(.small)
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

    // MARK: 面板内快捷槽位与外观定制页
    var quickCustomizeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(OmniL10n.tr("console.quick.title"), systemImage: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button(OmniL10n.tr("console.quick.btn.openSettings")) {
                        viewModel.onOpenSettingsWindow(nil)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(brandAccent)
                    .controlSize(.small)
                }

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
                        }
                        .buttonStyle(.plain)
                    }
                }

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
                Text(OmniL10n.tr("console.quick.dockBackground"))
                    .font(.caption.weight(.semibold))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.dockBackgroundStyle },
                        set: { viewModel.onUpdateDockBackgroundStyle($0) }
                    ),
                    options: OmniDockBackgroundStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("dockBg." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )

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
                detailKVRow(OmniL10n.tr("console.drill.vitals.cpuTotal"), String(format: "%.1f%%", vitals.cpuUsagePercent))
                detailKVRow(
                    OmniL10n.tr("console.drill.vitals.cpuBreakdown"),
                    String(format: "User %.1f%% / Sys %.1f%%", vitals.cpuUserPercent, vitals.cpuSystemPercent)
                )
                detailKVRow(OmniL10n.tr("console.drill.vitals.cores"), "\(vitals.cpuCoreCount)")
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
                detailKVRow(
                    OmniL10n.tr("console.drill.vitals.memUsed"),
                    "\(OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryUsedBytes)) / \(OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryTotalBytes))"
                )
                ProgressView(value: vitals.memoryUsedFraction)
                    .tint(vitals.memoryPressure == .critical ? .red : (vitals.memoryPressure == .warning ? .orange : .green))
                OmniMiniSparklineBars(values: vitals.memoryHistory, maxScale: 100, tint: vitals.memoryPressure == .critical ? .red : brandAccent)
                detailKVRow(OmniL10n.tr("console.drill.vitals.memApp"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryAppBytes))
                detailKVRow(OmniL10n.tr("console.drill.vitals.memWired"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryWiredBytes))
                detailKVRow(OmniL10n.tr("console.drill.vitals.memCompressed"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryCompressedBytes))
                detailKVRow(OmniL10n.tr("console.drill.vitals.memCached"), OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryCachedBytes))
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
                    Text(OmniL10n.tr("console.drill.vitals.tempDisabled"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .omniGlassCard(cornerRadius: 12)
            .id(OmniVitalsFocusSection.temperature)

            VStack(alignment: .leading, spacing: 8) {
                Label(OmniL10n.tr("console.drill.vitals.diskSection"), systemImage: "internaldrive")
                    .font(.system(size: 13, weight: .bold))
                Divider()
                if vitals.mountedVolumes.isEmpty {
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
                    ForEach(Array(vitals.mountedVolumes.enumerated()), id: \.element.id) { idx, vol in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: vol.isRemovable ? "externaldrive.fill" : "internaldrive.fill")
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
                            }
                            ProgressView(value: vol.usedFraction)
                                .tint(vol.usedFraction >= 0.85 ? .red : brandAccent)
                            HStack(spacing: 10) {
                                Text("R \(OmniNetworkThroughput.formatHumanReadable(vol.readBytesPerSec))/s")
                                Text("W \(OmniNetworkThroughput.formatHumanReadable(vol.writeBytesPerSec))/s")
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
                detailKVRow(OmniL10n.tr("console.drill.vitals.diskRead"), OmniNetworkThroughput.formatHumanReadable(vitals.diskReadBytesPerSec) + "/s")
                detailKVRow(OmniL10n.tr("console.drill.vitals.diskWrite"), OmniNetworkThroughput.formatHumanReadable(vitals.diskWriteBytesPerSec) + "/s")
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

    var body: some View {
        let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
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
                Button {
                    armedProcessID = nil
                    onRefreshNow()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help(OmniL10n.tr("console.drill.vitals.refresh"))

                Button {
                    onOpenActivityMonitor()
                } label: {
                    Image(systemName: "waveform.path.ecg")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help(OmniL10n.tr("console.drill.vitals.openActivityMonitor"))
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
                        Image(systemName: "app.fill")
                            .font(.caption2)
                            .foregroundStyle(accent)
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
                                .buttonStyle(.borderedProminent)
                                .tint(.red)
                                .controlSize(.mini)
                                Button {
                                    armedProcessID = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            } else {
                                Button {
                                    armedProcessID = item.id
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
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
#endif
