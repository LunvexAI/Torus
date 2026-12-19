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

    public enum VitalsDrilldownTab: String, CaseIterable, Identifiable {
        case hardware
        case startupItems
        public var id: String { rawValue }
    }

    @ObservedObject public var viewModel: OmniConsoleViewModel
    @ObservedObject private var updater = OmniUpdaterController.shared

    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.omniPanelBackdropStyle) var panelBackdropStyle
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
    @State var vitalsDrilldownTab: VitalsDrilldownTab = .hardware
    @State var wifiPasswordInput: String = ""
    @State var isCommandPalettePresented = false
    @State var commandQuery: String = ""
    @State var highlightedCommandIndex: Int = 0
    @State var aiCommandPreviewActions: [OmniCommandAction] = []
    @State var aiCommandPreviewSummary: String? = nil
    @State var isParsingAICommand: Bool = false
    @State var draftPluginValue: String = ""
    @FocusState var isCommandInputFocused: Bool

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    var scene: OmniSceneState { viewModel.scene }
    var brandAccent: Color {
        OmniDesign.accent(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }
    var brandContrast: Color {
        OmniDesign.accentContrast(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }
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

    var usesLiquidGlassChrome: Bool {
        OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: scene.panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )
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
        let usesSmokedDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: scene.panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )
        return VStack(spacing: 0) {
            headerBar
            if isCommandPalettePresented {
                OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)
                commandPaletteDrawer
            }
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
                                smartSceneQuickSwitchBar
                                upcomingMeetingLiveBanner
                                privacyHardwareLiveBanner
                                focusTimerLiveBanner
                                telemetryHeroStrip
                                sectionFilterStrip
                                bentoGridRows
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                        }
                        .background(Color.black.opacity(0.001))
                        .omniSoftScrollEdge(.vertical)
                        .scrollBounceBehavior(.basedOnSize)
                    } else {
                        ScrollView(.vertical, showsIndicators: true) {
                            quickCustomizeView
                                .padding(10)
                        }
                        .background(Color.black.opacity(0.001))
                        .omniSoftScrollEdge(.vertical)
                        .scrollBounceBehavior(.basedOnSize)
                    }
                case .batteryDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        batteryDetailsDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .wifiDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        wifiDetailsDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .ethernetDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        ethernetDetailsDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .audioDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        audioDetailsDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .nowPlayingDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        nowPlayingDetailsDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .workBreakDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        OmniWorkBreakDetailsView(
                            accentTheme: scene.accentTheme,
                            visualTheme: scene.visualTheme,
                            onOpenFullSettings: {
                                viewModel.navigateToSettings(
                                    channel: .automationAndAI,
                                    segmentID: OmniSettingsAutomationAISegment.workBreak.rawValue
                                )
                                viewModel.onOpenSettingsWindow(.automationAndAI)
                            }
                        )
                        .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .inputSourceList:
                    ScrollView(.vertical, showsIndicators: true) {
                        inputSourceDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                case .systemVitalsDetails:
                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: true) {
                            systemVitalsDrilldownView
                                .padding(12)
                        }
                        .background(Color.black.opacity(0.001))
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
                case .pluginDetails:
                    ScrollView(.vertical, showsIndicators: true) {
                        pluginDetailsDrilldownView
                            .padding(12)
                    }
                    .background(Color.black.opacity(0.001))
                    .omniSoftScrollEdge(.vertical)
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)
            footerBar
                .fixedSize(horizontal: false, vertical: true)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: viewModel.panelWidth, height: viewModel.panelHeight)
        .background {
            Button("") {
                isCommandPalettePresented.toggle()
                if isCommandPalettePresented {
                    isCommandInputFocused = true
                } else {
                    closeCommandPalette()
                }
            }
            .keyboardShortcut("k", modifiers: .command)
            .opacity(0)
            .frame(width: 0, height: 0)
        }
        .modifier(OmniWindowGlass(cornerRadius: OmniDesign.panelCornerRadius))
        .background {
            OmniPanelBackdrop(
                cornerRadius: OmniDesign.panelCornerRadius,
                theme: scene.accentTheme,
                visualTheme: scene.visualTheme,
                backdropStyle: scene.panelBackdropStyle,
                glassIntensity: scene.liquidGlassIntensity
            )
        }
        .omniSolidBackdropClip(
            cornerRadius: OmniDesign.panelCornerRadius,
            enabled: scene.panelBackdropStyle == .solid || reduceTransparency
        )
        .omniPanelRim(cornerRadius: OmniDesign.panelCornerRadius, backdropStyle: scene.panelBackdropStyle)
        .environment(\.omniVisualTheme, scene.visualTheme)
        .environment(\.omniLiquidGlassIntensity, scene.liquidGlassIntensity)
        .environment(\.omniPanelBackdropStyle, scene.panelBackdropStyle)
        .preferredColorScheme(usesSmokedDarkGlass ? .dark : nil)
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

    @ViewBuilder
    private var upcomingMeetingLiveBanner: some View {
        if scene.showsUpcomingMeetings, let nextMeeting = scene.upcomingMeetings.first {
            let now = viewModel.focusTimerNow
            let mins = nextMeeting.minutesUntilStart(at: now)
            let isOngoing = nextMeeting.isOngoing(at: now)
            let timeBadge: String = {
                if isOngoing {
                    return OmniL10n.tr("calendar.meeting.ongoing")
                }
                if mins <= 0 {
                    return OmniL10n.tr("calendar.meeting.startingNow")
                }
                return OmniL10n.trFormat("calendar.meeting.inMinutes", mins)
            }()
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(nextMeeting.isImminent(at: now) ? .orange : brandAccent)

                VStack(alignment: .leading, spacing: 1) {
                    Text(nextMeeting.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                    Text("\(timeBadge) · \(nextMeeting.calendarTitle)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if nextMeeting.meetingURL != nil {
                    Button {
                        viewModel.onJoinMeeting(nextMeeting)
                    } label: {
                        Text(OmniL10n.tr("calendar.meeting.joinNow"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(brandAccent, in: Capsule())
                            .foregroundStyle(brandContrast)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .omniGlassCard(cornerRadius: 12, tint: nextMeeting.isImminent(at: now) ? .orange : brandAccent)
        }
    }

    @ViewBuilder
    private var privacyHardwareLiveBanner: some View {
        let privacy = scene.privacyState
        if privacy.isAnyActive {
            HStack(spacing: 8) {
                if privacy.isCameraInUse {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Image(systemName: "video.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.green)
                        Text(privacy.activeCameraName ?? OmniL10n.tr("privacy.cameraActive"))
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.green.opacity(0.12), in: Capsule())
                }
                if privacy.isMicrophoneInUse {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 6, height: 6)
                        Image(systemName: scene.isInputMuted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(scene.isInputMuted ? .red : .orange)
                        Text(privacy.activeMicrophoneName ?? OmniL10n.tr("privacy.micActive"))
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background((scene.isInputMuted ? Color.red : Color.orange).opacity(0.12), in: Capsule())
                }
                Spacer(minLength: 4)
                if privacy.isMicrophoneInUse {
                    Button {
                        viewModel.onToggleInputMute()
                    } label: {
                        Text(OmniL10n.tr(scene.isInputMuted ? "privacy.unmuteMic" : "privacy.muteMic"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background((scene.isInputMuted ? brandAccent : Color.red).opacity(0.14), in: Capsule())
                            .foregroundStyle(scene.isInputMuted ? brandAccent : Color.red)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .omniGlassCard(cornerRadius: 12, tint: privacy.isCameraInUse ? .green : .orange)
        }
    }

    @ViewBuilder
    private var focusTimerLiveBanner: some View {
        let timer = scene.focusTimer
        if timer.isActive || timer.phase == .completed {
            let now = viewModel.focusTimerNow
            let isPaused = (timer.phase == .paused)
            let isCompleted = (timer.phase == .completed)
            let isBreak = (timer.mode == .pomodoro && timer.isBreakPhase)
            let tint: Color = isCompleted ? .green : (isBreak ? .teal : (isPaused ? .orange : brandAccent))

            HStack(spacing: 8) {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : (isBreak ? "cup.and.saucer.fill" : (isPaused ? "pause.circle.fill" : "timer")))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(
                            timer.mode == .pomodoro
                                ? OmniL10n.tr(timer.isBreakPhase ? "console.pomodoro.breakTitle" : "console.pomodoro.workTitle")
                                : OmniL10n.tr("console.focusTimer.title")
                        )
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(isCompleted ? OmniL10n.tr("console.focusTimer.doneShort") : timer.formattedRemaining(at: now))
                            .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(tint)
                        if timer.completedSessions > 0 {
                            Text(OmniL10n.trFormat("console.pomodoro.roundBadge", timer.completedSessions))
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(tint.opacity(0.14), in: Capsule())
                                .foregroundStyle(tint)
                        }
                        if isPaused {
                            Text(OmniL10n.tr("console.focusTimer.pausedShort"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.orange.opacity(0.16), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                    }

                    ProgressView(value: timer.progress(at: now))
                        .tint(tint)
                        .controlSize(.mini)
                }

                Spacer(minLength: 4)

                if !isCompleted {
                    Button {
                        viewModel.onToggleFocusTimerMenuBarBadge(!timer.showsInMenuBar)
                    } label: {
                        Image(systemName: timer.showsInMenuBar ? "menubar.rectangle" : "eye.slash")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(timer.showsInMenuBar ? tint : .secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(0.07), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr("console.focusTimer.menuBarBadge"))

                    if timer.mode == .pomodoro {
                        Button {
                            viewModel.onAdvancePomodoroPhase()
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(tint)
                                .frame(width: 22, height: 22)
                                .background(tint.opacity(0.12), in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("console.pomodoro.nextPhase"))
                    }

                    Button {
                        viewModel.onToggleFocusTimerPause()
                    } label: {
                        Image(systemName: isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(tint)
                            .frame(width: 24, height: 22)
                            .background(tint.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr(isPaused ? "console.focusTimer.resume" : "console.focusTimer.pause"))

                    Button {
                        viewModel.onExtendFocusTimer(5)
                    } label: {
                        Text("+5m")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.07), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(OmniL10n.tr("console.focusTimer.extend5m"))
                }

                Button {
                    viewModel.onStopFocusTimer()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.07), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("console.focusTimer.stop"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .omniGlassCard(cornerRadius: 12, tint: tint, emphasized: isCompleted || !isPaused)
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
        let netVal = netOnline ? OmniNetworkThroughput.formatSpeed(viewModel.liveBytesInPerSec, style: scene.speedUnitStyle) : OmniL10n.tr("console.hero.offline")
        let netSub: String = {
            if !netOnline { return scene.activeInterfaceName }
            let baseName = scene.ssid ?? scene.localIPAddress ?? scene.activeInterfaceName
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
        let usesGlass = usesLiquidGlassChrome
        let primaryInk = OmniDesign.glassPrimaryInk(usesLiquidGlass: usesGlass)
        let secondaryInk = OmniDesign.glassSecondaryInk(usesLiquidGlass: usesGlass)
        let heroValueColor: Color = {
            if usesGlass {
                return (accent == .red || accent == .green) ? accent : primaryInk
            }
            return accent
        }()
        return Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Text(title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(usesGlass ? Color.white.opacity(0.55) : Color.secondary.opacity(0.65))
                }
                Text(value)
                    .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(heroValueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundStyle(secondaryInk)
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
        OmniSegmentedControl(
            selection: $sectionFilter,
            options: SectionFilter.allCases.map {
                OmniSegmentedControl.Option(value: $0, title: $0.title)
            },
            theme: scene.accentTheme,
            compact: true
        )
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

            let neutralIconInk = OmniDesign.readableGlassInk(colorScheme: colorScheme)

            HStack(spacing: 6) {
                if viewModel.route == .summary {
                    OmniSegmentedControl(
                        selection: $viewModel.selectedTab,
                        options: ConsoleTab.allCases.map {
                            OmniSegmentedControl.Option(value: $0, title: $0.title)
                        },
                        theme: scene.accentTheme,
                        compact: true
                    )
                    .frame(width: 152)
                }

                OmniGlassControlGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        Button {
                            isCommandPalettePresented.toggle()
                            if isCommandPalettePresented {
                                isCommandInputFocused = true
                            } else {
                                closeCommandPalette()
                            }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(
                                    isCommandPalettePresented
                                        ? OmniDesign.readableGlassInk(colorScheme: colorScheme, accentTint: brandAccent)
                                        : neutralIconInk
                                )
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                                .omniGlassCapsule(
                                    tint: isCommandPalettePresented ? brandAccent.opacity(0.18) : nil,
                                    interactive: true,
                                    fallbackFillOpacity: 0.08
                                )
                                .omniHoverInteractive(isCapsule: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(OmniL10n.tr("console.cmd.tooltip"))
                        .help(OmniL10n.tr("console.cmd.tooltip"))

                        Button {
                            viewModel.onOpenClipboardPanel()
                        } label: {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(neutralIconInk)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                                .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                                .omniHoverInteractive(isCapsule: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(OmniL10n.tr("clipboard.panel.openStandalone"))
                        .help(OmniL10n.tr("clipboard.panel.openStandalone"))

                        Button {
                            viewModel.onToggleInputMute()
                        } label: {
                            Image(systemName: scene.isInputMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(
                                    scene.isInputMuted
                                        ? OmniDesign.readableGlassInk(colorScheme: colorScheme, accentTint: .red)
                                        : neutralIconInk
                                )
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                                .omniGlassCapsule(
                                    tint: scene.isInputMuted ? Color.red.opacity(0.18) : nil,
                                    interactive: true,
                                    fallbackFillOpacity: 0.08
                                )
                                .omniHoverInteractive(isCapsule: true)
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("console.quickAction.micMute"))

                        Button {
                            viewModel.onOpenSettingsWindow(nil)
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(neutralIconInk)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                                .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                                .omniHoverInteractive(isCapsule: true)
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

                if updater.showsUpdateBanner, let update = updater.availableUpdate {
                    Spacer(minLength: 4)
                    Button {
                        viewModel.onOpenUpdateSheet()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(brandAccent)
                            Text("v\(update.latestVersion)")
                                .font(.system(size: 11, weight: .semibold))
                        }
                    }
                    .buttonStyle(OmniFooterActionButtonStyle(isPrimary: true, accent: brandAccent))
                    .help(OmniL10n.trFormat("settings.updater.status.updateAvailable", update.latestVersion))
                }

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
        @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
        @State private var isHovered = false

        var body: some View {
            let usesLiveGlass = (panelBackdropStyle == .glass && !reduceTransparency)
            let dark = (colorScheme == .dark)
            let resolvedInk = OmniDesign.readableGlassInk(
                colorScheme: colorScheme,
                accentTint: isPrimary ? accent : nil,
                prominent: isPrimary
            )
            let glassTint: Color = {
                if isPrimary {
                    return accent.opacity(dark ? 0.80 : 0.88)
                }
                return dark ? Color.white.opacity(0.05) : Color.black.opacity(0.045)
            }()

            #if compiler(>=6.2)
            if #available(macOS 26.0, *), usesLiveGlass {
                configuration.label
                    .fontWeight(isPrimary ? .semibold : .medium)
                    .foregroundStyle(resolvedInk)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .frame(minHeight: 28)
                    .contentShape(Capsule())
                    .glassEffect(
                        .regular
                            .tint(glassTint)
                            .interactive(),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                OmniDesign.liquidGlassRimGradient(
                                    colorScheme: colorScheme,
                                    tint: isPrimary ? accent : nil,
                                    emphasized: isPrimary || isHovered || configuration.isPressed
                                ),
                                lineWidth: isPrimary ? 0.95 : 0.85
                            )
                            .allowsHitTesting(false)
                    )
                    .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
                    .animation(.spring(response: 0.24, dampingFraction: 0.76), value: configuration.isPressed)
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
