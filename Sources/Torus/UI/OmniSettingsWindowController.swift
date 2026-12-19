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
        let wasVisible = window?.isVisible ?? false
        if initialTab != nil || !wasVisible {
            viewModel.settingsSearchQuery = ""
        }
        if let tab = initialTab {
            viewModel.selectedSettingsTab = tab
        }
        let win = window ?? buildWindow()
        self.window = win
        syncWindowAppearance(backdropStyle: viewModel.scene.panelBackdropStyle)
        win.collectionBehavior.insert(.moveToActiveSpace)
        if win.isMiniaturized {
            win.deminiaturize(nil)
        }
        if !wasVisible {
            clampWindowToScreenIfNeeded(win, targetScreen: activeTargetScreen())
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
        syncWindowAppearance(backdropStyle: viewModel.scene.panelBackdropStyle)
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

    private func activeTargetScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func centerWindowOnActiveScreen(_ win: NSWindow) {
        let visibleFrame = (activeTargetScreen() ?? win.screen)?.visibleFrame ?? .zero
        guard !visibleFrame.isEmpty else {
            win.center()
            return
        }
        let resolvedMin = OmniSettingsWindowGeometry.resolvedMinimumSize(screenVisibleFrame: visibleFrame)
        win.minSize = NSSize(width: resolvedMin.width, height: resolvedMin.height)
        let resolvedDefault = OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: visibleFrame)
        var frame = win.frame
        if frame.width <= 0 || frame.height <= 0 {
            frame.size = NSSize(width: resolvedDefault.width, height: resolvedDefault.height)
        }
        frame.size.width = min(visibleFrame.width, max(resolvedMin.width, frame.width))
        frame.size.height = min(visibleFrame.height, max(resolvedMin.height, frame.height))
        frame.origin.x = (visibleFrame.midX - frame.width / 2.0).rounded()
        frame.origin.y = (visibleFrame.midY - frame.height / 2.0).rounded()
        win.setFrame(frame, display: true)
    }

    private func clampWindowToScreenIfNeeded(_ win: NSWindow, targetScreen: NSScreen?) {
        let screen = targetScreen ?? win.screen ?? activeTargetScreen()
        guard let visibleFrame = screen?.visibleFrame, !visibleFrame.isEmpty else { return }
        let resolvedMin = OmniSettingsWindowGeometry.resolvedMinimumSize(screenVisibleFrame: visibleFrame)
        win.minSize = NSSize(width: resolvedMin.width, height: resolvedMin.height)

        var frame = win.frame
        let fitsCurrentScreen = visibleFrame.intersects(frame)
        if !fitsCurrentScreen {
            let resolved = OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: visibleFrame)
            frame.size = NSSize(width: resolved.width, height: resolved.height)
            frame.origin.x = (visibleFrame.midX - frame.width / 2.0).rounded()
            frame.origin.y = (visibleFrame.midY - frame.height / 2.0).rounded()
        } else {
            frame.size.width = min(visibleFrame.width, max(resolvedMin.width, frame.width))
            frame.size.height = min(visibleFrame.height, max(resolvedMin.height, frame.height))
            frame.origin.x = max(visibleFrame.minX, min(visibleFrame.maxX - frame.width, frame.origin.x))
            frame.origin.y = max(visibleFrame.minY, min(visibleFrame.maxY - frame.height, frame.origin.y))
        }
        if frame != win.frame {
            win.setFrame(frame, display: true)
        }
    }

    public func closeSettingsWindow() {
        window?.orderOut(nil)
    }

    public func showIconGuide() {
        viewModel.navigateToSettings(
            channel: .menuBarAndIcons,
            segmentID: OmniSettingsMenuBarSegment.paletteAndGuide.rawValue
        )
        showSettings(initialTab: .menuBarAndIcons)
    }

    /// 根据当前面板外观策略同步设置/引导窗口的 AppKit 外观，使纯色高对比与水晶液态玻璃跨窗口保持一致。
    public func syncWindowAppearance(backdropStyle: OmniPanelBackdropStyle) {
        guard let win = window else { return }
        let usesCrystalDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: backdropStyle,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
        let targetAppearance = usesCrystalDarkGlass
            ? NSAppearance(named: .darkAqua)
            : OmniSystemAppearance.current().nsAppearance
        if win.appearance != targetAppearance {
            win.appearance = targetAppearance
        }
    }

    private func buildWindow() -> NSWindow {
        let initialScreen = activeTargetScreen()
        let visibleFrame = initialScreen?.visibleFrame ?? .zero
        let resolved = OmniSettingsWindowGeometry.resolvedWindowSize(screenVisibleFrame: visibleFrame)
        let resolvedMin = OmniSettingsWindowGeometry.resolvedMinimumSize(screenVisibleFrame: visibleFrame)
        let size = NSSize(width: resolved.width, height: resolved.height)
        let win = OmniSettingsWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = OmniL10n.tr("window.settings.title")
        win.minSize = NSSize(width: resolvedMin.width, height: resolvedMin.height)
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.isOpaque = false
        win.backgroundColor = .clear
        let usesCrystalDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: viewModel.scene.panelBackdropStyle,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
        win.appearance = usesCrystalDarkGlass
            ? NSAppearance(named: .darkAqua)
            : OmniSystemAppearance.current().nsAppearance

        var placedSavedRect = false
        if let savedString = UserDefaults.standard.string(forKey: Self.frameDefaultsKey) {
            let savedRect = NSRectFromString(savedString)
            if savedRect.width >= 320, savedRect.height >= 320, !savedRect.isEmpty,
               let targetVisible = NSScreen.screens.first(where: { $0.visibleFrame.intersects(savedRect) })?.visibleFrame,
               !targetVisible.isEmpty {
                let targetMin = OmniSettingsWindowGeometry.resolvedMinimumSize(screenVisibleFrame: targetVisible)
                win.minSize = NSSize(width: targetMin.width, height: targetMin.height)
                let clampedW = min(targetVisible.width, max(targetMin.width, savedRect.width))
                let clampedH = min(targetVisible.height, max(targetMin.height, savedRect.height))
                let clampedX = max(targetVisible.minX, min(targetVisible.maxX - clampedW, savedRect.origin.x))
                let clampedY = max(targetVisible.minY, min(targetVisible.maxY - clampedH, savedRect.origin.y))
                win.setFrame(NSRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH), display: false)
                placedSavedRect = true
            }
        }
        if !placedSavedRect {
            if !visibleFrame.isEmpty {
                let x = (visibleFrame.midX - resolved.width / 2.0).rounded()
                let y = (visibleFrame.midY - resolved.height / 2.0).rounded()
                win.setFrame(NSRect(x: x, y: y, width: resolved.width, height: resolved.height), display: false)
            } else {
                win.center()
            }
        }

        let rootView = OmniSettingsView(viewModel: viewModel)
        let hosting = NSHostingView(rootView: rootView)
        // 禁止 SwiftUI 子树反推撑大 NSWindow，确保小分辨率屏幕下严格遵循窗口几何上限
        if #available(macOS 13.0, *) {
            hosting.sizingOptions = []
        }
        hosting.autoresizingMask = [.width, .height]
        win.contentView = hosting
        win.delegate = self
        return win
    }

    public func windowDidMove(_ notification: Notification) {
        persistWindowFrameIfNeeded()
    }

    public func windowDidEndLiveResize(_ notification: Notification) {
        persistWindowFrameIfNeeded()
    }

    public func windowWillClose(_ notification: Notification) {
        persistWindowFrameIfNeeded()
    }

    private func persistWindowFrameIfNeeded() {
        guard let win = window, win.isVisible else { return }
        UserDefaults.standard.set(NSStringFromRect(win.frame), forKey: Self.frameDefaultsKey)
    }
}

