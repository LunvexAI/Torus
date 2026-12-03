import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#if canImport(ServiceManagement)
import ServiceManagement
#endif

/// 独立左侧分组侧栏设置窗口控制器（支持窗口位置尺寸持久化与各分组独立滚动位置）
@MainActor
public final class OmniSettingsWindowController: NSWindowController, NSWindowDelegate {
    private static let frameDefaultsKey = "com.torus.settingsWindowFrame"
    private let viewModel: OmniConsoleViewModel

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func showSettings(initialTab: OmniSettingsView.Tab? = nil) {
        if viewModel.showsOnboarding {
            showOnboarding()
            return
        }
        if let tab = initialTab {
            viewModel.selectedSettingsTab = tab
        }
        let win = window ?? buildWindow()
        self.window = win
        win.collectionBehavior.insert(.moveToActiveSpace)
        if win.isMiniaturized {
            win.deminiaturize(nil)
        }
        activateAppForeground()
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }

    /// 强前置弹出新手引导窗口：同步确保常规前台激活策略、切回当前桌面、必要时居中并延时复核前置状态。
    public func showOnboarding() {
        NSApp.setActivationPolicy(.regular)
        let wasVisible = window?.isVisible ?? false
        let win = window ?? buildWindow()
        self.window = win
        win.collectionBehavior.insert(.moveToActiveSpace)
        if win.isMiniaturized {
            win.deminiaturize(nil)
        }
        if !wasVisible {
            centerWindowOnActiveScreen(win)
        }
        activateAppForeground()
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()

        Task { @MainActor [weak self, weak win] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard let self, let win, self.viewModel.showsOnboarding else { return }
            if !win.isVisible || !NSApp.isActive || !win.isKeyWindow {
                self.activateAppForeground()
                win.makeKeyAndOrderFront(nil)
                win.orderFrontRegardless()
            }
        }
    }

    public func resurfaceIfVisible() {
        guard let win = window, win.isVisible else { return }
        activateAppForeground()
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }

    private func activateAppForeground() {
        NSRunningApplication.current.activate(options: [.activateAllWindows])
        NSApp.activate()
    }

    private func centerWindowOnActiveScreen(_ win: NSWindow) {
        let visibleFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        guard !visibleFrame.isEmpty else {
            win.center()
            return
        }
        var frame = win.frame
        frame.size.width = min(visibleFrame.width, max(OmniSettingsWindowGeometry.minimumWindowSize.width, frame.width))
        frame.size.height = min(visibleFrame.height, max(OmniSettingsWindowGeometry.minimumWindowSize.height, frame.height))
        frame.origin.x = visibleFrame.midX - frame.width / 2.0
        frame.origin.y = visibleFrame.midY - frame.height / 2.0
        win.setFrame(frame, display: true)
    }

    public func closeSettingsWindow() {
        window?.orderOut(nil)
    }

    public func showIconGuide() {
        showSettings(initialTab: .iconGuide)
    }

    private func buildWindow() -> NSWindow {
        let visibleFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        let resolved = OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: visibleFrame)
        let size = NSSize(width: resolved.width, height: resolved.height)
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = OmniL10n.tr("window.settings.title")
        win.minSize = NSSize(
            width: OmniSettingsWindowGeometry.minimumWindowSize.width,
            height: OmniSettingsWindowGeometry.minimumWindowSize.height
        )
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        if let savedString = UserDefaults.standard.string(forKey: Self.frameDefaultsKey) {
            let savedRect = NSRectFromString(savedString)
            if savedRect.width >= OmniSettingsWindowGeometry.minimumWindowSize.width,
               savedRect.height >= OmniSettingsWindowGeometry.minimumWindowSize.height,
               !savedRect.isEmpty {
                let targetVisible = NSScreen.screens.first(where: { $0.visibleFrame.intersects(savedRect) })?.visibleFrame ?? visibleFrame
                if !targetVisible.isEmpty {
                    let clampedW = min(targetVisible.width, max(OmniSettingsWindowGeometry.minimumWindowSize.width, savedRect.width))
                    let clampedH = min(targetVisible.height, max(OmniSettingsWindowGeometry.minimumWindowSize.height, savedRect.height))
                    let clampedX = max(targetVisible.minX, min(targetVisible.maxX - clampedW, savedRect.origin.x))
                    let clampedY = max(targetVisible.minY, min(targetVisible.maxY - clampedH, savedRect.origin.y))
                    win.setFrame(NSRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH), display: false)
                } else {
                    win.center()
                }
            } else {
                win.center()
            }
        } else {
            win.center()
        }
        let rootView = OmniSettingsView(viewModel: viewModel)
        win.contentView = NSHostingView(rootView: rootView)
        win.delegate = self
        return win
    }

    public func windowDidMove(_ notification: Notification) {
        persistWindowFrameIfNeeded()
    }

    public func windowDidEndLiveResize(_ notification: Notification) {
        persistWindowFrameIfNeeded()
    }

    private func persistWindowFrameIfNeeded() {
        guard let win = window, win.isVisible else { return }
        UserDefaults.standard.set(NSStringFromRect(win.frame), forKey: Self.frameDefaultsKey)
    }
}

