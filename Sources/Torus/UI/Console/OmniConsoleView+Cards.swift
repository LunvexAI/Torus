import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Bento 驾驶舱 11 模块磁贴卡片（8 枚半宽控制砖 + 3 枚通栏精密面板）
extension OmniConsoleView {
    // MARK: 1. 防休眠保活（半宽）
    var awakeCard: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 6) {
                Label(
                    OmniL10n.tr("console.awake.shortTitle"),
                    systemImage: scene.isAwakeEngaged ? "cup.and.saucer.fill" : "cup.and.saucer"
                )
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(scene.isAwakeEngaged ? Color.orange : Color.primary)
                .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    viewModel.onToggleAwake(scene.awakeMode, scene.isAwakeEngaged ? nil : scene.awakeSelectedDuration)
                } label: {
                    Text(scene.isAwakeEngaged ? OmniL10n.tr("console.awake.activeChip") : OmniL10n.tr("console.awake.standbyChip"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background {
                            Capsule()
                                .fill(scene.isAwakeEngaged ? Color.orange : Color.primary.opacity(0.08))
                                .overlay {
                                    Capsule()
                                        .fill(OmniDesign.liquidGlassSheenGradient(colorScheme: colorScheme, prominent: scene.isAwakeEngaged))
                                }
                        }
                        .foregroundStyle(scene.isAwakeEngaged ? Color.white : Color.primary.opacity(0.80))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    OmniDesign.liquidGlassRimGradient(
                                        colorScheme: colorScheme,
                                        tint: scene.isAwakeEngaged ? .orange : nil,
                                        emphasized: scene.isAwakeEngaged
                                    ),
                                    lineWidth: 0.75
                                )
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 4) {
                modeChip(title: OmniL10n.tr("console.awake.mode.lockScreen.short"), mode: .lockScreenAllowed)
                modeChip(title: OmniL10n.tr("console.awake.mode.displayOn.short"), mode: .displayAlwaysOn)
            }
            .overlay {
                GeometryReader { geo in
                    let modes: [OmniAwakeMode] = [.lockScreenAllowed, .displayAlwaysOn]
                    Color.clear
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    if let idx = OmniSegmentDragCalculator.resolvedIndex(
                                        locationX: Double(value.location.x),
                                        totalWidth: Double(geo.size.width),
                                        count: modes.count
                                    ), modes.indices.contains(idx), scene.awakeMode != modes[idx] {
                                        viewModel.onSelectAwakeMode(modes[idx])
                                    }
                                }
                                .onEnded { value in
                                    if let idx = OmniSegmentDragCalculator.resolvedIndex(
                                        locationX: Double(value.location.x),
                                        totalWidth: Double(geo.size.width),
                                        count: modes.count
                                    ), modes.indices.contains(idx), scene.awakeMode != modes[idx] {
                                        viewModel.onSelectAwakeMode(modes[idx])
                                    }
                                }
                        )
                }
            }

            HStack(spacing: 4) {
                durationPresetButton(label: "30m", seconds: 1800)
                durationPresetButton(label: "1h", seconds: 3600)
                durationPresetButton(label: "2h", seconds: 7200)
                durationPresetButton(label: "4h", seconds: 14400)
                durationPresetButton(label: "∞", seconds: nil)
            }

            HStack {
                if scene.isAwakeEngaged {
                    if let rem = scene.awakeRemainingSeconds {
                        Label(
                            OmniL10n.trFormat("console.awake.status.remaining", rem / 3600, (rem % 3600) / 60, rem % 60),
                            systemImage: "timer"
                        )
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                    } else {
                        Label(OmniL10n.tr("console.awake.status.infinite"), systemImage: "infinity")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                    }
                } else {
                    Text(
                        scene.isInternalBatteryPresent
                            ? OmniL10n.trFormat("console.awake.status.failsafe", scene.failsafeThresholdPercent)
                            : OmniL10n.tr("console.battery.status.acPower")
                    )
                        .font(.system(size: 10))
                        .foregroundStyle(OmniDesign.glassSecondaryInk(usesLiquidGlass: usesLiquidGlassChrome))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Menu {
                    Button(OmniL10n.tr("console.pomodoro.startDefault")) {
                        viewModel.onStartPomodoroTimer(25, 5, nil)
                    }
                    Divider()
                    ForEach(OmniFocusTimerSnapshot.presetMinutes, id: \.self) { mins in
                        Button(OmniL10n.trFormat("console.focusTimer.startMinutes", mins)) {
                            viewModel.onStartFocusTimer(mins, nil)
                        }
                    }
                    if scene.focusTimer.isActive {
                        Divider()
                        Button(OmniL10n.tr(scene.focusTimer.phase == .paused ? "console.focusTimer.resume" : "console.focusTimer.pause")) {
                            viewModel.onToggleFocusTimerPause()
                        }
                        if scene.focusTimer.mode == .pomodoro {
                            Button(OmniL10n.tr("console.pomodoro.nextPhase")) {
                                viewModel.onAdvancePomodoroPhase()
                            }
                        }
                        Button(OmniL10n.tr("console.focusTimer.extend5m")) {
                            viewModel.onExtendFocusTimer(5)
                        }
                        Button(OmniL10n.tr(scene.focusTimer.showsInMenuBar ? "console.focusTimer.hideMenuBar" : "console.focusTimer.showMenuBar")) {
                            viewModel.onToggleFocusTimerMenuBarBadge(!scene.focusTimer.showsInMenuBar)
                        }
                        Button(OmniL10n.tr("console.focusTimer.stop"), role: .destructive) {
                            viewModel.onStopFocusTimer()
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "timer")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(
                            scene.focusTimer.isActive
                                ? scene.focusTimer.formattedRemaining(at: viewModel.focusTimerNow)
                                : OmniL10n.tr("console.focusTimer.shortChip")
                        )
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                    }
                    .foregroundStyle(scene.focusTimer.isActive ? brandAccent : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(scene.focusTimer.isActive ? brandAccent.opacity(0.14) : Color.primary.opacity(0.06), in: Capsule())
                    .contentShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(
            cornerRadius: OmniDesign.cardCornerRadius,
            tint: scene.isAwakeEngaged ? Color.orange : nil,
            emphasized: scene.isAwakeEngaged
        )
    }

    private func modeChip(title: String, mode: OmniAwakeMode) -> some View {
        let isSelected = (scene.awakeMode == mode)
        let dark = (colorScheme == .dark)
        return Button {
            viewModel.onSelectAwakeMode(mode)
        } label: {
            Text(title)
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            isSelected
                                ? brandAccent.opacity(dark ? 0.34 : 0.18)
                                : (dark ? Color.white.opacity(0.07) : Color.primary.opacity(0.05))
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(OmniDesign.liquidGlassSheenGradient(colorScheme: colorScheme, prominent: isSelected))
                                .opacity(isSelected ? 0.75 : 0.45)
                        }
                }
                .foregroundStyle(isSelected ? (dark ? Color.white : brandAccent) : Color.primary.opacity(dark ? 0.78 : 0.72))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isSelected
                                ? AnyShapeStyle(OmniDesign.liquidGlassRimGradient(colorScheme: colorScheme, tint: brandAccent, emphasized: true))
                                : AnyShapeStyle(Color.primary.opacity(0.08)),
                            lineWidth: isSelected ? 0.9 : 0.65
                        )
                )
                .omniHoverInteractive(cornerRadius: 7)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func durationPresetButton(label: String, seconds: Int?) -> some View {
        let isSelected = (scene.awakeSelectedDuration == seconds)
        let dark = (colorScheme == .dark)
        return Button {
            viewModel.onSelectAwakeDuration(seconds)
        } label: {
            Text(label)
                .font(.system(size: 10, weight: isSelected ? .bold : .medium).monospacedDigit())
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isSelected
                                ? brandAccent.opacity(dark ? 0.34 : 0.20)
                                : (dark ? Color.white.opacity(0.07) : Color.primary.opacity(0.05))
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(OmniDesign.liquidGlassSheenGradient(colorScheme: colorScheme, prominent: isSelected))
                                .opacity(isSelected ? 0.75 : 0.45)
                        }
                }
                .foregroundStyle(isSelected ? (dark ? Color.white : brandAccent) : Color.primary.opacity(dark ? 0.78 : 0.72))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isSelected
                                ? AnyShapeStyle(OmniDesign.liquidGlassRimGradient(colorScheme: colorScheme, tint: brandAccent, emphasized: true))
                                : AnyShapeStyle(Color.primary.opacity(0.08)),
                            lineWidth: isSelected ? 0.85 : 0.6
                        )
                )
                .omniHoverInteractive(cornerRadius: 6)
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 2. 电源与 AppleSMC 功率流向（半宽）
    var powerCard: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 4) {
                Button {
                    viewModel.route = .batteryDetails
                } label: {
                    HStack(spacing: 5) {
                        Label(
                            OmniL10n.tr("console.battery.shortTitle"),
                            systemImage: scene.isCharging ? "bolt.batteryblock.fill" : (scene.isPluggedIn ? "powerplug.fill" : "battery.100")
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(scene.isCharging ? Color.green : Color.primary)
                        .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)
                Text(
                    scene.isInternalBatteryPresent
                        ? "\(Int((scene.batteryLevel * 100).rounded()))%"
                        : (scene.wattage.map { String(format: "%.1fW", $0) } ?? "AC")
                )
                    .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                    .foregroundStyle((scene.isInternalBatteryPresent && scene.isCharging) ? .green : .primary)
                    .fixedSize()
            }

            HStack(spacing: 5) {
                Text(scene.isPluggedIn ? (scene.isCharging ? OmniL10n.tr("console.battery.status.charging") : OmniL10n.tr("console.battery.status.acPower")) : OmniL10n.tr("console.battery.status.discharging"))
                    .font(.system(size: 10))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(Capsule())
                Spacer(minLength: 2)
                if scene.isClamshellSleepDisabled {
                    Text(OmniL10n.tr("console.battery.clamshellBadge"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.purple.opacity(0.16))
                        .foregroundStyle(Color.purple)
                        .clipShape(Capsule())
                } else if scene.isLowPowerModeEnabled {
                    Text(OmniL10n.tr("console.battery.btn.lowPowerOn"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16))
                        .foregroundStyle(Color.orange)
                        .clipShape(Capsule())
                } else if let remaining = formattedBatteryRemaining {
                    Text(remaining)
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            if scene.showsPowerFlowInBatteryCard {
                if let flow = scene.powerFlow {
                    HStack(spacing: 4) {
                        if !scene.isPluggedIn && scene.isInternalBatteryPresent {
                            let dischargeWatts = abs(flow.batteryChargeWatts) > 0.05
                                ? abs(flow.batteryChargeWatts)
                                : flow.systemLoadWatts
                            powerNodeBox(
                                title: OmniL10n.tr("console.power.node.batteryDischarge"),
                                watts: String(format: "%.1fW", dischargeWatts),
                                tint: .orange
                            )
                            powerNodeBox(
                                title: OmniL10n.tr("console.power.node.system"),
                                watts: String(format: "%.1fW", flow.systemLoadWatts),
                                tint: brandAccent
                            )
                        } else if scene.isPluggedIn && scene.isInternalBatteryPresent && flow.batteryChargeWatts < -0.2 {
                            let supplementWatts = abs(flow.batteryChargeWatts)
                            let totalSupply = max(0.1, flow.adapterInputWatts + supplementWatts)
                            let adapterShare = min(1.0, max(0.0, flow.adapterInputWatts / totalSupply))
                            VStack(spacing: 5) {
                                HStack(spacing: 4) {
                                    powerNodeBox(
                                        title: OmniL10n.tr("console.power.node.adapter"),
                                        watts: String(format: "%.1fW", flow.adapterInputWatts),
                                        tint: brandAccent
                                    )
                                    powerNodeBox(
                                        title: OmniL10n.tr("console.power.node.batterySupplement"),
                                        watts: String(format: "%.1fW", supplementWatts),
                                        tint: .orange
                                    )
                                    powerNodeBox(
                                        title: OmniL10n.tr("console.power.node.system"),
                                        watts: String(format: "%.1fW", flow.systemLoadWatts),
                                        tint: .red
                                    )
                                }
                                GeometryReader { geo in
                                    HStack(spacing: 1) {
                                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                            .fill(brandAccent.opacity(0.85))
                                            .frame(width: max(4, geo.size.width * adapterShare))
                                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                            .fill(Color.orange.opacity(0.85))
                                            .frame(maxWidth: .infinity)
                                    }
                                }
                                .frame(height: 3)
                                Text(
                                    OmniL10n.trFormat(
                                        "console.power.dualSourceRatio",
                                        Int((adapterShare * 100).rounded()),
                                        Int(((1.0 - adapterShare) * 100).rounded())
                                    )
                                )
                                .font(.system(size: 9.5).monospacedDigit())
                                .foregroundStyle(.orange)
                            }
                        } else {
                            powerNodeBox(
                                title: OmniL10n.tr("console.power.node.adapter"),
                                watts: String(format: "%.1fW", flow.adapterInputWatts),
                                tint: brandAccent
                            )
                            powerNodeBox(
                                title: OmniL10n.tr("console.power.node.system"),
                                watts: String(format: "%.1fW", flow.systemLoadWatts),
                                tint: .orange
                            )
                        }
                    }
                } else {
                    HStack(spacing: 4) {
                        powerNodeBox(
                            title: OmniL10n.tr(
                                (!scene.isPluggedIn && scene.isInternalBatteryPresent)
                                    ? "console.power.node.batteryDischarge"
                                    : "console.power.node.adapter"
                            ),
                            watts: "-- W",
                            tint: brandAccent
                        )
                        powerNodeBox(
                            title: OmniL10n.tr("console.power.node.system"),
                            watts: scene.wattage.map { String(format: "%.1fW", $0) } ?? "-- W",
                            tint: .orange
                        )
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Button {
                    viewModel.route = .batteryDetails
                } label: {
                    HStack(spacing: 2) {
                        Text(OmniL10n.tr("console.battery.btn.detailsShort"))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(brandAccent)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Button(OmniL10n.tr("btn.batterySettings")) {
                    viewModel.onToggleFullCharge(true)
                }
                .omniGlassActionButton(prominent: false, placement: .listRow)
                .controlSize(.mini)
                .fixedSize()
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    private func powerNodeBox(title: String, watts: String, tint: Color) -> some View {
        let usesGlass = usesLiquidGlassChrome
        let isSemanticAlert = (tint == .orange || tint == .red || tint == .green)
        let valueColor: Color = usesGlass
            ? (isSemanticAlert ? tint : OmniDesign.glassPrimaryInk(usesLiquidGlass: true))
            : tint
        let boxBackground: Color = usesGlass
            ? (isSemanticAlert ? tint.opacity(0.14) : Color.white.opacity(0.08))
            : tint.opacity(0.09)
        return VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(OmniDesign.glassSecondaryInk(usesLiquidGlass: usesGlass))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            Text(watts)
                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(boxBackground)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    // MARK: 3. 实时网络与 Wi-Fi/以太网钻取（含双向实时网速）
    var networkCard: some View {
        let netOnline = scene.activeInterfaceType != .disconnected && (scene.activeInterfaceType != .wifi || scene.wifiPowerOn)
        return VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 4) {
                Button {
                    if scene.activeInterfaceType == .ethernet {
                        viewModel.route = .ethernetDetails
                    } else {
                        viewModel.onScanWiFiNetworks()
                        viewModel.route = .wifiDetails
                    }
                } label: {
                    HStack(spacing: 5) {
                        Label(
                            scene.ssid ?? (netOnline ? scene.localIPAddress : nil) ?? OmniL10n.tr("console.network.fallbackTitle"),
                            systemImage: scene.activeInterfaceType == .ethernet ? "network" : "wifi"
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)
                if let band = scene.linkDetails.band {
                    Text(band)
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(brandAccent.opacity(0.15))
                        .foregroundStyle(brandAccent)
                        .clipShape(Capsule())
                }
                if scene.activeInterfaceType == .wifi || !scene.wifiPowerOn || scene.activeInterfaceType == .disconnected {
                    Button {
                        let nextPower = !scene.wifiPowerOn
                        if !nextPower && OmniWiFiPowerPolicy.requiresConfirmation(
                            networkAssociated: scene.wifiLinkState.isNetworkAssociated,
                            confirmationEnabled: scene.confirmsWiFiPowerOff
                        ) {
                            showingWiFiPowerOffConfirmation = true
                        } else {
                            viewModel.onToggleWiFiPower(nextPower)
                        }
                    } label: {
                        Image(systemName: scene.wifiPowerOn ? "wifi" : "wifi.slash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(scene.wifiPowerOn ? brandAccent : Color.secondary)
                            .frame(width: 22, height: 18)
                            .background((scene.wifiPowerOn ? brandAccent : Color.primary).opacity(scene.wifiPowerOn ? 0.14 : 0.06))
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr("console.drill.wifi.powerToggle"))
                    .accessibilityLabel(OmniL10n.tr("console.drill.wifi.powerToggle"))
                }
            }

            if scene.showsLocalIPInNetworkCard {
                HStack(spacing: 6) {
                    let ipDisplay = scene.localIPAddress ?? OmniL10n.tr("console.network.noIPv4")
                    Text(ipDisplay)
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 2)
                    if let ip = scene.localIPAddress, !ip.isEmpty {
                        Button(copiedIPFeedback ? OmniL10n.tr("console.network.btn.copied") : OmniL10n.tr("console.network.btn.copy")) {
                            #if canImport(AppKit)
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(ip, forType: .string)
                            #endif
                            copiedIPFeedback = true
                            copyIPResetTask?.cancel()
                            copyIPResetTask = Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 2_000_000_000)
                                guard !Task.isCancelled else { return }
                                copiedIPFeedback = false
                            }
                            viewModel.showToast(OmniL10n.trFormat("toast.copiedIP", ip))
                        }
                        .controlSize(.mini)
                        .fixedSize()
                    }
                }
            }

            if netOnline {
                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(brandAccent)
                        Text(OmniNetworkThroughput.formatSpeed(viewModel.liveBytesInPerSec, style: scene.speedUnitStyle))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color.omniAmber)
                        Text(OmniNetworkThroughput.formatSpeed(viewModel.liveBytesOutPerSec, style: scene.speedUnitStyle))
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Text(scene.activeInterfaceName)
                    .font(.system(size: 9.5).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    if scene.activeInterfaceType == .ethernet {
                        viewModel.route = .ethernetDetails
                    } else {
                        viewModel.onScanWiFiNetworks()
                        viewModel.route = .wifiDetails
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(OmniL10n.tr("console.network.btn.detailsShort"))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(brandAccent)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    // MARK: 4. VPN 与系统代理（半宽）
    var vpnAndProxyCard: some View {
        let details = scene.vpnDetails
        let hasTunnels = !details.tunnelInterfaces.isEmpty
        let proxyEndpoint: String? = {
            guard let host = details.proxyHost else { return nil }
            return details.proxyPort.map { "\(host):\($0)" } ?? host
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: details.isConnected ? "lock.shield.fill" : "lock.shield")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(details.isConnected ? brandAccent : Color.secondary)
                Text(vpnCardTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if let vpnServiceID = details.systemVPNServiceID {
                    Toggle("", isOn: Binding(
                        get: { details.systemVPNConnected },
                        set: { enabled in
                            viewModel.onToggleSystemVPN(vpnServiceID, enabled)
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                    .controlSize(.mini)
                    .help(OmniL10n.tr(details.systemVPNConnected ? "console.vpn.disconnect" : "console.vpn.connect"))
                } else {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(details.isConnected ? brandAccent : Color.secondary.opacity(0.45))
                            .frame(width: 5, height: 5)
                        Text(OmniL10n.tr(details.isConnected ? "console.vpn.statusOn" : "console.vpn.statusOff"))
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(details.isConnected ? brandAccent : Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background((details.isConnected ? brandAccent : Color.primary).opacity(details.isConnected ? 0.14 : 0.06))
                    .clipShape(Capsule())
                    .fixedSize()
                }

                Button {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Network-Settings.extension")
                } label: {
                    Image(systemName: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(OmniL10n.tr("settings.section.systemSettings"))
                .help(OmniL10n.tr("settings.section.systemSettings"))
            }

            if hasTunnels {
                HStack(spacing: 5) {
                    Text("TUN")
                        .font(.system(size: 9, weight: .bold).monospaced())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(brandAccent.opacity(0.14))
                        .foregroundStyle(brandAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    if let client = details.tunClientName, !client.isEmpty {
                        Text(client)
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(brandAccent.opacity(0.10))
                            .foregroundStyle(brandAccent)
                            .clipShape(Capsule())
                            .lineLimit(1)
                    }
                    Text(details.tunnelInterfaces.joined(separator: ", "))
                        .font(.system(size: 10.5, weight: .medium).monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            if let kind = details.proxyKind, let endpoint = proxyEndpoint {
                Button {
                    #if canImport(AppKit)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(endpoint, forType: .string)
                    #endif
                    viewModel.showToast(OmniL10n.trFormat("toast.copied", endpoint))
                } label: {
                    HStack(spacing: 5) {
                        Text(kind.uppercased())
                            .font(.system(size: 9, weight: .bold).monospaced())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.primary.opacity(0.08))
                            .foregroundStyle(.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        Text(endpoint)
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 2)
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if !hasTunnels && proxyEndpoint == nil {
                Text(OmniL10n.tr("console.vpn.noActive"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(
            cornerRadius: OmniDesign.cardCornerRadius,
            tint: details.isConnected ? brandAccent : nil,
            emphasized: false
        )
    }

    private var vpnCardTitle: String {
        let d = scene.vpnDetails
        if let name = d.serviceName, !name.isEmpty { return name }
        if let client = d.tunClientName, !client.isEmpty { return client }
        if !d.tunnelInterfaces.isEmpty {
            return OmniL10n.tr("console.vpn.shortTunTitle")
        }
        if d.proxyKind != nil {
            return OmniL10n.tr("console.vpn.shortProxyTitle")
        }
        return OmniL10n.tr("console.vpn.shortDisabledTitle")
    }

    var organizedOutputDevices: [OmniAudioOutputDevice] {
        OmniDeviceListOrganizer.organizeAudioOutputs(
            scene.outputDevices,
            orderUIDs: scene.audioOutputOrderUIDs,
            hiddenUIDs: Set(scene.hiddenAudioOutputUIDs)
        )
    }

    var organizedInputDevices: [OmniAudioInputDevice] {
        OmniDeviceListOrganizer.organizeAudioInputs(
            scene.inputDevices,
            orderUIDs: scene.audioInputOrderUIDs,
            hiddenUIDs: Set(scene.hiddenAudioInputUIDs)
        )
    }

    var organizedBluetoothDevices: [OmniPeripheralInfo] {
        OmniDeviceListOrganizer.organizeBluetoothDevices(
            scene.connectedPeripherals,
            orderIDs: scene.bluetoothDeviceOrderIDs,
            hiddenIDs: Set(scene.hiddenBluetoothDeviceIDs)
        )
    }

    var showsBuiltinDisplayBrightnessRow: Bool {
        guard let builtinID = scene.builtinDisplayID,
              scene.builtinDisplayBrightness != nil else { return false }
        return !scene.hiddenDisplayIDs.contains(builtinID)
    }

    var visibleExternalDisplays: [OmniDDCDisplayInfo] {
        let hidden = Set(scene.hiddenDisplayIDs)
        return scene.ddcDisplays.filter { !hidden.contains($0.id) }
    }

    // MARK: 5. 声音输出设备切换 + 内建屏 & 外接屏 DDC/Gamma 精密推子组（通栏）
    var audioAndDDCCard: some View {
        let effectiveVolume = localDraggingVolume ?? (scene.isMuted ? 0.0 : scene.masterVolume)
        let volAccent = audioAccentColor
        let outputs = organizedOutputDevices
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    viewModel.onToggleMute()
                } label: {
                    Image(systemName: scene.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .foregroundStyle(volAccent)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                Button {
                    viewModel.route = .audioDetails
                } label: {
                    HStack(spacing: 5) {
                        Text(OmniL10n.tr("console.audio.shortTitle"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize()
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(scene.currentOutputDeviceName)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 4)
                Text(scene.isMuted ? OmniL10n.tr("console.audio.muted") : "\(Int((effectiveVolume * 100).rounded()))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(scene.isMuted ? .red : .primary)
                    .fixedSize()
                Button {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Sound-Settings.extension")
                } label: {
                    Image(systemName: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(OmniL10n.tr("btn.soundSettings"))
                .help(OmniL10n.tr("btn.soundSettings"))
            }

            HStack(spacing: 8) {
                Button {
                    let target = max(0.0, effectiveVolume - 0.10)
                    localDraggingVolume = nil
                    viewModel.onVolumeChanged(target)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 18)
                }
                .controlSize(.mini)
                .help("-10%")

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

                Button {
                    let target = min(1.0, effectiveVolume + 0.10)
                    localDraggingVolume = nil
                    viewModel.onVolumeChanged(target)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 18)
                }
                .controlSize(.mini)
                .help("+10%")
            }

            if scene.showsNowPlayingMediaBar {
                OmniBrandDivider()
                nowPlayingControlStrip
            }

            if !outputs.isEmpty {
                OmniBrandDivider()
                outputDevicesListView(alwaysExpandAll: false)
            }

            if showsBuiltinDisplayBrightnessRow || !visibleExternalDisplays.isEmpty {
                OmniBrandDivider()
                if showsBuiltinDisplayBrightnessRow {
                    builtinDisplayBrightnessRow
                }
                if !visibleExternalDisplays.isEmpty {
                    ddcDisplaysList
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    @ViewBuilder
    func outputDevicesListView(alwaysExpandAll: Bool) -> some View {
        let allOutputs = organizedOutputDevices
        let maxAudioVisible = max(2, min(8, scene.maxVisibleAudioDevices))
        let fullyExpanded = alwaysExpandAll || viewModel.showsAllOutputDevices || scene.alwaysExpandsAudioDeviceList
        let visibleOuts = fullyExpanded ? allOutputs : Array(allOutputs.prefix(maxAudioVisible))
        VStack(alignment: .leading, spacing: 5) {
            ForEach(visibleOuts) { dev in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        viewModel.onSelectOutputDevice(dev.id)
                    } label: {
                        HStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(dev.isCurrent ? brandAccent : Color.secondary.opacity(0.14))
                                    .frame(width: 20, height: 20)
                                Image(systemName: dev.isBluetooth ? "headphones" : (dev.isDisplayOutput ? "display" : "speaker.wave.2.fill"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(dev.isCurrent ? brandContrast : Color.secondary)
                            }
                            Text(dev.name)
                                .font(.system(size: 11.5, weight: dev.isCurrent ? .semibold : .regular))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 4)
                            if dev.isCurrent {
                                Text(OmniL10n.tr("console.audio.inUse"))
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(brandAccent)
                                    .fixedSize()
                            } else {
                                Text("\(Int((dev.volume * 100).rounded()))%")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if dev.supportedListeningModes.count >= 2 {
                        HStack(spacing: 5) {
                            ForEach(dev.supportedListeningModes, id: \.self) { mode in
                                let isSel = (dev.currentListeningMode == mode)
                                Button {
                                    viewModel.onSelectListeningMode(dev.id, isSel ? .off : mode)
                                } label: {
                                    Text(listeningModeTitle(mode))
                                        .font(.system(size: 9.5, weight: isSel ? .semibold : .regular))
                                        .lineLimit(1)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(isSel ? brandAccent : Color.secondary.opacity(0.12))
                                        .foregroundStyle(isSel ? brandContrast : Color.secondary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.leading, 28)
                    }
                }
            }

            if !alwaysExpandAll && allOutputs.count > maxAudioVisible && !scene.alwaysExpandsAudioDeviceList {
                Button {
                    viewModel.showsAllOutputDevices.toggle()
                } label: {
                    Text(viewModel.showsAllOutputDevices
                        ? OmniL10n.tr("console.audio.btn.collapseOut")
                        : OmniL10n.trFormat("console.audio.btn.expandOut", allOutputs.count))
                        .font(.caption2)
                        .foregroundStyle(OmniDesign.glassSecondaryInk(usesLiquidGlass: usesLiquidGlassChrome))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    var builtinDisplayBrightnessRow: some View {
        if let brightness = scene.builtinDisplayBrightness {
            let effectiveBrightness = localDraggingBuiltinBrightness ?? brightness
            let rawName = scene.builtinDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let displayTitle = rawName.isEmpty ? OmniL10n.tr("console.audio.builtinDisplayName") : rawName
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "sun.max.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                    Text(displayTitle)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(OmniL10n.tr("console.audio.builtinBadge"))
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(brandAccent.opacity(0.14))
                        .foregroundStyle(brandAccent)
                        .clipShape(Capsule())
                    Spacer(minLength: 4)
                    Text("\(Int((effectiveBrightness * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .fixedSize()
                }
                OmniPrecisionSlider(
                    value: Binding(
                        get: { effectiveBrightness },
                        set: { val in
                            localDraggingBuiltinBrightness = val
                            viewModel.onBuiltinDisplayBrightnessChanged(val)
                        }
                    ),
                    in: 0.0...1.0,
                    accentColor: sliderAccent,
                    scrollStepPercent: scene.scrollWheelStepPercent,
                    invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                    onEditingChanged: { editing in
                        if !editing {
                            localDraggingBuiltinBrightness = nil
                        }
                    }
                )
            }
        }
    }

    @ViewBuilder
    var ddcDisplaysList: some View {
        ForEach(visibleExternalDisplays) { display in
            let effectiveBrightness = localDraggingDDC[display.id] ?? display.brightness
            let softwareActive = display.isSoftwareDimming || showsSoftwareDimmingDisplays.contains(display.id)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: display.isSoftwareDimming ? "sun.min.fill" : "sun.max.fill")
                        .font(.caption)
                        .foregroundStyle(display.isSoftwareDimming ? .orange : .yellow)
                    Text(display.name)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if display.isSoftwareDimming {
                        Text(OmniL10n.tr("console.audio.softwareDimmingBadge"))
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.16))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                    Spacer(minLength: 4)
                    if display.isControlSupported {
                        Text(OmniL10n.trFormat("console.audio.ddcBrightness", Int((effectiveBrightness * 100).rounded())))
                            .font(.caption.monospacedDigit())
                            .fixedSize()
                    } else if softwareActive {
                        Text(OmniL10n.trFormat("console.audio.ddcSoftwareDimming", Int((effectiveBrightness * 100).rounded())))
                            .font(.caption.monospacedDigit())
                            .fixedSize()
                    } else {
                        Button(OmniL10n.tr("console.audio.enableSoftwareDimming")) {
                            showsSoftwareDimmingDisplays.insert(display.id)
                            viewModel.onDDCSoftwareBrightnessChanged(display.id, display.brightness > 0.01 ? display.brightness : 0.85)
                        }
                        .omniGlassActionButton(prominent: false, placement: .listRow)
                        .controlSize(.mini)
                        .fixedSize()
                    }
                }
                if display.isControlSupported || softwareActive {
                    OmniPrecisionSlider(
                        value: Binding(
                            get: { effectiveBrightness },
                            set: { val in
                                localDraggingDDC[display.id] = val
                                if display.isControlSupported {
                                    viewModel.onDDCBrightnessChanged(display.id, val)
                                } else {
                                    viewModel.onDDCSoftwareBrightnessChanged(display.id, val)
                                }
                            }
                        ),
                        in: 0.0...1.0,
                        accentColor: display.isControlSupported ? sliderAccent : .orange,
                        scrollStepPercent: scene.scrollWheelStepPercent,
                        invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                        onEditingChanged: { editing in
                            if !editing {
                                localDraggingDDC.removeValue(forKey: display.id)
                            }
                        }
                    )
                    if let ddcVol = display.volume {
                        let effectiveDDCVol = localDraggingDDCVolume[display.id] ?? ddcVol
                        HStack {
                            Image(systemName: "speaker.wave.2")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(OmniL10n.trFormat("console.audio.ddcVolume", Int((effectiveDDCVol * 100).rounded())))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        OmniPrecisionSlider(
                            value: Binding(
                                get: { effectiveDDCVol },
                                set: { val in
                                    localDraggingDDCVolume[display.id] = val
                                    viewModel.onDDCVolumeChanged(display.id, val)
                                }
                            ),
                            in: 0.0...1.0,
                            accentColor: sliderAccent,
                            scrollStepPercent: scene.scrollWheelStepPercent,
                            invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                            onEditingChanged: { editing in
                                if !editing {
                                    localDraggingDDCVolume.removeValue(forKey: display.id)
                                }
                            }
                        )
                    }
                } else {
                    Text(OmniL10n.tr("console.audio.ddcUnavailable"))
                        .font(.caption2)
                        .foregroundStyle(OmniDesign.glassSecondaryInk(usesLiquidGlass: usesLiquidGlassChrome))
                }
                externalDisplayQuickControlsRow(for: display)
            }
        }
    }

    @ViewBuilder
    private func externalDisplayQuickControlsRow(for display: OmniDDCDisplayInfo) -> some View {
        let modeOptions = OmniDisplayModeProvider.availableModes(for: display.id)
        HStack(spacing: 6) {
            Menu {
                if modeOptions.isEmpty {
                    Button(OmniL10n.tr("console.display.noAvailableModes")) {}
                        .disabled(true)
                } else {
                    ForEach(modeOptions) { option in
                        Button {
                            viewModel.onDisplayModeSelected(display.id, option)
                        } label: {
                            if option.isCurrent {
                                Label(option.displaySummary, systemImage: "checkmark")
                            } else {
                                Text(option.displaySummary)
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.on.rectangle")
                        .font(.system(size: 9.5))
                    Text(display.activeModeSummary ?? OmniL10n.tr("console.display.resolutionMenu"))
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.06))
                .clipShape(Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: true)

            if display.isControlSupported {
                Menu {
                    ForEach(OmniDDCInputSource.allCases) { source in
                        Button {
                            viewModel.onDDCInputSourceSelected(display.id, source)
                        } label: {
                            if display.activeInputSource == source {
                                Label(source.displayName, systemImage: "checkmark")
                            } else {
                                Text(source.displayName)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "cable.connector")
                            .font(.system(size: 9.5))
                        Text(display.activeInputSource?.displayName ?? OmniL10n.tr("console.display.inputSourceMenu"))
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: true, vertical: true)
            }

            if OmniDisplayModeProvider.canRotateDisplay(display.id) {
                Menu {
                    ForEach(OmniDisplayRotation.allCases) { rot in
                        let title = rot == .standard ? OmniL10n.tr("console.display.rotationStandard") : rot.shortLabel
                        Button {
                            viewModel.onDisplayRotationSelected(display.id, rot)
                        } label: {
                            if display.rotation == rot {
                                Label(title, systemImage: "checkmark")
                            } else {
                                Text(title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "rotate.right")
                            .font(.system(size: 9.5))
                        Text(display.rotation == .standard ? OmniL10n.tr("console.display.rotationMenu") : display.rotation.shortLabel)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: true, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func listeningModeTitle(_ mode: OmniPeripheralInfo.ListeningMode) -> String {
        switch mode {
        case .noiseCancellation: return OmniL10n.tr("listeningMode.noiseCancellation")
        case .transparency: return OmniL10n.tr("listeningMode.transparency")
        case .adaptive: return OmniL10n.tr("listeningMode.adaptive")
        case .off: return OmniL10n.tr("listeningMode.off")
        }
    }

    // MARK: 6. 麦克风声音输入控制（半宽）
    var audioInputCard: some View {
        let effectiveInVol = localDraggingInputVolume ?? (scene.isInputMuted ? 0.0 : scene.inputVolume)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Button {
                    viewModel.onToggleInputMute()
                } label: {
                    Image(systemName: scene.isInputMuted ? "mic.slash.fill" : "mic.fill")
                        .foregroundStyle(scene.isInputMuted ? Color.red : Color.orange)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                Button {
                    viewModel.route = .audioDetails
                } label: {
                    HStack(spacing: 4) {
                        Text(OmniL10n.tr("console.mic.shortTitle"))
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if scene.isMicrophoneInUse && !scene.isInputMuted {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 5, height: 5)
                        Text(OmniL10n.tr("console.mic.inUseBadge"))
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Color.orange.opacity(0.16))
                    .foregroundStyle(Color.orange)
                    .clipShape(Capsule())
                    .fixedSize()
                }
                Spacer(minLength: 4)
                Text(scene.isInputMuted ? OmniL10n.tr("console.mic.muted") : "\(Int((effectiveInVol * 100).rounded()))%")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(scene.isInputMuted ? .red : .primary)
                    .fixedSize()
            }

            Text(scene.currentInputDeviceName)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            OmniPrecisionSlider(
                value: Binding(
                    get: { effectiveInVol },
                    set: { newVal in
                        localDraggingInputVolume = newVal
                        viewModel.onInputVolumeChanged(newVal)
                    }
                ),
                in: 0.0...1.0,
                accentColor: scene.isInputMuted ? .red : .orange,
                scrollStepPercent: scene.scrollWheelStepPercent,
                invertsScrollDirection: scene.invertsScrollWheelVolumeDirection,
                onEditingChanged: { editing in
                    if !editing { localDraggingInputVolume = nil }
                }
            )

            let inputs = organizedInputDevices
            if inputs.count > 1 {
                Button {
                    viewModel.route = .audioDetails
                } label: {
                    HStack(spacing: 3) {
                        Text(OmniL10n.trFormat("console.mic.switchDevices", inputs.count))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(brandAccent)
                    .lineLimit(1)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(
            cornerRadius: OmniDesign.cardCornerRadius,
            tint: scene.isInputMuted ? Color.red : nil,
            emphasized: scene.isInputMuted
        )
    }

    // MARK: 7. 智能蓝牙外设与配对连接控制（通栏）
    var peripheralsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(OmniL10n.tr("console.bt.title"), systemImage: "airpodspro")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button(scene.bluetoothRadioPoweredOn ? OmniL10n.tr("console.bt.powerOn") : OmniL10n.tr("console.bt.powerOff")) {
                    if scene.bluetoothRadioPoweredOn && scene.connectedPeripherals.contains(where: \.isConnected) {
                        showingBluetoothPowerOffConfirmation = true
                    } else {
                        viewModel.onToggleBluetoothPower(!scene.bluetoothRadioPoweredOn)
                    }
                }
                .controlSize(.mini)
                .tint(scene.bluetoothRadioPoweredOn ? brandAccent : .secondary)
                .fixedSize()

                Button(scene.isScanningPeripherals ? OmniL10n.tr("console.bt.scanning") : OmniL10n.tr("console.bt.refresh")) {
                    viewModel.onRefreshPeripherals()
                }
                .controlSize(.mini)
                .disabled(scene.isScanningPeripherals)
                .fixedSize()

                Button {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Bluetooth-Settings.extension")
                } label: {
                    Image(systemName: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(OmniL10n.tr("btn.bluetoothSettings"))
                .help(OmniL10n.tr("btn.bluetoothSettings"))
            }
            .alert(
                OmniL10n.tr("console.bt.powerOffConfirm.title"),
                isPresented: $showingBluetoothPowerOffConfirmation
            ) {
                Button(OmniL10n.tr("console.bt.powerOffConfirm.btn.cancel"), role: .cancel) {}
                Button(OmniL10n.tr("console.bt.powerOffConfirm.btn.turnOff"), role: .destructive) {
                    viewModel.onToggleBluetoothPower(false)
                }
            } message: {
                Text(OmniL10n.tr("console.bt.powerOffConfirm.message"))
            }

            let peripherals = organizedBluetoothDevices
            if scene.connectedPeripherals.isEmpty {
                Text(scene.isScanningPeripherals ? OmniL10n.tr("console.bt.reading") : OmniL10n.tr("console.bt.empty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if peripherals.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(OmniL10n.tr("console.bt.allHidden"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button(OmniL10n.tr("console.drill.audio.btn.openHardwareSettings")) {
                        viewModel.navigateToSettings(
                            channel: .hardwareAndNetwork,
                            segmentID: OmniSettingsHardwareNetworkSegment.audioBluetooth.rawValue
                        )
                        viewModel.onOpenSettingsWindow(.hardwareAndNetwork)
                    }
                    .controlSize(.mini)
                    .omniGlassActionButton(prominent: false)
                }
            } else {
                let maxBtVisible = max(2, min(8, scene.maxVisibleBluetoothDevices))
                let visible = btExpanded
                    ? peripherals
                    : Array(peripherals.prefix(maxBtVisible))
                ForEach(visible) { item in
                    let matchedAudioOut = OmniBluetoothAudioMatcher.matchingOutputDevice(for: item, in: scene.outputDevices)
                    let isCurrentAudioOut = matchedAudioOut.map {
                        $0.isCurrent || $0.name == scene.currentOutputDeviceName
                    } ?? false
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(item.isConnected ? brandAccent : Color.secondary.opacity(0.15))
                                .frame(width: 22, height: 22)
                            Image(systemName: iconName(for: item.kind))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(item.isConnected ? brandContrast : Color.secondary)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                                .font(.system(size: 12, weight: item.isConnected ? .semibold : .regular))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            if scene.showsPeripheralBatteryPercentage && (item.leftBudPercent != nil || item.rightBudPercent != nil) {
                                HStack(spacing: 4) {
                                    if let left = item.leftBudPercent {
                                        HStack(spacing: 1.5) {
                                            Text("L \(left)%")
                                            if item.leftBudCharging {
                                                Image(systemName: "bolt.fill")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                    }
                                    if item.leftBudPercent != nil && item.rightBudPercent != nil {
                                        Text("·")
                                    }
                                    if let right = item.rightBudPercent {
                                        HStack(spacing: 1.5) {
                                            Text("R \(right)%")
                                            if item.rightBudCharging {
                                                Image(systemName: "bolt.fill")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                    }
                                    if let c = item.casePercent {
                                        HStack(spacing: 2) {
                                            Image(systemName: "airpods.chargingcase")
                                            Text("\(c)%")
                                            if item.caseCharging {
                                                Image(systemName: "bolt.fill")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                    }
                                }
                                .font(.system(size: 10).monospacedDigit())
                                .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        if let matchedAudioOut {
                            Button {
                                viewModel.onSelectOutputDevice(matchedAudioOut.id)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: isCurrentAudioOut ? "speaker.wave.2.fill" : "speaker.wave.1")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text(OmniL10n.tr(isCurrentAudioOut ? "console.bt.audioActive" : "console.bt.switchAudio"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                }
                                .foregroundStyle(isCurrentAudioOut ? brandAccent : .secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(isCurrentAudioOut ? brandAccent.opacity(0.14) : Color.primary.opacity(0.06))
                                .clipShape(Capsule())
                                .omniHoverInteractive(isCapsule: true)
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("console.bt.switchAudioHint"))
                        }
                        if scene.showsPeripheralBatteryPercentage,
                           item.leftBudPercent == nil && item.rightBudPercent == nil,
                           let b = item.batteryPercent {
                            HStack(spacing: 2) {
                                if item.isCharging {
                                    Image(systemName: "bolt.fill")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.green)
                                }
                                Text("\(b)%")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(b < scene.peripheralLowBatteryThresholdPercent ? Color.red : Color.primary)
                            }
                            .fixedSize()
                        }
                        Button(item.isConnected ? OmniL10n.tr("console.bt.disconnect") : OmniL10n.tr("console.bt.connect")) {
                            if item.isConnected && (item.kind == .keyboard || item.kind == .mouse || item.kind == .trackpad) {
                                pendingDisconnectInputPeripheral = item
                            } else {
                                viewModel.onToggleBluetoothDeviceConnection(item.id, !item.isConnected)
                            }
                        }
                        .controlSize(.mini)
                        .fixedSize()
                    }
                }
                if peripherals.count > maxBtVisible {
                    Button {
                        btExpanded.toggle()
                    } label: {
                        Text(btExpanded
                            ? OmniL10n.tr("console.bt.collapse")
                            : OmniL10n.tr("console.bt.expand"))
                            .font(.caption)
                    }
                    .controlSize(.mini)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
                }
            }
        }
        .alert(
            OmniL10n.trFormat("console.bt.disconnectConfirm.title", pendingDisconnectInputPeripheral?.name ?? ""),
            isPresented: Binding(
                get: { pendingDisconnectInputPeripheral != nil },
                set: { if !$0 { pendingDisconnectInputPeripheral = nil } }
            )
        ) {
            Button(OmniL10n.tr("console.bt.powerOffConfirm.btn.cancel"), role: .cancel) {
                pendingDisconnectInputPeripheral = nil
            }
            Button(OmniL10n.tr("console.bt.disconnectConfirm.btn.disconnect"), role: .destructive) {
                if let target = pendingDisconnectInputPeripheral {
                    pendingDisconnectInputPeripheral = nil
                    viewModel.onToggleBluetoothDeviceConnection(target.id, false)
                }
            }
        } message: {
            Text(OmniL10n.tr("console.bt.disconnectConfirm.message"))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    // MARK: 8. 系统外观与专注控制（半宽）
    var systemControlsCard: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 6) {
                Label(OmniL10n.tr("section.systemControls"), systemImage: "switch.2")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    viewModel.onPickScreenColor()
                } label: {
                    Image(systemName: "eyedropper")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.06), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("console.system.colorPicker"))
                Button {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Focus-Settings.extension")
                } label: {
                    Image(systemName: "moon.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.06), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("console.system.focus"))
            }

            OmniSegmentedControl(
                selection: Binding(
                    get: { appearanceMode },
                    set: { newMode in
                        appearanceMode = newMode
                        newMode.apply()
                    }
                ),
                options: [
                    OmniSegmentedControl.Option(value: .system, title: OmniL10n.tr("console.system.appearance.autoShort")),
                    OmniSegmentedControl.Option(value: .light, title: OmniL10n.tr("console.system.appearance.light")),
                    OmniSegmentedControl.Option(value: .dark, title: OmniL10n.tr("console.system.appearance.dark"))
                ],
                theme: scene.accentTheme,
                compact: true
            )
            .onAppear { appearanceMode = OmniSystemAppearance.current() }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                quickActionTile(
                    title: OmniL10n.tr("console.system.darkMode"),
                    icon: viewModel.isSystemDarkMode ? "moon.stars.fill" : "sun.max.fill",
                    isActive: viewModel.isSystemDarkMode
                ) {
                    viewModel.onToggleSystemDarkMode()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.nightShift"),
                    icon: viewModel.isNightShiftEnabled ? "sun.haze.fill" : "sun.haze",
                    isActive: viewModel.isNightShiftEnabled
                ) {
                    viewModel.onToggleNightShift()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.trueTone"),
                    icon: viewModel.isTrueToneEnabled ? "sun.max.trianglebadge.exclamationmark.fill" : "sun.max.trianglebadge.exclamationmark",
                    isActive: viewModel.isTrueToneEnabled
                ) {
                    viewModel.onToggleTrueTone()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.sleepDisplay"),
                    icon: "display.and.arrow.down",
                    isActive: false
                ) {
                    viewModel.onSleepDisplayNow()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.cleanScreen"),
                    icon: "sparkles.rectangle.stack.fill",
                    isActive: false
                ) {
                    viewModel.onStartScreenCleaning()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.cleanKeyboard"),
                    icon: "keyboard.badge.ellipsis",
                    isActive: viewModel.isKeyboardCleaningActive
                ) {
                    viewModel.onToggleKeyboardCleaning()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.lockScreen"),
                    icon: "lock.fill",
                    isActive: false
                ) {
                    viewModel.onLockScreenNow()
                }
                quickActionTile(
                    title: OmniL10n.tr("console.system.screenSaver"),
                    icon: "sparkles.tv",
                    isActive: false
                ) {
                    viewModel.onStartScreenSaver()
                }
            }

            HStack(spacing: 4) {
                ForEach(OmniSceneProfile.allCases) { profile in
                    let isSelected = (scene.activeSceneProfile == profile)
                    Button {
                        viewModel.onApplySceneProfile(profile)
                    } label: {
                        Text(OmniL10n.tr("profile." + profile.rawValue))
                            .font(.system(size: 9.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3.5)
                            .background(isSelected ? brandAccent.opacity(0.16) : Color.primary.opacity(0.05))
                            .foregroundStyle(isSelected ? brandAccent : .secondary)
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? brandAccent.opacity(0.42) : Color.clear, lineWidth: 0.8)
                            )
                            .clipShape(Capsule())
                            .omniHoverInteractive(isCapsule: true)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if !viewModel.recentColorSwatches.isEmpty {
                HStack(spacing: 5) {
                    Text(OmniL10n.tr("console.system.recentColors"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    ForEach(viewModel.recentColorSwatches.prefix(6)) { swatch in
                        Menu {
                            Button("\(swatch.hexString) (HEX)") {
                                viewModel.onCopyColorSwatchFormat(swatch, .hex)
                            }
                            Button(swatch.rgbString) {
                                viewModel.onCopyColorSwatchFormat(swatch, .rgb)
                            }
                            Button(swatch.hslString) {
                                viewModel.onCopyColorSwatchFormat(swatch, .hsl)
                            }
                            Button("SwiftUI Color") {
                                viewModel.onCopyColorSwatchFormat(swatch, .swiftUI)
                            }
                        } label: {
                            Circle()
                                .fill(Color(red: swatch.color.red, green: swatch.color.green, blue: swatch.color.blue, opacity: swatch.color.alpha))
                                .frame(width: 13, height: 13)
                                .overlay(
                                    Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.7)
                                )
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help(swatch.hexString)
                    }
                    Spacer(minLength: 0)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    private func quickActionTile(
        title: String,
        icon: String,
        isActive: Bool,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 5)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isActive ? brandAccent.opacity(0.16) : Color.primary.opacity(0.05))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(OmniDesign.liquidGlassSheenGradient(colorScheme: colorScheme, prominent: isActive))
                            .opacity(isActive ? 0.75 : 0.45)
                    }
            }
            .foregroundStyle(isActive ? brandAccent : .secondary)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        isActive
                            ? AnyShapeStyle(OmniDesign.liquidGlassRimGradient(colorScheme: colorScheme, tint: brandAccent, emphasized: true))
                            : AnyShapeStyle(Color.primary.opacity(0.08)),
                        lineWidth: isActive ? 0.85 : 0.65
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .omniHoverInteractive(cornerRadius: 7)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 9. 剪贴板历史（半宽）
    var clipboardCard: some View {
        let clipboardPrefs = scene.clipboardPreferences
        let hits = OmniClipboardSearchEngine.search(
            viewModel.clipboardEntries,
            query: clipboardSearchQuery,
            mode: clipboardPrefs.searchMode,
            category: .all,
            showSpecialSymbols: clipboardPrefs.showSpecialSymbols
        )
        let filteredEntries = hits.map(\.entry)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Label(OmniL10n.tr("section.clipboard"), systemImage: "doc.on.clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                if viewModel.isClipboardPaused {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 6, height: 6)
                }
                Spacer(minLength: 4)
                Button {
                    viewModel.onOpenClipboardPanel()
                } label: {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(brandAccent)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("clipboard.panel.openStandalone"))
                if !viewModel.clipboardEntries.isEmpty {
                    let hasUnpinned = viewModel.clipboardEntries.contains { !$0.isPinned }
                    Button(OmniL10n.tr("console.clipboard.clear")) {
                        clipboardSearchQuery = ""
                        viewModel.onClearClipboardEntries(hasUnpinned)
                    }
                    .controlSize(.mini)
                    .fixedSize()
                }
            }
            if !viewModel.clipboardEntries.isEmpty {
                TextField(OmniL10n.tr("console.clipboard.searchPlaceholder"), text: $clipboardSearchQuery)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption2)
            }
            if filteredEntries.isEmpty {
                Text(OmniL10n.tr("console.clipboard.empty"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(filteredEntries.prefix(4)) { entry in
                    HStack(spacing: 4) {
                        Button {
                            viewModel.onCopyClipboardEntry(entry)
                        } label: {
                            HStack(spacing: 4) {
                                if entry.isPinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(brandAccent)
                                } else if clipboardPrefs.showHexColorSwatch, let rgba = entry.hexColor {
                                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                        .fill(Color(red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.5)
                                        )
                                        .frame(width: 9, height: 9)
                                } else if entry.contentKind != .text {
                                    Image(systemName: clipboardEntryKindIcon(entry.contentKind))
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(.secondary)
                                }
                                Text(entry.displayTitle(showSpecialSymbols: clipboardPrefs.showSpecialSymbols))
                                    .font(.system(size: 10.5))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            viewModel.onPinClipboardEntry(entry.id)
                        } label: {
                            Image(systemName: entry.isPinned ? "pin.slash" : "pin")
                                .font(.system(size: 9))
                                .foregroundStyle(entry.isPinned ? brandAccent : .secondary)
                                .frame(width: 16, height: 16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr(entry.isPinned ? "console.clipboard.unpin" : "console.clipboard.pin"))

                        Button {
                            viewModel.onRemoveClipboardEntry(entry.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5))
                                .foregroundStyle(.secondary)
                                .frame(width: 16, height: 16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("console.clipboard.delete"))
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    private func clipboardEntryKindIcon(_ kind: OmniClipboardContentKind) -> String {
        switch kind {
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "doc.on.doc"
        }
    }

    // MARK: 10. 键盘输入法状态与切换（半宽）
    var inputSourceRowCard: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 6) {
                Text(scene.currentInputSourceLabel)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .frame(width: 24, height: 19)
                    .background(brandAccent.opacity(0.18))
                    .foregroundStyle(brandAccent)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(OmniL10n.tr("section.inputSource"))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                } label: {
                    Image(systemName: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(OmniL10n.tr("btn.keyboardSettings"))
                .help(OmniL10n.tr("btn.keyboardSettings"))
            }

            Button {
                viewModel.route = .inputSourceList
            } label: {
                HStack(spacing: 6) {
                    Text(scene.currentInputSourceName)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(OmniL10n.tr("console.inputSource.switchShort"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(brandAccent)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(brandAccent)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(brandAccent.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(brandAccent.opacity(0.22), lineWidth: 0.8)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            let activeRuleCount = scene.appInputSourceRules.filter(\.isEnabled).count
            Text(
                scene.autoSwitchInputSourceEnabled && activeRuleCount > 0
                    ? OmniL10n.trFormat("console.inputSource.autoSwitchSummary", activeRuleCount)
                    : OmniL10n.tr("console.inputSource.subtitle")
            )
                .font(.system(size: 9.5))
                .foregroundStyle(scene.autoSwitchInputSourceEnabled && activeRuleCount > 0 ? brandAccent : .secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    // MARK: 11. 设备性能与健康监测仪表卡片（高密度双环微仪表 + CPU 实时曲线 + 2×2 遥测矩阵）
    var systemVitalsCard: some View {
        let vitals = scene.systemVitals
        let pressureMeta: (text: String, color: Color) = {
            switch vitals.memoryPressure {
            case .normal: return (OmniL10n.tr("console.vitals.pressure.normal"), .green)
            case .warning: return (OmniL10n.tr("console.vitals.pressure.warning"), .orange)
            case .critical: return (OmniL10n.tr("console.vitals.pressure.critical"), .red)
            case .unknown: return (OmniL10n.tr("console.vitals.pressure.unknown"), .secondary)
            }
        }()
        let sparkAccent: Color = vitals.cpuUsagePercent >= 80 ? .red : (vitals.cpuUsagePercent >= 55 ? .orange : brandAccent)

        let totalMem = Double(max(1, vitals.memoryTotalBytes))
        let appFrac = Double(vitals.memoryAppBytes) / totalMem
        let wiredFrac = Double(vitals.memoryWiredBytes) / totalMem
        let compFrac = Double(vitals.memoryCompressedBytes) / totalMem
        let effectiveMemUsedBytes = vitals.effectiveMemoryUsedBytes(includingPurgeable: scene.includesPurgeableInUsedMemory)
        let effectiveMemFrac = vitals.effectiveMemoryUsedFraction(includingPurgeable: scene.includesPurgeableInUsedMemory)
        let usedMemPct = Int((effectiveMemFrac * 100.0).rounded())

        let auxNode: (title: String, value: String, tint: Color) = {
            if let fanRPM = vitals.fanRPMs.first, fanRPM > 0 {
                return ("FAN", String(format: "%.0f RPM", fanRPM), brandAccent)
            }
            if let gpu = vitals.gpuUsagePercent {
                return ("GPU", String(format: "%.0f%%", gpu), brandAccent)
            }
            return (
                OmniL10n.tr("console.vitals.memory"),
                OmniSystemVitalsSnapshot.formatByteSize(effectiveMemUsedBytes),
                pressureMeta.color
            )
        }()

        let telemetryGrid = VStack(spacing: 4) {
            HStack(spacing: 4) {
                powerNodeBox(
                    title: OmniL10n.tr("console.vitals.temp"),
                    watts: vitals.primaryTemperatureCelsius.map { String(format: "%.0f°C", $0) } ?? "--",
                    tint: .orange
                )
                powerNodeBox(
                    title: auxNode.title,
                    watts: auxNode.value,
                    tint: auxNode.tint
                )
            }
            HStack(spacing: 4) {
                let diskEnabled = OmniVitalsCollectorController.shared.flags.diskAndVolumes && vitals.diskTotalBytes > 0
                powerNodeBox(
                    title: OmniL10n.tr("console.vitals.disk"),
                    watts: diskEnabled ? OmniSystemVitalsSnapshot.formatByteSize(vitals.diskAvailableBytes) : "--",
                    tint: (diskEnabled && vitals.diskUsedFraction >= 0.85) ? .red : brandAccent
                )
                powerNodeBox(
                    title: OmniL10n.tr("console.vitals.uptimeShort"),
                    watts: formattedSystemUptime,
                    tint: brandAccent
                )
            }
        }

        let gaugesRow = HStack(spacing: 7) {
            OmniRingGaugeView(
                progress: vitals.cpuUsagePercent / 100.0,
                valueText: String(format: "%.0f%%", vitals.cpuUsagePercent),
                label: OmniL10n.tr("console.vitals.cpu"),
                accentColor: sparkAccent,
                size: scene.panelSizePreset == .wide ? 50 : 52
            )
            OmniMemoryRingGaugeView(
                appFraction: appFrac,
                wiredFraction: wiredFrac,
                compressedFraction: compFrac,
                usedPercentText: "\(usedMemPct)%",
                label: OmniL10n.tr("console.vitals.ringMemLabel"),
                accentColor: brandAccent,
                size: scene.panelSizePreset == .wide ? 50 : 52
            )
            VStack(alignment: .leading, spacing: 3) {
                OmniSparklineView(values: vitals.cpuHistory, accentColor: sparkAccent)
                    .frame(height: 28)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                memoryStackedBar(vitals: vitals)

                HStack(spacing: 6) {
                    vitalsLegendDot(title: OmniL10n.tr("console.vitals.legend.app"), color: brandAccent)
                    vitalsLegendDot(title: OmniL10n.tr("console.vitals.legend.wired"), color: .cyan)
                    vitalsLegendDot(title: OmniL10n.tr("console.vitals.legend.compressed"), color: .orange)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity)
        }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    viewModel.route = .systemVitalsDetails
                    viewModel.onRefreshSystemVitals()
                } label: {
                    HStack(spacing: 6) {
                        Label(OmniL10n.tr("console.vitals.title"), systemImage: "gauge.with.dots.needle.67percent")
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)
                if vitals.loadAverage1m > 0 {
                    Text(String(format: "Load %.2f", vitals.loadAverage1m))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(OmniDesign.glassSecondaryInk(usesLiquidGlass: usesLiquidGlassChrome))
                        .lineLimit(1)
                        .fixedSize()
                }
                Text(pressureMeta.text)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(pressureMeta.color.opacity(0.14))
                    .foregroundStyle(pressureMeta.color)
                    .clipShape(Capsule())
            }

            if scene.panelSizePreset == .wide {
                VStack(alignment: .leading, spacing: 6) {
                    gaugesRow
                    telemetryGrid
                }
            } else {
                HStack(alignment: .center, spacing: 9) {
                    gaugesRow
                        .frame(maxWidth: .infinity)
                    telemetryGrid
                        .frame(width: 174)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
        .onAppear {
            viewModel.onRefreshSystemVitals()
        }
    }

    private func vitalsLegendDot(title: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text(title)
                .font(.system(size: 8.5))
                .foregroundStyle(OmniDesign.glassSecondaryInk(usesLiquidGlass: usesLiquidGlassChrome))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func memoryStackedBar(vitals: OmniSystemVitalsSnapshot) -> some View {
        let total = Double(max(1, vitals.memoryTotalBytes))
        let appFrac = max(0, min(1, Double(vitals.memoryAppBytes) / total))
        let wiredFrac = max(0, min(1 - appFrac, Double(vitals.memoryWiredBytes) / total))
        let compFrac = max(0, min(1 - appFrac - wiredFrac, Double(vitals.memoryCompressedBytes) / total))
        GeometryReader { geo in
            let w = geo.size.width
            HStack(spacing: 1) {
                Rectangle().fill(brandAccent).frame(width: w * CGFloat(appFrac))
                Rectangle().fill(Color.cyan).frame(width: w * CGFloat(wiredFrac))
                Rectangle().fill(Color.orange).frame(width: w * CGFloat(compFrac))
                Spacer(minLength: 0)
            }
            .frame(height: 6)
            .background(Color.primary.opacity(0.08))
            .clipShape(Capsule())
        }
        .frame(height: 6)
    }

    @ViewBuilder
    private var nowPlayingControlStrip: some View {
        let track = scene.nowPlaying
        let trackEnabled = scene.readsRunningMediaTrackInfo
        let titleText: String = {
            if !trackEnabled {
                return OmniL10n.tr("console.audio.nowPlayingEnableHint")
            }
            if track.hasMetadata {
                return track.artist.isEmpty ? track.title : "\(track.title) · \(track.artist)"
            }
            return OmniL10n.tr("console.audio.nowPlayingIdle")
        }()

        HStack(spacing: 8) {
            Button {
                viewModel.route = .nowPlayingDetails
                if scene.readsRunningMediaTrackInfo {
                    viewModel.onRefreshNowPlayingNow()
                }
            } label: {
                HStack(spacing: 6) {
                    let symbolName: String = {
                        if !trackEnabled || !track.hasMetadata {
                            return "play.tv"
                        }
                        return track.isVideoPlatform ? "play.circle.fill" : "music.note"
                    }()
                    Image(systemName: symbolName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(track.isPlaying ? Color.green : brandAccent)
                    Text(titleText)
                        .font(.system(size: 11, weight: (trackEnabled && track.hasMetadata) ? .semibold : .medium))
                        .foregroundStyle((trackEnabled && track.hasMetadata) ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if trackEnabled && track.hasMetadata && !track.playerName.isEmpty {
                        Text(track.playerName)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(brandAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(brandAccent.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            if !trackEnabled {
                Button {
                    viewModel.onUpdateReadsRunningMediaTrackInfo(true)
                } label: {
                    Text(OmniL10n.tr("console.audio.btn.enableTrackSync"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(brandAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(brandAccent.opacity(colorScheme == .dark ? 0.16 : 0.11)))
                        .overlay(Capsule().strokeBorder(brandAccent.opacity(0.32), lineWidth: 0.7))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 4) {
                mediaControlButton("backward.fill", help: OmniL10n.tr("console.audio.media.prev")) {
                    viewModel.onSendMediaControl(.previous)
                }
                mediaControlButton(track.isPlaying ? "pause.fill" : "play.fill", help: OmniL10n.tr("console.audio.media.playPause"), highlighted: true) {
                    viewModel.onSendMediaControl(.playPause)
                }
                mediaControlButton("forward.fill", help: OmniL10n.tr("console.audio.media.next")) {
                    viewModel.onSendMediaControl(.next)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func mediaControlButton(
        _ systemImage: String,
        help: String,
        highlighted: Bool = false,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(highlighted ? brandAccent : Color.primary.opacity(0.84))
                .frame(width: 24, height: 22)
                .background(
                    Capsule()
                        .fill(highlighted ? brandAccent.opacity(colorScheme == .dark ? 0.18 : 0.12) : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func iconName(for kind: OmniPeripheralInfo.PeripheralKind) -> String {
        switch kind {
        case .airPods: return "airpodspro"
        case .headphones: return "headphones"
        case .keyboard: return "keyboard"
        case .mouse: return "magicmouse"
        case .trackpad: return "rectangle.and.hand.point.up.left"
        case .watch: return "applewatch"
        case .phone: return "iphone"
        case .generic: return "dot.radiowaves.left.and.right"
        }
    }
}
#endif
