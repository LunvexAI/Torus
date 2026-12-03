import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

/// OmniConsoleView 主控制台：冷杉翠绿 Bento Cockpit 双列驾驶舱 + 二级钻取与快捷定制
@MainActor
public struct OmniConsoleView: View {
    public enum ConsoleTab: String, CaseIterable {
        case dashboard
        case slotAndSettings

        @MainActor
        public var title: String {
            switch self {
            case .dashboard: return OmniL10n.tr("console.tab.dashboard")
            case .slotAndSettings: return OmniL10n.tr("console.tab.slotAndSettings")
            }
        }
    }

    public enum SectionFilter: String, CaseIterable, Identifiable {
        case all
        case controls
        case monitoring
        case tools

        public var id: String { rawValue }

        @MainActor
        public var title: String {
            switch self {
            case .all: return OmniL10n.tr("console.filter.all")
            case .controls: return OmniL10n.tr("console.filter.controls")
            case .monitoring: return OmniL10n.tr("console.filter.monitoring")
            case .tools: return OmniL10n.tr("console.filter.tools")
            }
        }

        public func includes(_ section: OmniPopupSection) -> Bool {
            switch self {
            case .all:
                return true
            case .controls:
                return section == .awake || section == .volume || section == .audioInput || section == .inputSource || section == .systemControls
            case .monitoring:
                return section == .battery || section == .systemVitals || section == .network || section == .vpn || section == .bluetooth
            case .tools:
                return section == .clipboard || section == .systemControls || section == .inputSource
            }
        }
    }

    @ObservedObject public var viewModel: OmniConsoleViewModel

    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Namespace private var tabGlassNamespace
    @Namespace private var filterGlassNamespace
    @State var showingWiFiPowerOffConfirmation = false
    @State var showingBluetoothPowerOffConfirmation = false
    @State var pendingDisconnectInputPeripheral: OmniPeripheralInfo? = nil

    @State var localDraggingVolume: Double? = nil
    @State var localDraggingInputVolume: Double? = nil
    @State var localDraggingBuiltinBrightness: Double? = nil
    @State var localDraggingDDC: [UInt32: Double] = [:]
    @State var localDraggingDDCVolume: [UInt32: Double] = [:]
    @State var showsSoftwareDimmingDisplays: Set<UInt32> = []
    @State var copiedIPFeedback = false
    @State var copyIPResetTask: Task<Void, Never>? = nil
    @State var btExpanded = false
    @State var appearanceMode: OmniSystemAppearance = OmniSystemAppearance.current()
    @State var clipboardSearchQuery: String = ""
    @State var sectionFilter: SectionFilter = .all

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    var scene: OmniSceneState { viewModel.scene }
    var brandAccent: Color { OmniDesign.accent(for: scene.accentTheme, colorScheme: colorScheme) }
    var brandContrast: Color { OmniDesign.accentContrast(for: scene.accentTheme, colorScheme: colorScheme) }
    var sliderAccent: Color {
        if let custom = OmniHexColor.components(from: scene.customIconColors.panelSliderHex) {
            return Color(.sRGB, red: custom.red, green: custom.green, blue: custom.blue, opacity: 1.0)
        }
        return brandAccent
    }
    var audioAccentColor: Color {
        if scene.isMuted { return .red }
        guard scene.isBluetoothAudioOutputActive else { return sliderAccent }
        switch scene.bluetoothVolumeTintMode {
        case .systemBlue: return .blue
        case .accentTheme, .monochrome: return sliderAccent
        }
    }

    /// 实际渲染顺序 = 全序 - 隐藏集合
    var orderedVisibleSections: [OmniPopupSection] {
        let order = OmniPopupSectionOrder.normalized(OmniPopupSectionOrder.rawValues(scene.popupSectionOrder))
        let enabled = Set(scene.enabledPopupSections)
        return OmniPopupSectionOrder.visible(order, hidden: Set(OmniPopupSection.allCases).subtracting(enabled))
    }

    var wifiNamesAuthorized: Bool {
        scene.wifiScanState.locationAuthorization.isUsableForWiFiScan
    }