/// 交互式图标指南模块视图（内嵌于设置窗口左侧一级分组）：展示三合一状态图标及全部多胶囊图标在浅/深背景下的融合形态
@MainActor
public struct OmniIconGuideView: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isDarkPreview = true

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    private struct StateDemo: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let scene: OmniSceneState
    }

    private var themeAwareDemos: [StateDemo] {
        let theme = viewModel.scene.accentTheme
        let bg = viewModel.scene.dockBackgroundStyle
        return [
            StateDemo(
                id: "normal",
                title: "guide.demo.normal.title",
                subtitle: "guide.demo.normal.subtitle",
                scene: OmniSceneState(batteryLevel: 0.85, isPluggedIn: true, rssi: -55, masterVolume: 0.72, dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .dots)
            ),
            StateDemo(
                id: "charging",
                title: "guide.demo.charging.title",
                subtitle: "guide.demo.charging.subtitle",
                scene: OmniSceneState(batteryLevel: 0.62, isCharging: true, isPluggedIn: true, rssi: -60, masterVolume: 0.50, dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .dots)
            ),
            StateDemo(
                id: "awake",
                title: "guide.demo.awake.title",
                subtitle: "guide.demo.awake.subtitle",
                scene: OmniSceneState(batteryLevel: 0.78, isPluggedIn: true, rssi: -52, masterVolume: 0.65, isAwakeEngaged: true, awakeRemainingSeconds: 3600, awakeTotalSeconds: 7200, dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .dots)
            ),
            StateDemo(
                id: "lowBattery",
                title: "guide.demo.lowBattery.title",
                subtitle: "guide.demo.lowBattery.subtitle",
                scene: OmniSceneState(batteryLevel: 0.14, isPluggedIn: false, rssi: -70, masterVolume: 0.40, dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .dots)
            ),
            StateDemo(
                id: "btAudio",
                title: "guide.demo.btAudio.title",
                subtitle: "guide.demo.btAudio.subtitle",
                scene: OmniSceneState(batteryLevel: 0.85, masterVolume: 0.75, currentOutputDeviceName: "AirPods Pro", isBluetoothAudioOutputActive: true, dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .dots)
            ),
            StateDemo(
                id: "inputSource",
                title: "guide.demo.inputSource.title",
                subtitle: "guide.demo.inputSource.subtitle",
                scene: OmniSceneState(batteryLevel: 0.88, currentInputSourceLabel: "拼", slotMapping: OmniSlotMapping(centerFocal: .inputSource), dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .dots)
            ),
            StateDemo(
                id: "throughput",
                title: "guide.demo.throughput.title",
                subtitle: "guide.demo.throughput.subtitle",
                scene: OmniSceneState(batteryLevel: 0.92, bytesInPerSec: 2_936_012, slotMapping: OmniSlotMapping(centerFocal: .liveDownloadThroughput), dockBackgroundStyle: bg, accentTheme: theme, volumeIndicatorStyle: .arc)
            )
        ]
    }

    private var sampleCapsuleScene: OmniSceneState {
        OmniSceneState(
            batteryLevel: 0.82,
            isCharging: false,
            isPluggedIn: true,
            wattage: 14.2,
            bytesInPerSec: 3_355_443,
            bytesOutPerSec: 122_880,
            isInputMuted: false,
            isMicrophoneInUse: true,
            isAwakeEngaged: true,
            awakeRemainingSeconds: 1800,
            awakeTotalSeconds: 3600,
            accentTheme: viewModel.scene.accentTheme,
            localPluginSnapshot: OmniLocalIconPluginSnapshot(
                pluginID: "demo",
                pluginName: "Demo",
                topLabel: "PING",
                bottomValue: "12ms",
                accentHex: "#10B981"
            ),
            systemVitals: OmniSystemVitalsSnapshot(
                cpuUsagePercent: 24,
                memoryTotalBytes: 16_000_000_000,
                memoryUsedBytes: 10_240_000_000,
                memoryPressure: .normal,
                gpuUsagePercent: 18,
                displayFPS: 60,
                isDisplayFPSSupported: true,
                cpuTemperatureCelsius: 54,
                diskTotalBytes: 512_000_000_000,
                diskAvailableBytes: 194_560_000_000,
                isSupported: true
            )
        )
    }

    public var body: some View {
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let brandAccent = OmniDesign.accent(for: viewModel.scene.accentTheme, colorScheme: colorScheme)

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(OmniL10n.tr("iconGuide.title"))
                            .font(.system(size: 15, weight: .bold))
                        Text(OmniL10n.tr("iconGuide.subtitle"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(isDarkPreview ? OmniL10n.tr("btn.lightPreview") : OmniL10n.tr("btn.darkPreview")) {
                        isDarkPreview.toggle()
                    }
                    .omniGlassActionButton(prominent: false)
                    .controlSize(.small)
                }

                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(themeAwareDemos) { item in
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isDarkPreview ? Color(white: 0.14) : Color(white: 0.92))
                                    .frame(width: 52, height: 52)
                                Image(nsImage: OmniWidgetRenderer.renderDockIcon(scene: item.scene, pixelSize: 44))
                                    .resizable()
                                    .frame(width: 42, height: 42)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(OmniL10n.tr(item.title))
                                    .font(.system(size: 12, weight: .semibold))
                                Text(OmniL10n.tr(item.subtitle))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
                    }
                }
            }
            .padding(14)
            .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Capsule()
                        .fill(brandAccent)
                        .frame(width: 3, height: 13)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(OmniL10n.tr("iconGuide.multiCapsule.sectionTitle"))
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(OmniL10n.tr("iconGuide.multiCapsule.subtitle"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(OmniMenuBarCapsuleKind.optionalKinds) { kind in
                        let enabled = viewModel.scene.isCapsuleEnabled(kind)
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isDarkPreview ? Color(white: 0.14) : Color(white: 0.92))
                                    .frame(width: 66, height: 42)
                                capsuleGuidePreview(for: kind)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Text(OmniL10n.tr("capsule.title." + kind.rawValue))
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    if enabled {
                                        Text(OmniL10n.tr("onboarding.state.enabled"))
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(brandAccent)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(brandAccent.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(OmniL10n.tr("capsule.guide.desc." + kind.rawValue))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .omniGlassCard(
                            cornerRadius: OmniDesign.cardCornerRadius,
                            tint: enabled ? brandAccent.opacity(0.08) : nil,
                            emphasized: enabled
                        )
                    }
                }
            }
            .padding(14)
            .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
        }
    }

    @ViewBuilder
    private func capsuleGuidePreview(for kind: OmniMenuBarCapsuleKind) -> some View {
        let iconPt: CGFloat = 24.0
        let w = OmniStatusBarStripLayout.slotWidth(for: kind, iconSizePt: iconPt)
        let slotSize = CGSize(width: w, height: iconPt)
        let layers: (templateImage: NSImage, chromaticImage: NSImage?) = {
            switch kind {
            case .clipboard:
                return OmniWidgetRenderer.renderClipboardCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .focusMic:
                return OmniWidgetRenderer.renderFocusMicCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .vitals:
                return OmniWidgetRenderer.renderVitalsCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .plugin:
                return OmniWidgetRenderer.renderLabeledMetricCapsuleLayers(kind: kind, size: slotSize, scene: sampleCapsuleScene)
            case .primary:
                let p = OmniWidgetRenderer.renderAppKitLayers(size: slotSize, scale: 2.0, scene: sampleCapsuleScene)
                return (p.templateImage, p.chromaticImage)
            }
        }()
        ZStack {
            Image(nsImage: layers.templateImage)
                .renderingMode(.template)
                .foregroundStyle(isDarkPreview ? Color.white : Color(white: 0.12))
            if let chrom = layers.chromaticImage {
                Image(nsImage: chrom)
            }
        }
    }
}