@MainActor
private final class OmniSettingsWindow: NSWindow {
    static let focusSearchNotification = Notification.Name("OmniSettingsFocusSearch")

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let ch = event.charactersIgnoringModifiers?.lowercased() {
            if ch == "w" {
                performClose(nil)
                return true
            }
            if ch == "f" {
                NotificationCenter.default.post(name: Self.focusSearchNotification, object: nil)
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// 交互式图标指南模块视图（内嵌于设置窗口）：支持全部 3 套主图标样式切换及多胶囊图标在浅/深背景下的状态图鉴
@MainActor
public struct OmniIconGuideView: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var previewDarkOverride: Bool? = nil
    @State private var selectedGuideStyle: OmniPrimaryIconStyle

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
        self._selectedGuideStyle = State(initialValue: viewModel.scene.primaryIconStyle)
    }

    private var bannerSampleScene: OmniSceneState {
        OmniSceneState(
            batteryLevel: 0.78,
            isCharging: true,
            isPluggedIn: true,
            rssi: -55,
            masterVolume: 0.72,
            dockBackgroundStyle: viewModel.scene.dockBackgroundStyle,
            accentTheme: viewModel.scene.accentTheme,
            volumeIndicatorStyle: .dots,
            primaryIconStyle: selectedGuideStyle
        )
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
            nowPlaying: OmniNowPlayingSnapshot(isPlaying: true, title: "Jazz", artist: "", playerName: "Music"),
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
            ),
            primaryIconStyle: selectedGuideStyle
        )
    }

    public var body: some View {
        let usesLiquidGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )
        let effectiveDarkPreview = previewDarkOverride ?? (colorScheme == .dark)
        let brandAccent = OmniDesign.accent(
            for: viewModel.scene.accentTheme,
            visualTheme: viewModel.scene.visualTheme,
            colorScheme: colorScheme
        )
        let enabledOptionalCapsules = Set(
            OmniMenuBarCapsuleKind.optionalKinds.filter { viewModel.scene.isCapsuleEnabled($0) }
        )
        let styleDemos = OmniIconGuideCatalog.demos(
            for: selectedGuideStyle,
            accentTheme: viewModel.scene.accentTheme,
            dockBackgroundStyle: viewModel.scene.dockBackgroundStyle
        )
        let isCurrentActiveStyle = (selectedGuideStyle == viewModel.scene.primaryIconStyle)
        let bannerLayers = OmniWidgetRenderer.renderAppKitLayers(
            size: CGSize(width: 28, height: 28),
            scale: 2.0,
            scene: bannerSampleScene
        )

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
                    Button(effectiveDarkPreview ? OmniL10n.tr("btn.lightPreview") : OmniL10n.tr("btn.darkPreview")) {
                        previewDarkOverride = !effectiveDarkPreview
                    }
                    .omniGlassActionButton(prominent: false)
                    .controlSize(.small)
                }

                OmniSegmentedControl(
                    selection: $selectedGuideStyle,
                    options: OmniPrimaryIconStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("primaryIconStyle.\($0.rawValue).title"))
                    },
                    theme: viewModel.scene.accentTheme
                )

                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OmniDesign.previewStageFill(isDark: effectiveDarkPreview, usesLiquidGlass: usesLiquidGlass))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(OmniDesign.previewStageBorder(isDark: effectiveDarkPreview), lineWidth: 0.75)
                            )
                            .frame(width: 40, height: 40)
                        ZStack {
                            Image(nsImage: bannerLayers.templateImage)
                                .renderingMode(.template)
                                .foregroundStyle(effectiveDarkPreview ? Color.white : Color(white: 0.12))
                            if let chrom = bannerLayers.chromaticImage {
                                Image(nsImage: chrom)
                            }
                        }
                        .frame(width: 28, height: 28)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(OmniL10n.tr("primaryIconStyle.\(selectedGuideStyle.rawValue).title"))
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(OmniL10n.tr(OmniIconGuideCatalog.subtitleKey(for: selectedGuideStyle)))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    if isCurrentActiveStyle {
                        Text(OmniL10n.tr("iconGuide.styleSwitcher.activeBadge"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(brandAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(brandAccent.opacity(0.14))
                            .clipShape(Capsule())
                    } else {
                        Button(OmniL10n.tr("iconGuide.styleSwitcher.applyButton")) {
                            viewModel.onUpdatePrimaryIconStyle(selectedGuideStyle)
                        }
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        .controlSize(.small)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(brandAccent.opacity(colorScheme == .dark ? 0.10 : 0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(brandAccent.opacity(0.24), lineWidth: 0.75)
                        .allowsHitTesting(false)
                )

                OmniIconGuideThemeDemosGrid(
                    accentTheme: viewModel.scene.accentTheme,
                    dockBackgroundStyle: viewModel.scene.dockBackgroundStyle,
                    primaryIconStyle: selectedGuideStyle,
                    isDarkPreview: effectiveDarkPreview,
                    usesLiquidGlass: usesLiquidGlass,
                    demos: styleDemos
                )
                .equatable()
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

                OmniIconGuideCapsulesGrid(
                    accentTheme: viewModel.scene.accentTheme,
                    primaryIconStyle: selectedGuideStyle,
                    enabledCapsules: enabledOptionalCapsules,
                    isDarkPreview: effectiveDarkPreview,
                    usesLiquidGlass: usesLiquidGlass,
                    brandAccent: brandAccent,
                    sampleCapsuleScene: sampleCapsuleScene
                )
                .equatable()
            }
            .padding(14)
            .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
        }
        .onChange(of: viewModel.scene.primaryIconStyle) { _, newValue in
            selectedGuideStyle = newValue
        }
    }
}

private struct OmniIconGuideThemeDemosGrid: View, Equatable {
    let accentTheme: OmniAccentTheme
    let dockBackgroundStyle: OmniDockBackgroundStyle
    let primaryIconStyle: OmniPrimaryIconStyle
    let isDarkPreview: Bool
    let usesLiquidGlass: Bool
    let demos: [OmniIconGuideDemoItem]

    init(
        accentTheme: OmniAccentTheme,
        dockBackgroundStyle: OmniDockBackgroundStyle,
        primaryIconStyle: OmniPrimaryIconStyle,
        isDarkPreview: Bool,
        usesLiquidGlass: Bool,
        demos: [OmniIconGuideDemoItem]
    ) {
        self.accentTheme = accentTheme
        self.dockBackgroundStyle = dockBackgroundStyle
        self.primaryIconStyle = primaryIconStyle
        self.isDarkPreview = isDarkPreview
        self.usesLiquidGlass = usesLiquidGlass
        self.demos = demos
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.accentTheme == rhs.accentTheme
            && lhs.dockBackgroundStyle == rhs.dockBackgroundStyle
            && lhs.primaryIconStyle == rhs.primaryIconStyle
            && lhs.isDarkPreview == rhs.isDarkPreview
            && lhs.usesLiquidGlass == rhs.usesLiquidGlass
    }

    var body: some View {
        let cols = [GridItem(.adaptive(minimum: 250), spacing: 10)]
        LazyVGrid(columns: cols, spacing: 10) {
            ForEach(demos) { item in
                let layers = OmniWidgetRenderer.renderAppKitLayers(
                    size: CGSize(width: 34, height: 34),
                    scale: 2.0,
                    scene: item.scene
                )
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(OmniDesign.previewStageFill(isDark: isDarkPreview, usesLiquidGlass: usesLiquidGlass))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(OmniDesign.previewStageBorder(isDark: isDarkPreview), lineWidth: 0.75)
                            )
                            .frame(width: 52, height: 52)
                        ZStack {
                            Image(nsImage: layers.templateImage)
                                .renderingMode(.template)
                                .foregroundStyle(isDarkPreview ? Color.white : Color(white: 0.12))
                            if let chrom = layers.chromaticImage {
                                Image(nsImage: chrom)
                            }
                        }
                        .frame(width: 34, height: 34)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(OmniL10n.tr(item.titleKey))
                            .font(.system(size: 12, weight: .semibold))
                        Text(OmniL10n.tr(item.subtitleKey))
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
}

private struct OmniIconGuideCapsulesGrid: View, Equatable {
    let accentTheme: OmniAccentTheme
    let primaryIconStyle: OmniPrimaryIconStyle
    let enabledCapsules: Set<OmniMenuBarCapsuleKind>
    let isDarkPreview: Bool
    let usesLiquidGlass: Bool
    let brandAccent: Color
    let sampleCapsuleScene: OmniSceneState

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.accentTheme == rhs.accentTheme
            && lhs.primaryIconStyle == rhs.primaryIconStyle
            && lhs.enabledCapsules == rhs.enabledCapsules
            && lhs.isDarkPreview == rhs.isDarkPreview
            && lhs.usesLiquidGlass == rhs.usesLiquidGlass
            && lhs.brandAccent == rhs.brandAccent
    }

    var body: some View {
        let cols = [GridItem(.adaptive(minimum: 250), spacing: 10)]
        LazyVGrid(columns: cols, spacing: 10) {
            ForEach(OmniMenuBarCapsuleKind.optionalKinds) { kind in
                let enabled = enabledCapsules.contains(kind)
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(OmniDesign.previewStageFill(isDark: isDarkPreview, usesLiquidGlass: usesLiquidGlass))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(OmniDesign.previewStageBorder(isDark: isDarkPreview), lineWidth: 0.75)
                            )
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

    @ViewBuilder
    private func capsuleGuidePreview(for kind: OmniMenuBarCapsuleKind) -> some View {
        let iconPt: CGFloat = 24.0
        let w: CGFloat = (kind == .nowPlaying)
            ? 58.0
            : OmniStatusBarStripLayout.slotWidth(
                for: kind,
                iconSizePt: iconPt,
                primaryIconStyle: sampleCapsuleScene.primaryIconStyle
            )
        let slotSize = CGSize(width: w, height: iconPt)
        let layers: (templateImage: NSImage, chromaticImage: NSImage?) = {
            switch kind {
            case .clipboard:
                return OmniWidgetRenderer.renderClipboardCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .focusMic:
                return OmniWidgetRenderer.renderFocusMicCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .vitals:
                return OmniWidgetRenderer.renderVitalsCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .nowPlaying:
                return OmniWidgetRenderer.renderNowPlayingCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
            case .workBreak:
                return OmniWidgetRenderer.renderWorkBreakCapsuleLayers(size: slotSize, scene: sampleCapsuleScene)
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
        .frame(width: 66, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// 左侧 4 分组 8 频道侧栏设置视图（含 ⌘F 全局实时搜索与高内聚页内分段）
@MainActor
public struct OmniSettingsView: View {
    public typealias Tab = OmniSettingsChannel

    @ObservedObject public var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State var previewDarkOverride: Bool? = nil
    @State var launchAtLoginEnabled = false
    @State private var tabScrollOffsets: [String: CGFloat] = [:]
    @State private var collapsedSidebarGroups: Set<OmniSettingsSidebarGroup> = []
    @FocusState private var isSearchFieldFocused: Bool

    private var effectivePreviewIsDark: Bool {
        previewDarkOverride ?? (colorScheme == .dark)
    }

    private var usesLiquidGlassPreview: Bool {
        OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: scene.panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )
    }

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

    private var trimmedSearchQuery: String {
        viewModel.settingsSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var body: some View {
        let usesCrystalDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: scene.panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )
        return GeometryReader { proxy in
            let isCompactWidth = proxy.size.width > 0 && proxy.size.width < OmniSettingsWindowGeometry.compactBreakpointWidth
            let isCompactHeight = proxy.size.height > 0 && proxy.size.height < OmniSettingsWindowGeometry.compactBreakpointHeight
            let sidebarWidth: CGFloat = isCompactWidth ? 176 : 208
            let contentHPadding: CGFloat = isCompactWidth ? 14 : 22

            Group {
                if viewModel.showsOnboarding {
                    OmniOnboardingView(viewModel: viewModel)
                } else {
                    VStack(spacing: 0) {
                        OmniWindowTitlebarDragStrip(height: OmniSettingsWindowGeometry.titlebarSafeInset)

                        HStack(spacing: 0) {
                            let sidebarTint: Color? = scene.visualTheme == .classic
                                ? nil
                                : OmniDesign.themeSurfaceTint(for: scene.visualTheme, colorScheme: colorScheme)
                                    .opacity(colorScheme == .dark ? 0.18 : 0.14)
                            let sidebarShape = RoundedRectangle(cornerRadius: OmniDesign.sidebarCornerRadius, style: .continuous)
                            sidebarNavigation
                                .frame(width: sidebarWidth)
                                .background {
                                    if usesCrystalDarkGlass {
                                        ZStack {
                                            sidebarShape.fill(Color.black.opacity(0.10))
                                            if let sidebarTint {
                                                sidebarShape.fill(sidebarTint)
                                            }
                                        }
                                        .clipShape(sidebarShape)
                                    }
                                }
                                .overlay {
                                    if usesCrystalDarkGlass {
                                        sidebarShape
                                            .strokeBorder(
                                                scene.visualTheme == .classic
                                                    ? AnyShapeStyle(
                                                        LinearGradient(
                                                            colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)],
                                                            startPoint: .topLeading,
                                                            endPoint: .bottomTrailing
                                                        )
                                                    )
                                                    : AnyShapeStyle(OmniDesign.themeRimGradient(for: scene.visualTheme, colorScheme: colorScheme)),
                                                lineWidth: 0.9
                                            )
                                            .allowsHitTesting(false)
                                    }
                                }
                                .modifier(
                                    OmniConditionalGlassSidebarModifier(
                                        usesLegacyGlassContainer: !usesCrystalDarkGlass,
                                        cornerRadius: OmniDesign.sidebarCornerRadius,
                                        tint: sidebarTint,
                                        fallbackFillOpacity: colorScheme == .dark ? 0.05 : 0.04,
                                        showsThemedRim: scene.visualTheme != .classic,
                                        visualTheme: scene.visualTheme,
                                        colorScheme: colorScheme
                                    )
                                )
                                .padding(.leading, OmniDesign.sidebarInset)
                                .padding(.top, 0)
                                .padding(.bottom, OmniDesign.sidebarInset)

                            let activeTab = viewModel.selectedSettingsTab
                            let isSearching = !trimmedSearchQuery.isEmpty
                            let scrollKey = isSearching ? "search" : activeTab.rawValue
                            VStack(spacing: 0) {
                                let showsStickyPreview = !isSearching && (activeTab == .menuBarAndIcons)
                                if showsStickyPreview {
                                    liveIconPreviewBanner(compact: isCompactWidth || isCompactHeight)
                                        .padding(.horizontal, contentHPadding)
                                        .padding(.top, 0)
                                        .padding(.bottom, isCompactHeight ? 6 : 8)
                                }

                                ScrollView(.vertical, showsIndicators: true) {
                                    VStack(alignment: .leading, spacing: isCompactHeight ? 10 : 14) {
                                        if isSearching {
                                            settingsSearchResultsPane
                                        } else {
                                            detailPane
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.black.opacity(0.001))
                                    .contentShape(Rectangle())
                                    .background {
                                        OmniSettingsTabScrollBridge(
                                            savedOffset: isSearching ? 0 : (tabScrollOffsets[scrollKey] ?? 0),
                                            onOffsetChanged: { offset in
                                                guard !isSearching else { return }
                                                if abs((tabScrollOffsets[scrollKey] ?? 0) - offset) > 0.5 {
                                                    tabScrollOffsets[scrollKey] = offset
                                                }
                                            }
                                        )
                                    }
                                    .frame(maxWidth: 720, alignment: .leading)
                                    .padding(.horizontal, contentHPadding)
                                    .padding(.top, showsStickyPreview ? 6 : 2)
                                    .padding(.bottom, 20)
                                    .frame(maxWidth: .infinity)
                                }
                                .coordinateSpace(name: "omniSettingsScroll")
                                .omniSoftScrollEdge(.vertical)
                                .id(scrollKey)
                                .scrollBounceBehavior(.basedOnSize)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .background {
            OmniSettingsWindowCanvas(
                theme: scene.accentTheme,
                visualTheme: scene.visualTheme,
                backdropStyle: scene.panelBackdropStyle,
                glassIntensity: scene.liquidGlassIntensity
            )
            .ignoresSafeArea()
        }
        .environment(\.omniVisualTheme, scene.visualTheme)
        .environment(\.omniLiquidGlassIntensity, scene.liquidGlassIntensity)
        .environment(\.omniPanelBackdropStyle, scene.panelBackdropStyle)
        .preferredColorScheme(usesCrystalDarkGlass ? .dark : nil)
        .tint(brandAccent)
        .overlay(alignment: .bottom) {
            if let toast = viewModel.toastMessage {
                Text(toast)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(brandAccent.opacity(0.45), lineWidth: 0.8))
                    .shadow(color: Color.black.opacity(0.18), radius: 10, y: 4)
                    .padding(.bottom, 16)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.18), value: viewModel.toastMessage)
        .onAppear {
            syncLaunchAtLoginStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            syncLaunchAtLoginStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: OmniSettingsWindow.focusSearchNotification)) { _ in
            isSearchFieldFocused = true
        }
        .onChange(of: viewModel.selectedSettingsTab) { _, nextTab in
            let targetGroup = nextTab.group
            if collapsedSidebarGroups.contains(targetGroup) {
                collapsedSidebarGroups.remove(targetGroup)
            }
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
        VStack(alignment: .leading, spacing: 6) {
            // 顶部全局搜索栏 (⌘F 聚焦)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(OmniL10n.tr("settings.search.placeholder"), text: $viewModel.settingsSearchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($isSearchFieldFocused)
                    .onExitCommand {
                        viewModel.settingsSearchQuery = ""
                        isSearchFieldFocused = false
                    }
                if !viewModel.settingsSearchQuery.isEmpty {
                    Button {
                        viewModel.settingsSearchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSearchFieldFocused ? brandAccent.opacity(0.60) : Color.primary.opacity(0.08),
                        lineWidth: isSearchFieldFocused ? 1.1 : 0.75
                    )
            )
            .padding(.horizontal, 10)
            .padding(.top, 10)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(OmniSettingsSidebarGroup.allCases) { group in
                        let isCollapsed = collapsedSidebarGroups.contains(group)
                        VStack(alignment: .leading, spacing: 3) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    if isCollapsed {
                                        collapsedSidebarGroups.remove(group)
                                    } else {
                                        collapsedSidebarGroups.insert(group)
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(OmniL10n.tr(group.l10nKey))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.secondary.opacity(0.88))
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.secondary.opacity(0.68))
                                        .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !isCollapsed {
                                ForEach(group.channels) { channel in
                                    sidebarTabRow(channel)
                                }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
            .padding(.top, 4)
            .omniSoftScrollEdge(.vertical)
        }
        .animation(.smooth(duration: 0.16), value: viewModel.selectedSettingsTab)
    }

    private func sidebarTabRow(_ tab: OmniSettingsChannel) -> some View {
        let isSelected = trimmedSearchQuery.isEmpty && (viewModel.selectedSettingsTab == tab)
        let usesDarkGlass = usesLiquidGlassPreview && colorScheme == .dark
        return Button {
            viewModel.settingsSearchQuery = ""
            viewModel.selectedSettingsTab = tab
        } label: {
            HStack(spacing: 8) {
                OmniSidebarChannelBadge(
                    icon: tab.icon,
                    gradientColors: OmniSidebarChannelBadge.colors(for: tab)
                )
                Text(OmniL10n.tr(tab.l10nKey))
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer()
                if tab.showsAIBadge {
                    Text(OmniL10n.tr("settings.channel.aiBadge"))
                        .font(.system(size: 8.5, weight: .bold).monospaced())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(isSelected ? brandAccent.opacity(0.28) : Color.primary.opacity(0.08))
                        .foregroundStyle(isSelected ? (usesDarkGlass ? Color.white : brandAccent) : Color.secondary)
                        .clipShape(Capsule())
                } else if tab == .generalAndAbout {
                    OmniSidebarVersionAccessoryView(
                        brandAccent: brandAccent,
                        usesDarkGlass: usesDarkGlass
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? brandAccent.opacity(colorScheme == .dark ? 0.22 : 0.14) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isSelected ? brandAccent.opacity(colorScheme == .dark ? 0.36 : 0.22) : Color.clear,
                        lineWidth: 0.75
                    )
            )
            .foregroundStyle(
                isSelected
                    ? (usesDarkGlass ? Color.white.opacity(0.98) : brandAccent)
                    : (usesDarkGlass ? Color.white.opacity(0.86) : Color.primary.opacity(0.88))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var settingsSearchResultsPane: some View {
        let matches = OmniSettingsSearchEngine.search(trimmedSearchQuery) { OmniL10n.tr($0) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(OmniL10n.trFormat("settings.search.resultsHeader", matches.count), systemImage: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(OmniL10n.tr("btn.cancel")) {
                    viewModel.settingsSearchQuery = ""
                    isSearchFieldFocused = false
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: false)
            }

            if matches.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text(OmniL10n.tr("settings.search.emptyTitle"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(OmniL10n.tr("settings.search.emptySubtitle"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
            } else {
                VStack(spacing: 6) {
                    ForEach(matches) { item in
                        Button {
                            viewModel.navigateToSettings(channel: item.channel, segmentID: item.segmentID)
                            isSearchFieldFocused = false
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.channel.icon)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(brandAccent)
                                    .frame(width: 24, height: 24)
                                    .background(brandAccent.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(OmniL10n.tr(item.titleKey))
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if let subKey = item.subtitleKey {
                                        Text(OmniL10n.tr(subKey))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 8)
                                HStack(spacing: 4) {
                                    Text(OmniL10n.tr(item.channel.l10nKey))
                                    if let segKey = item.segmentL10nKey {
                                        Text("›")
                                        Text(OmniL10n.tr(segKey))
                                    }
                                }
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.primary.opacity(0.06), in: Capsule())

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .omniGlassCard(cornerRadius: 11)
                            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    func liveIconPreviewBanner(compact: Bool) -> some View {
        HStack(spacing: compact ? 10 : 14) {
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
                    clipboardTrailingTextWidthPt: trailingWidth,
                    primaryIconStyle: scene.primaryIconStyle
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
                    .frame(width: compact ? 26 : 30, height: compact ? 26 : 30)

                Rectangle()
                    .fill(OmniDesign.previewStageBorder(isDark: effectivePreviewIsDark))
                    .frame(width: 1, height: compact ? 16 : 18)

                HStack(spacing: 4) {
                    Image(systemName: "wifi")
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
                    Image(systemName: "battery.100percent")
                        .font(.system(size: compact ? 10 : 11, weight: .medium))
                    Text("9:41")
                        .font(.system(size: compact ? 10 : 11, weight: .medium).monospacedDigit())
                }
                .foregroundStyle((effectivePreviewIsDark ? Color.white : Color.black).opacity(0.58))
                .fixedSize()
            }
            .padding(.horizontal, compact ? 8 : 10)

            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(OmniDesign.previewStageFill(isDark: effectivePreviewIsDark, usesLiquidGlass: usesLiquidGlassPreview))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(OmniDesign.previewStageBorder(isDark: effectivePreviewIsDark), lineWidth: 0.8)
                    )
                    .frame(height: compact ? 38 : 44)
                    .frame(minWidth: 150, maxWidth: compact ? 248 : 370)
                ViewThatFits(in: .horizontal) {
                    previewStripRow
                    ScrollView(.horizontal, showsIndicators: false) {
                        previewStripRow
                    }
                    .frame(maxWidth: compact ? 248 : 370)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 2) {
                Text(OmniL10n.tr("iconGuide.preview.title"))
                    .font(.system(size: compact ? 11.5 : 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(OmniL10n.tr("iconGuide.preview.hint"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button(effectivePreviewIsDark ? OmniL10n.tr("btn.lightBackground") : OmniL10n.tr("btn.darkBackground")) {
                previewDarkOverride = !effectivePreviewIsDark
            }
            .omniGlassActionButton(prominent: false)
            .controlSize(.small)
            .fixedSize()
        }
        .padding(compact ? 8 : 11)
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
                .foregroundStyle(effectivePreviewIsDark ? Color.white : Color.black)
            if let chrom = layers.chromaticImage {
                Image(nsImage: chrom)
            }
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        switch viewModel.selectedSettingsTab {
        case .menuBarAndIcons: menuBarAndIconsSettingsPane
        case .themeAndConsole: themeAndConsoleSettingsPane
        case .powerAndAwake: powerAndAwakeSettingsPane
        case .hardwareAndNetwork: hardwareAndNetworkSettingsPane
        case .performanceAndSensors: performanceAndSensorsSettingsPane
        case .clipboard: OmniClipboardSettingsPane(viewModel: viewModel)
        case .automationAndAI: automationAndAISettingsPane
        case .generalAndAbout: generalAndAboutSettingsPane
        }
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

private struct OmniSidebarChannelBadge: View {
    let icon: String
    let gradientColors: [Color]

    static func colors(for channel: OmniSettingsChannel) -> [Color] {
        switch channel {
        case .menuBarAndIcons:
            return [Color(red: 0.310, green: 0.275, blue: 0.898), Color(red: 0.388, green: 0.400, blue: 0.945)]
        case .themeAndConsole:
            return [Color(red: 0.659, green: 0.333, blue: 0.969), Color(red: 0.925, green: 0.282, blue: 0.600)]
        case .powerAndAwake:
            return [Color(red: 0.063, green: 0.725, blue: 0.506), Color(red: 0.020, green: 0.588, blue: 0.412)]
        case .hardwareAndNetwork:
            return [Color(red: 0.055, green: 0.647, blue: 0.914), Color(red: 0.145, green: 0.388, blue: 0.922)]
        case .performanceAndSensors:
            return [Color(red: 0.024, green: 0.714, blue: 0.831), Color(red: 0.051, green: 0.580, blue: 0.533)]
        case .clipboard:
            return [Color(red: 0.961, green: 0.620, blue: 0.043), Color(red: 0.918, green: 0.345, blue: 0.047)]
        case .automationAndAI:
            return [Color(red: 0.545, green: 0.361, blue: 0.965), Color(red: 0.925, green: 0.282, blue: 0.600)]
        case .generalAndAbout:
            return generalColors
        }
    }

    static let generalColors: [Color] = [
        Color(red: 0.392, green: 0.455, blue: 0.545),
        Color(red: 0.278, green: 0.333, blue: 0.412)
    ]

    static let aboutColors: [Color] = [
        Color(red: 0.961, green: 0.620, blue: 0.043),
        Color(red: 0.851, green: 0.467, blue: 0.024)
    ]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
                )
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}

@MainActor
private struct OmniSidebarVersionAccessoryView: View {
    @ObservedObject private var updater = OmniUpdaterController.shared
    let brandAccent: Color
    let usesDarkGlass: Bool

    var body: some View {
        HStack(spacing: 4) {
            if updater.availableUpdate != nil {
                Circle()
                    .fill(brandAccent)
                    .frame(width: 6, height: 6)
            }
            Text("v\(updater.currentVersion)")
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(usesDarkGlass ? Color.white.opacity(0.62) : Color.secondary)
                .fixedSize()
        }
    }
}

private struct OmniConditionalGlassSidebarModifier: ViewModifier {
    let usesLegacyGlassContainer: Bool
    let cornerRadius: CGFloat
    let tint: Color?
    let fallbackFillOpacity: Double
    let showsThemedRim: Bool
    let visualTheme: OmniVisualTheme
    let colorScheme: ColorScheme

    func body(content: Content) -> some View {
        if usesLegacyGlassContainer {
            content
                .omniGlassRounded(
                    cornerRadius: cornerRadius,
                    tint: tint,
                    interactive: false,
                    fallbackFillOpacity: fallbackFillOpacity
                )
                .overlay {
                    if showsThemedRim {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                OmniDesign.themeRimGradient(for: visualTheme, colorScheme: colorScheme),
                                lineWidth: 0.85
                            )
                            .allowsHitTesting(false)
                    }
                }
        } else {
            content
        }
    }
}
#endif