    var formattedBatteryRemaining: String? {
        guard let minutes = scene.remainingMinutesEstimate, minutes > 0, minutes < 6_000 else {
            return nil
        }
        let hours = minutes / 60
        let rest = minutes % 60
        if hours > 0 {
            return OmniL10n.trFormat("console.battery.remaining.hoursMinutes", hours, rest)
        }
        return OmniL10n.trFormat("console.battery.remaining.minutes", rest)
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            if let toast = viewModel.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(brandAccent)
                    Text(toast)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(brandAccent.opacity(0.14))
            }
            OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)

            Group {
                switch viewModel.route {
                case .summary:
                    if viewModel.selectedTab == .dashboard {
                        ScrollView(.vertical, showsIndicators: true) {
                            VStack(spacing: OmniDesign.cardSpacing) {
                                telemetryHeroStrip
                                sectionFilterStrip
                                bentoGridRows
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                        }
                        .omniSoftScrollEdge(.vertical)
                        .scrollBounceBehavior(.basedOnSize)
                    } else {
                        ScrollView(.vertical, showsIndicators: true) {
                            quickCustomizeView
                                .padding(10)
                        }
                        .omniSoftScrollEdge(.vertical)
                        .scrollBounceBehavior(.basedOnSize)
                    }
                case .batteryDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        batteryDetailsDrilldownView
                            .padding(12)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .wifiDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        wifiDetailsDrilldownView
                            .padding(12)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .ethernetDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        ethernetDetailsDrilldownView
                            .padding(12)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .audioDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        audioDetailsDrilldownView
                            .padding(12)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .inputSourceList:
                    ScrollView(.vertical, showsIndicators: true) {
                        inputSourceDrilldownView
                            .padding(12)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .systemVitalsDetails:
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: true) {
                            systemVitalsDrilldownView
                                .padding(12)
                        }
                        .omniSoftScrollEdge(.vertical)
                        .scrollBounceBehavior(.basedOnSize)
                        .onAppear {
                            if let section = viewModel.vitalsFocusSection {
                                proxy.scrollTo(section, anchor: .top)
                            }
                        }
                        .onChange(of: viewModel.vitalsFocusToken) { _, _ in
                            if let section = viewModel.vitalsFocusSection {
                                withAnimation(.smooth(duration: 0.22)) {
                                    proxy.scrollTo(section, anchor: .top)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)
            footerBar
                .fixedSize(horizontal: false, vertical: true)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: viewModel.panelWidth, height: viewModel.panelHeight)
        .modifier(OmniWindowGlass(cornerRadius: OmniDesign.panelCornerRadius))
        .background {
            OmniPanelBackdrop(
                cornerRadius: OmniDesign.panelCornerRadius,
                theme: scene.accentTheme,
                backdropStyle: scene.panelBackdropStyle
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: OmniDesign.panelCornerRadius, style: .continuous))
        .omniPanelRim(cornerRadius: OmniDesign.panelCornerRadius, backdropStyle: scene.panelBackdropStyle)
        .tint(brandAccent)
        .alert(
            OmniL10n.tr("console.drill.wifi.powerOffConfirm.title"),
            isPresented: $showingWiFiPowerOffConfirmation
        ) {
            Button(OmniL10n.tr("console.drill.wifi.powerOffConfirm.btn.cancel"), role: .cancel) {}
            Button(OmniL10n.tr("console.drill.wifi.powerOffConfirm.btn.turnOff"), role: .destructive) {
                viewModel.onToggleWiFiPower(false)
            }
        } message: {
            Text(OmniL10n.tr("console.drill.wifi.powerOffConfirm.message"))
        }
    }

    @ViewBuilder
    private var bentoGridRows: some View {
        let filtered = orderedVisibleSections.filter { sectionFilter.includes($0) }
        if scene.panelSizePreset == .wide {
            let split = OmniWideColumnSplitter.split(filtered)
            if !split.left.isEmpty && !split.right.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    VStack(spacing: 7) {
                        ForEach(split.left) { section in
                            sectionCard(for: section)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 7) {
                        ForEach(split.right) { section in
                            sectionCard(for: section)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                packedBentoRows(filtered)
            }
        } else {
            packedBentoRows(filtered)
        }
    }

    @ViewBuilder
    private func packedBentoRows(_ sections: [OmniPopupSection]) -> some View {
        let rows = OmniBentoRowPacker.pack(sections)
        ForEach(rows) { row in
            switch row {
            case .full(let section):
                sectionCard(for: section)
            case .pair(let left, let right):
                HStack(alignment: .top, spacing: OmniDesign.cardSpacing) {
                    sectionCard(for: left)
                    sectionCard(for: right)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func sectionCard(for section: OmniPopupSection) -> some View {
        switch section {
        case .awake: awakeCard
        case .battery: powerCard
        case .network: networkCard
        case .vpn: vpnAndProxyCard
        case .bluetooth: peripheralsCard
        case .volume: audioAndDDCCard
        case .audioInput: audioInputCard
        case .inputSource: inputSourceRowCard
        case .systemControls: systemControlsCard
        case .clipboard: clipboardCard
        case .systemVitals: systemVitalsCard
        }
    }

    // MARK: - 顶部 4 格 Live Telemetry Hero 条
    private var telemetryHeroStrip: some View {
        let batPct: String = scene.isInternalBatteryPresent
            ? "\(Int((scene.batteryLevel * 100).rounded()))%"
            : (scene.wattage.map { String(format: "%.1f W", $0) } ?? "AC")
        let batSub: String = {
            if !scene.isInternalBatteryPresent {
                if let flow = scene.powerFlow {
                    return String(format: "IN %.1f W", flow.adapterInputWatts)
                }
                return OmniL10n.tr("console.battery.status.acPower")
            }
            if let watts = scene.wattage {
                return String(format: "%.1f W", watts)
            }
            return scene.isCharging
                ? OmniL10n.tr("console.battery.status.charging")
                : (scene.isPluggedIn ? OmniL10n.tr("console.battery.status.acPower") : OmniL10n.tr("console.battery.status.discharging"))
        }()
        let batAccent: Color = (scene.isInternalBatteryPresent && scene.isCharging) ? .green : brandAccent

        let vitals = scene.systemVitals
        let cpuVal = vitals.isSupported ? "\(Int(vitals.cpuUsagePercent.rounded()))%" : "--"
        let cpuSub: String = {
            if let temp = vitals.primaryTemperatureCelsius {
                return String(format: "%.0f°C · %@", temp, OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryUsedBytes))
            }
            return vitals.memoryTotalBytes > 0 ? OmniSystemVitalsSnapshot.formatByteSize(vitals.memoryUsedBytes) : "--"
        }()

        let netOnline = scene.activeInterfaceType != .disconnected && (scene.activeInterfaceType != .wifi || scene.wifiPowerOn)
        let netVal = netOnline ? "\(OmniNetworkThroughput.formatHumanReadable(viewModel.liveBytesInPerSec))/s" : OmniL10n.tr("console.hero.offline")
        let netSub: String = {
            if !netOnline { return scene.activeInterfaceName }
            let baseName = scene.ssid ?? scene.activeInterfaceName
            return scene.isVPNConnected ? "\(baseName) · VPN" : baseName
        }()

        let audioVal = scene.isMuted ? OmniL10n.tr("console.audio.muted") : "\(Int((scene.masterVolume * 100).rounded()))%"
        let audioSub = scene.isInputMuted
            ? "\(scene.currentOutputDeviceName) · \(OmniL10n.tr("console.hero.micMuted"))"
            : scene.currentOutputDeviceName

        return HStack(spacing: OmniDesign.cardSpacing) {
            telemetryHeroCell(
                title: OmniL10n.tr("console.hero.power"),
                value: batPct,
                subtitle: batSub,
                accent: batAccent
            ) {
                viewModel.route = .batteryDetails
            }
            telemetryHeroCell(
                title: OmniL10n.tr("console.hero.vitals"),
                value: cpuVal,
                subtitle: cpuSub,
                accent: vitals.cpuUsagePercent >= 80 ? .red : brandAccent
            ) {
                viewModel.route = .systemVitalsDetails
                viewModel.onRefreshSystemVitals()
            }
            telemetryHeroCell(
                title: OmniL10n.tr("console.hero.network"),
                value: netVal,
                subtitle: netSub,
                accent: netOnline ? brandAccent : .secondary
            ) {
                if scene.activeInterfaceType == .ethernet {
                    viewModel.route = .ethernetDetails
                } else {
                    viewModel.onScanWiFiNetworks()
                    viewModel.route = .wifiDetails
                }
            }
            telemetryHeroCell(
                title: OmniL10n.tr("console.hero.audio"),
                value: audioVal,
                subtitle: audioSub,
                accent: audioAccentColor
            ) {
                viewModel.route = .audioDetails
            }
        }
    }

    private func telemetryHeroCell(
        title: String,
        value: String,
        subtitle: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Text(title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                Text(value)
                    .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .omniGlassCard(cornerRadius: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var sectionFilterStrip: some View {
        let pillFill: Color = colorScheme == .dark ? Color.white.opacity(0.19) : .white
        let pillStroke: Color = brandAccent.opacity(colorScheme == .dark ? 0.45 : 0.34)
        let pillShadow: Color = Color.black.opacity(colorScheme == .dark ? 0.26 : 0.11)

        return HStack(spacing: 4) {
            ForEach(SectionFilter.allCases) { filter in
                let selected = (sectionFilter == filter)
                Button {
                    sectionFilter = filter
                } label: {
                    Text(filter.title)
                        .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .frame(maxWidth: .infinity)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(pillFill)
                                    .overlay(Capsule().strokeBorder(pillStroke, lineWidth: 0.9))
                                    .shadow(color: pillShadow, radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "sectionFilterActive", in: filterGlassNamespace)
                            }
                        }
                        .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.68))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.085), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
        .animation(.smooth(duration: 0.22), value: sectionFilter)
    }

    // MARK: - 顶部驾驶舱悬浮 Liquid Glass 导航栏
    private var headerBar: some View {
        HStack(spacing: 8) {
            if viewModel.route != .summary {
                Button {
                    viewModel.route = .summary
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11.5, weight: .bold))
                        Text(OmniL10n.tr("console.backToSummary"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .omniGlassActionButton(prominent: false)
                .controlSize(.small)
            } else {
                HStack(spacing: 6) {
                    OmniBrandMark(size: 20, isActive: scene.isAwakeEngaged, theme: scene.accentTheme)
                    Text(OmniL10n.tr("app.brandName"))
                        .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text(OmniL10n.tr("console.cockpit.badge"))
                        .font(.system(size: 9, weight: .bold).monospaced())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(brandAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(brandAccent.opacity(0.14))
                        .overlay(Capsule().strokeBorder(brandAccent.opacity(0.32), lineWidth: 0.75))
                        .clipShape(Capsule())
                }
            }

            Spacer(minLength: 4)

            let tabPillFill: Color = colorScheme == .dark ? Color.white.opacity(0.19) : .white
            let tabPillStroke: Color = brandAccent.opacity(colorScheme == .dark ? 0.45 : 0.34)
            let tabPillShadow: Color = Color.black.opacity(colorScheme == .dark ? 0.26 : 0.11)

            HStack(spacing: 6) {
                if viewModel.route == .summary {
                    HStack(spacing: 2.5) {
                        ForEach(ConsoleTab.allCases, id: \.self) { tab in
                            let sel = (viewModel.selectedTab == tab)
                            Button {
                                viewModel.selectedTab = tab
                            } label: {
                                Text(tab.title)
                                    .font(.system(size: 10.5, weight: sel ? .semibold : .medium))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .background {
                                        if sel {
                                            Capsule()
                                                .fill(tabPillFill)
                                                .overlay(Capsule().strokeBorder(tabPillStroke, lineWidth: 0.9))
                                                .shadow(color: tabPillShadow, radius: 2, y: 1)
                                                .matchedGeometryEffect(id: "consoleTabActive", in: tabGlassNamespace)
                                        }
                                    }
                                    .foregroundStyle(sel ? Color.primary : Color.primary.opacity(0.68))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065)))
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.085), lineWidth: 0.8)
                            .allowsHitTesting(false)
                    )
                    .animation(.smooth(duration: 0.22), value: viewModel.selectedTab)
                }

                OmniGlassControlGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        Button {
                            viewModel.onToggleInputMute()
                        } label: {
                            Image(systemName: scene.isInputMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(scene.isInputMuted ? Color.red : Color.primary.opacity(0.84))
                                .frame(width: 28, height: 28)
                                .omniGlassCapsule(
                                    tint: scene.isInputMuted ? Color.red.opacity(0.18) : nil,
                                    interactive: true,
                                    fallbackFillOpacity: 0.08
                                )
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("console.quickAction.micMute"))

                        Button {
                            viewModel.onOpenSettingsWindow(nil)
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.84))
                                .frame(width: 28, height: 28)
                                .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(OmniL10n.tr("console.footer.settings"))
                        .help(OmniL10n.tr("console.footer.settings"))
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    // MARK: - 底部悬浮玻璃操作栏
    private var footerBar: some View {
        OmniGlassControlGroup(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    viewModel.onOpenSettingsWindow(nil)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11, weight: .semibold))
                        Text(OmniL10n.tr("console.footer.settings"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
                .buttonStyle(OmniFooterActionButtonStyle(isPrimary: true, accent: brandAccent))
                .keyboardShortcut(",", modifiers: .command)

                Spacer(minLength: 4)

                Button {
                    viewModel.onOpenIconGuideWindow()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "book.circle")
                            .font(.system(size: 11, weight: .medium))
                        Text(OmniL10n.tr("console.footer.iconGuide"))
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .buttonStyle(OmniFooterActionButtonStyle(isPrimary: false, accent: brandAccent))

                Spacer(minLength: 4)

                Button {
                    viewModel.onQuitApp()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "power")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(OmniL10n.tr("console.footer.quit"))
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .buttonStyle(OmniFooterActionButtonStyle(isPrimary: false, accent: brandAccent))
                .keyboardShortcut("q", modifiers: .command)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct OmniFooterActionButtonStyle: ButtonStyle {
    let isPrimary: Bool
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        OmniFooterActionButtonBody(configuration: configuration, isPrimary: isPrimary, accent: accent)
    }

    private struct OmniFooterActionButtonBody: View {
        let configuration: Configuration
        let isPrimary: Bool
        let accent: Color
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @State private var isHovered = false

        var body: some View {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *), !reduceTransparency {
                configuration.label
                    .foregroundStyle(isPrimary || isHovered || configuration.isPressed ? Color.primary : Color.primary.opacity(0.86))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .frame(minHeight: 28)
                    .glassEffect(
                        .regular
                            .tint(isPrimary ? accent.opacity(colorScheme == .dark ? 0.22 : 0.14) : nil)
                            .interactive(),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isPrimary
                                    ? accent.opacity(0.32)
                                    : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10),
                                lineWidth: 0.75
                            )
                            .allowsHitTesting(false)
                    )
                    .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
                    .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
                    .onHover { hovering in
                        isHovered = hovering
                    }
            } else {
                legacyBody
            }
            #else
            legacyBody
            #endif
        }

        private var legacyBody: some View {
            configuration.label
                .foregroundStyle(
                    isPrimary ? accent : (isHovered || configuration.isPressed ? Color.primary : Color.primary.opacity(0.84))
                )
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(minHeight: 28)
                .background(
                    Capsule()
                        .fill(
                            configuration.isPressed
                                ? Color.primary.opacity(0.14)
                                : (isHovered ? Color.primary.opacity(0.07) : Color.primary.opacity(0.001))
                        )
                )
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
                .onHover { hovering in
                    isHovered = hovering
                }
        }
    }
}
#endif