/// 左侧分组菜单侧栏设置视图
@MainActor
public struct OmniSettingsView: View {
    public enum Tab: String, CaseIterable, Identifiable {
        case iconsAndCapsules = "iconsAndCapsules"
        case iconGuide = "iconGuide"
        case batteryAndPower = "batteryAndPower"
        case hardwareAndControls = "hardwareAndControls"
        case panelAndMonitors = "panelAndMonitors"
        case clipboard = "clipboard"
        case generalAndHotKeys = "generalAndHotKeys"
        case aboutAndUpdates = "aboutAndUpdates"

        public var id: String { rawValue }

        public var icon: String {
            switch self {
            case .iconsAndCapsules: return "circle.grid.2x2.fill"
            case .iconGuide: return "book.pages.fill"
            case .batteryAndPower: return "battery.100.bolt"
            case .hardwareAndControls: return "slider.horizontal.below.rectangle"
            case .panelAndMonitors: return "gauge.with.dots.needle.67percent"
            case .clipboard: return "doc.on.clipboard.fill"
            case .generalAndHotKeys: return "gearshape.fill"
            case .aboutAndUpdates: return "info.circle.fill"
            }
        }

        public var l10nKey: String {
            switch self {
            case .iconsAndCapsules: return "settings.toolbar.icons"
            case .iconGuide: return "settings.toolbar.iconGuide"
            case .batteryAndPower: return "settings.toolbar.battery"
            case .hardwareAndControls: return "settings.toolbar.hardware"
            case .panelAndMonitors: return "settings.toolbar.monitors"
            case .clipboard: return "settings.toolbar.clipboard"
            case .generalAndHotKeys: return "settings.toolbar.general"
            case .aboutAndUpdates: return "settings.toolbar.about"
            }
        }
    }

    public enum IconSubtopic: String, CaseIterable, Identifiable, Sendable {
        case all
        case layoutAndCapsules
        case outerRing
        case centerSlot
        case baseIndicator
        case iconDesigner

        public var id: String { rawValue }

        public static var sidebarItems: [IconSubtopic] {
            [.layoutAndCapsules, .outerRing, .centerSlot, .baseIndicator, .iconDesigner]
        }

        public var l10nKey: String {
            switch self {
            case .all: return "settings.toolbar.icons"
            case .layoutAndCapsules: return "settings.subtopic.layoutCapsules"
            case .outerRing: return "settings.subtopic.outerRing"
            case .centerSlot: return "settings.subtopic.centerSlot"
            case .baseIndicator: return "settings.subtopic.baseIndicator"
            case .iconDesigner: return "settings.subtopic.iconDesigner"
            }
        }
    }

    @ObservedObject public var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Namespace private var sidebarSelectionNamespace
    @State var previewIsDark = true
    @State var launchAtLoginEnabled = false
    @State private var tabScrollOffsets: [String: CGFloat] = [:]
    @State private var isIconsGroupExpanded = true
    @State private var pendingIconAnchorJump: (topic: IconSubtopic, token: UUID)? = nil
    @State private var suppressScrollSpyUntil: Date = .distantPast

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    var scene: OmniSceneState { viewModel.scene }
    var brandAccent: Color { OmniDesign.accent(for: scene.accentTheme, colorScheme: colorScheme) }
    var brandContrast: Color { OmniDesign.accentContrast(for: scene.accentTheme, colorScheme: colorScheme) }

    public var body: some View {
        Group {
            if viewModel.showsOnboarding {
                OmniOnboardingView(viewModel: viewModel)
            } else {
                VStack(spacing: 0) {
                    OmniWindowTitlebarDragStrip(height: OmniSettingsWindowGeometry.titlebarSafeInset)

                    HStack(spacing: 0) {
                        sidebarNavigation
                            .frame(width: 206)
                            .omniGlassRounded(
                                cornerRadius: OmniDesign.sidebarCornerRadius,
                                interactive: false,
                                fallbackFillOpacity: colorScheme == .dark ? 0.05 : 0.04
                            )
                            .padding(.leading, OmniDesign.sidebarInset)
                            .padding(.top, 0)
                            .padding(.bottom, OmniDesign.sidebarInset)

                        let activeTab = viewModel.selectedSettingsTab
                        let scrollKey = activeTab.rawValue
                        VStack(spacing: 0) {
                            let showsStickyPreview = (activeTab == .iconsAndCapsules) || (activeTab == .batteryAndPower)
                            if showsStickyPreview {
                                liveIconPreviewBanner
                                    .padding(.horizontal, 24)
                                    .padding(.top, 0)
                                    .padding(.bottom, 8)
                            }

                            ScrollViewReader { proxy in
                                ScrollView(.vertical, showsIndicators: true) {
                                    VStack(alignment: .leading, spacing: 14) {
                                        detailPane
                                    }
                                    .background {
                                        OmniSettingsTabScrollBridge(
                                            savedOffset: (activeTab == .iconsAndCapsules && pendingIconAnchorJump != nil)
                                                ? 0
                                                : (tabScrollOffsets[scrollKey] ?? 0),
                                            onOffsetChanged: { offset in
                                                if abs((tabScrollOffsets[scrollKey] ?? 0) - offset) > 0.5 {
                                                    tabScrollOffsets[scrollKey] = offset
                                                }
                                            }
                                        )
                                    }
                                    .frame(maxWidth: 720, alignment: .leading)
                                    .padding(.horizontal, 24)
                                    .padding(.top, showsStickyPreview ? 6 : 2)
                                    .padding(.bottom, 20)
                                    .frame(maxWidth: .infinity)
                                }
                                .coordinateSpace(name: "omniSettingsScroll")
                                .omniSoftScrollEdge(.vertical)
                                .id(scrollKey)
                                .scrollBounceBehavior(.basedOnSize)
                                .onAppear {
                                    if activeTab == .iconsAndCapsules, let target = pendingIconAnchorJump?.topic {
                                        Task { @MainActor in
                                            try? await Task.sleep(nanoseconds: 35_000_000)
                                            withAnimation(.smooth(duration: 0.24)) {
                                                proxy.scrollTo(target, anchor: .top)
                                            }
                                            pendingIconAnchorJump = nil
                                        }
                                    }
                                }
                                .onChange(of: pendingIconAnchorJump?.token) { _, _ in
                                    if activeTab == .iconsAndCapsules, let target = pendingIconAnchorJump?.topic {
                                        withAnimation(.smooth(duration: 0.24)) {
                                            proxy.scrollTo(target, anchor: .top)
                                        }
                                        pendingIconAnchorJump = nil
                                    }
                                }
                                .onPreferenceChange(OmniSettingsSectionAnchorPreferenceKey.self) { anchors in
                                    guard activeTab == .iconsAndCapsules,
                                          Date() >= suppressScrollSpyUntil,
                                          !anchors.isEmpty else {
                                        return
                                    }
                                    let threshold: CGFloat = 56.0
                                    let resolved: IconSubtopic = anchors
                                        .filter { $0.value <= threshold }
                                        .max(by: { $0.value < $1.value })?.key
                                        ?? anchors.min(by: { abs($0.value) < abs($1.value) })?.key
                                        ?? .layoutAndCapsules
                                    if viewModel.selectedIconSubtopic != resolved {
                                        viewModel.selectedIconSubtopic = resolved
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(
            minWidth: OmniSettingsWindowGeometry.minimumWindowSize.width,
            idealWidth: OmniSettingsWindowGeometry.defaultDesignSize.width,
            maxWidth: .infinity,
            minHeight: OmniSettingsWindowGeometry.minimumWindowSize.height,
            idealHeight: OmniSettingsWindowGeometry.defaultDesignSize.height,
            maxHeight: .infinity
        )
        .ignoresSafeArea()
        .background {
            OmniSettingsWindowCanvas(theme: scene.accentTheme)
                .ignoresSafeArea()
        }
        .tint(brandAccent)
        .onAppear {
            syncLaunchAtLoginStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            syncLaunchAtLoginStatus()
        }
    }

    private func syncLaunchAtLoginStatus() {
        #if canImport(ServiceManagement)
        if #available(macOS 13.0, *) {
            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
        }
        #endif
    }

    private var sidebarNavigation: some View {
        VStack(alignment: .leading, spacing: 4) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 3) {
                        let iconsSelected = (viewModel.selectedSettingsTab == .iconsAndCapsules)
                        HStack(spacing: 4) {
                            Button {
                                viewModel.selectedSettingsTab = .iconsAndCapsules
                                viewModel.selectedIconSubtopic = .layoutAndCapsules
                                if !isIconsGroupExpanded { isIconsGroupExpanded = true }
                                suppressScrollSpyUntil = Date().addingTimeInterval(0.45)
                                pendingIconAnchorJump = (.layoutAndCapsules, UUID())
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: Tab.iconsAndCapsules.icon)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .frame(width: 18)
                                    Text(OmniL10n.tr(Tab.iconsAndCapsules.l10nKey))
                                        .font(.system(size: 12.5, weight: iconsSelected ? .semibold : .medium))
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                }
                                .padding(.vertical, 6)
                                .padding(.leading, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    isIconsGroupExpanded.toggle()
                                }
                            } label: {
                                Image(systemName: isIconsGroupExpanded ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(iconsSelected && (viewModel.selectedIconSubtopic == .all || viewModel.selectedIconSubtopic == .layoutAndCapsules) ? brandAccent.opacity(0.16) : Color.clear)
                        )
                        .foregroundStyle(iconsSelected && (viewModel.selectedIconSubtopic == .all || viewModel.selectedIconSubtopic == .layoutAndCapsules) ? brandAccent : Color.primary.opacity(0.88))

                        if isIconsGroupExpanded {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(IconSubtopic.sidebarItems) { sub in
                                    let isSubActive = iconsSelected && (viewModel.selectedIconSubtopic == sub || (sub == .layoutAndCapsules && viewModel.selectedIconSubtopic == .all))
                                    Button {
                                        viewModel.selectedSettingsTab = .iconsAndCapsules
                                        viewModel.selectedIconSubtopic = sub
                                        suppressScrollSpyUntil = Date().addingTimeInterval(0.45)
                                        pendingIconAnchorJump = (sub, UUID())
                                    } label: {
                                        HStack(spacing: 6) {
                                            Circle()
                                                .fill(isSubActive ? brandAccent : Color.secondary.opacity(0.35))
                                                .frame(width: 5, height: 5)
                                            Text(OmniL10n.tr(sub.l10nKey))
                                                .font(.system(size: 11.5, weight: isSubActive ? .semibold : .regular))
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.vertical, 5)
                                        .padding(.leading, 26)
                                        .padding(.trailing, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(isSubActive ? brandAccent.opacity(0.15) : Color.clear)
                                        )
                                        .foregroundStyle(isSubActive ? brandAccent : Color.secondary)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    ForEach([Tab.iconGuide, .batteryAndPower, .hardwareAndControls, .panelAndMonitors, .clipboard]) { tab in
                        sidebarTabRow(tab)
                    }
                }
                .padding(.horizontal, 10)
            }
            .padding(.top, 10)
            .omniSoftScrollEdge(.vertical)

            Spacer(minLength: 8)
            OmniBrandDivider()
                .opacity(0.55)
                .padding(.horizontal, 12)

            VStack(alignment: .leading, spacing: 3) {
                sidebarTabRow(.generalAndHotKeys)
                sidebarTabRow(.aboutAndUpdates)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
        }
        .animation(.smooth(duration: 0.18), value: viewModel.selectedSettingsTab)
        .animation(.smooth(duration: 0.18), value: viewModel.selectedIconSubtopic)
    }

    private func sidebarTabRow(_ tab: Tab) -> some View {
        let isSelected = (viewModel.selectedSettingsTab == tab)
        return Button {
            pendingIconAnchorJump = nil
            viewModel.selectedSettingsTab = tab
        } label: {
            HStack(spacing: 8) {
                Image(systemName: tab.icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 18)
                Text(OmniL10n.tr(tab.l10nKey))
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? brandAccent.opacity(0.16) : Color.clear)
            )
            .foregroundStyle(isSelected ? brandAccent : Color.primary.opacity(0.88))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var liveIconPreviewBanner: some View {
        HStack(spacing: 14) {
            let previewStripRow = HStack(spacing: 8) {
                let renderSize = CGSize(width: min(26.0, scene.iconSizePt), height: min(26.0, scene.iconSizePt))
                let previewCapsules = scene.activeMenuBarCapsules
                let recentPreview: String? = scene.clipboardPreferences.showRecentCopyInMenuBar
                    ? viewModel.clipboardEntries.first(where: { !$0.isPinned })?.displayTitle(showSpecialSymbols: scene.clipboardPreferences.showSpecialSymbols)
                    : nil
                let trailingWidth = OmniWidgetRenderer.clipboardTrailingTextWidth(for: recentPreview)
                let stripLayout = OmniStatusBarStripLayout.compute(
                    activeCapsules: previewCapsules,
                    iconSizePt: renderSize.width,
                    barHeight: renderSize.height,
                    spacing: scene.capsuleSpacingPreset,
                    clipboardTrailingTextWidthPt: trailingWidth
                )
                capsulePreview(
                    layers: OmniWidgetRenderer.composeUnifiedMenuBarStrip(
                        layout: stripLayout,
                        iconPt: renderSize.width,
                        scale: 2.0,
                        scene: scene,
                        isClipboardPaused: viewModel.isClipboardPaused,
                        clipboardIgnoresNextOnly: viewModel.clipboardIgnoresOnlyNextEvent,
                        clipboardRecentCopyText: recentPreview
                    )
                )
                Image(nsImage: OmniWidgetRenderer.renderDockIcon(scene: scene, pixelSize: 34))
                    .resizable()
                    .frame(width: 30, height: 30)
            }
            .padding(.horizontal, 10)

            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(previewIsDark ? Color(white: 0.12) : Color(white: 0.92))
                    .frame(height: 44)
                    .frame(minWidth: 108, maxWidth: 310)
                ViewThatFits(in: .horizontal) {
                    previewStripRow
                    ScrollView(.horizontal, showsIndicators: false) {
                        previewStripRow
                    }
                    .frame(maxWidth: 310)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 2) {
                Text(OmniL10n.tr("iconGuide.preview.title"))
                    .font(.system(size: 12, weight: .semibold))
                Text(OmniL10n.tr("iconGuide.preview.hint"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button(previewIsDark ? OmniL10n.tr("btn.lightBackground") : OmniL10n.tr("btn.darkBackground")) {
                previewIsDark.toggle()
            }
            .omniGlassActionButton(prominent: false)
            .controlSize(.small)
        }
        .padding(11)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06),
            radius: 6,
            y: 2
        )
    }

    @ViewBuilder
    private func capsulePreview(layers: (templateImage: NSImage, chromaticImage: NSImage?)) -> some View {
        ZStack {
            Image(nsImage: layers.templateImage)
                .renderingMode(.template)
                .foregroundStyle(previewIsDark ? Color.white : Color.black)
            if let chrom = layers.chromaticImage {
                Image(nsImage: chrom)
            }
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        switch viewModel.selectedSettingsTab {
        case .iconsAndCapsules: iconsAndCapsulesSettingsPane
        case .iconGuide: OmniIconGuideView(viewModel: viewModel)
        case .batteryAndPower: batteryAndPowerSettingsPane
        case .hardwareAndControls: hardwareAndControlsSettingsPane
        case .panelAndMonitors: panelAndMonitorsSettingsPane
        case .clipboard: OmniClipboardSettingsPane(viewModel: viewModel)
        case .generalAndHotKeys: generalAndHotKeysSettingsPane
        case .aboutAndUpdates: aboutAndUpdatesSettingsPane
        }
    }
}

/// 记录「图标与胶囊」页各子区块在滚动坐标空间中的顶边偏移，用于双向同步左侧二级导航高亮。
struct OmniSettingsSectionAnchorPreferenceKey: PreferenceKey {
    static let defaultValue: [OmniSettingsView.IconSubtopic: CGFloat] = [:]
    static func reduce(
        value: inout [OmniSettingsView.IconSubtopic: CGFloat],
        nextValue: () -> [OmniSettingsView.IconSubtopic: CGFloat]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// 穿透式设置分页滚动状态桥接：每个标签页独立持有 NSScrollView，并在切换回来时无闪烁恢复各自上次滚动偏移。
@MainActor
private struct OmniSettingsTabScrollBridge: NSViewRepresentable {
    let savedOffset: CGFloat
    let onOffsetChanged: @MainActor (CGFloat) -> Void

    func makeNSView(context: Context) -> OmniSettingsScrollAnchorNSView {
        let view = OmniSettingsScrollAnchorNSView(frame: .zero)
        view.configure(initialOffset: savedOffset, onOffsetChanged: onOffsetChanged)
        return view
    }

    func updateNSView(_ nsView: OmniSettingsScrollAnchorNSView, context: Context) {
        // 仅更新回调闭包，绝不重复触发滚动位置恢复，防止场景状态每秒刷新时把正在滚动的页面拉回旧位置
        nsView.onOffsetChanged = onOffsetChanged
    }

    static func dismantleNSView(_ nsView: OmniSettingsScrollAnchorNSView, coordinator: ()) {
        nsView.tearDown()
    }
}

@MainActor
private final class OmniSettingsScrollAnchorNSView: NSView {
    var onOffsetChanged: (@MainActor (CGFloat) -> Void)?

    private var initialOffset: CGFloat = 0
    private weak var observedScrollView: NSScrollView?
    nonisolated(unsafe) private var boundsObserver: NSObjectProtocol?
    private var isRestoring = false
    private var isDismantled = false
    private var hasAttemptedRestore = false

    deinit {
        if let observer = boundsObserver {
            NotificationCenter.default.removeObserver(observer)
            boundsObserver = nil
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        attachToEnclosingScrollViewIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        attachToEnclosingScrollViewIfNeeded()
    }

    func configure(initialOffset: CGFloat, onOffsetChanged: @escaping @MainActor (CGFloat) -> Void) {
        self.initialOffset = max(0, initialOffset)
        self.onOffsetChanged = onOffsetChanged
        if self.initialOffset > 0.5 {
            self.isRestoring = true
        }
        attachToEnclosingScrollViewIfNeeded()
    }

    func tearDown() {
        isDismantled = true
        if let observer = boundsObserver {
            NotificationCenter.default.removeObserver(observer)
            boundsObserver = nil
        }
        observedScrollView = nil
    }

    private func attachToEnclosingScrollViewIfNeeded() {
        guard !isDismantled,
              window != nil,
              let scrollView = enclosingScrollView else {
            return
        }
        if observedScrollView !== scrollView {
            if let observer = boundsObserver {
                NotificationCenter.default.removeObserver(observer)
                boundsObserver = nil
            }
            observedScrollView = scrollView
            let clipView = scrollView.contentView
            clipView.postsBoundsChangedNotifications = true
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clipView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleClipBoundsDidChange()
                }
            }
        }
        if !hasAttemptedRestore {
            hasAttemptedRestore = true
            restoreSavedOffsetIfNeeded(in: scrollView, remainingRetries: 1)
        }
    }

    private func handleClipBoundsDidChange() {
        guard !isDismantled,
              !isRestoring,
              window != nil,
              !isHiddenOrHasHiddenAncestor,
              let scrollView = observedScrollView,
              let documentView = scrollView.documentView else {
            return
        }
        let clipView = scrollView.contentView
        let docHeight = documentView.bounds.height
        let clipHeight = clipView.bounds.height
        guard docHeight > clipHeight + 1.0 else {
            return
        }
        let rawOffset: CGFloat
        if documentView.isFlipped {
            rawOffset = clipView.bounds.origin.y
        } else {
            rawOffset = docHeight - clipHeight - clipView.bounds.origin.y
        }
        let clamped = max(0, min(docHeight - clipHeight, rawOffset))
        onOffsetChanged?(clamped)
    }

    private func restoreSavedOffsetIfNeeded(in scrollView: NSScrollView, remainingRetries: Int) {
        guard initialOffset > 0.5 else {
            isRestoring = false
            return
        }
        isRestoring = true
        let desiredOffset = initialOffset
        Task { @MainActor [weak self, weak scrollView] in
            guard let self, !self.isDismantled, let scrollView, self.observedScrollView === scrollView else {
                self?.isRestoring = false
                return
            }
            if let documentView = scrollView.documentView {
                let clipView = scrollView.contentView
                let docHeight = documentView.bounds.height
                let clipHeight = clipView.bounds.height
                if docHeight > clipHeight + 1.0 {
                    let maxOffset = max(0, docHeight - clipHeight)
                    let clamped = max(0, min(maxOffset, desiredOffset))
                    let targetY: CGFloat
                    if documentView.isFlipped {
                        targetY = clamped
                    } else {
                        targetY = max(0, docHeight - clipHeight - clamped)
                    }
                    clipView.setBoundsOrigin(NSPoint(x: clipView.bounds.origin.x, y: targetY))
                    scrollView.reflectScrolledClipView(clipView)
                    self.isRestoring = false
                    return
                }
            }
            if remainingRetries > 0 {
                try? await Task.sleep(nanoseconds: 30_000_000)
                guard !self.isDismantled else { return }
                self.restoreSavedOffsetIfNeeded(in: scrollView, remainingRetries: remainingRetries - 1)
            } else {
                self.isRestoring = false
            }
        }
    }
}
#endif
