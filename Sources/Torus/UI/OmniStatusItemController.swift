import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit

/// 自定义双图层状态栏微件覆盖视图 (OB-M3-01 & OB-M3-02)
/// 底层使用唯一 NSStatusBarButton 原生 image (isTemplate = true)，确保多个合体胶囊之间仅留精确 2~8pt 间距，
/// 同时完整保留 macOS 原生外观自适应、Space 拖拽与失焦变暗；顶层 CALayer 独立渲染全部胶囊彩色叠加态，且 hitTest 穿透点击。
@MainActor
public final class OmniDualLayerStatusView: NSView {
    private let chromaticOverlayLayer = CALayer()
    private var cachedChromaticImage: NSImage?
    private var chromaticImageSize: CGSize = .zero
    private var chromaticRasterScale: CGFloat = 2.0
    private var hoverTrackingArea: NSTrackingArea?
    /// 各菜单栏胶囊在局部视图坐标中的实时热区列表（用于多胶囊各自独立悬停预览）
    public var capsuleHotRects: [(kind: OmniMenuBarCapsuleKind, rect: CGRect)] = []
    /// 最新条带布局快照，用于在 AppKit `layout()` 更新 bounds 后实时同步重算热区
    public var stripLayout: OmniStatusBarStripLayout? {
        didSet {
            refreshCapsuleHotRects()
        }
    }
    /// 当前指针所在的胶囊类型（未悬停或不在状态栏热区时为 nil）
    public private(set) var hoveredCapsuleKind: OmniMenuBarCapsuleKind?
    public var onScrollWheelDelta: (@MainActor (Double, Bool) -> Void)?
    public var onHoverCapsuleChanged: (@MainActor (OmniMenuBarCapsuleKind?) -> Void)?

    override public init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        chromaticOverlayLayer.frame = bounds
        chromaticOverlayLayer.contentsGravity = .resize
        chromaticOverlayLayer.minificationFilter = .trilinear
        chromaticOverlayLayer.magnificationFilter = .linear
        layer?.addSublayer(chromaticOverlayLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 让鼠标左键/右键点击直接穿透到底层 NSStatusBarButton，避免子视图吞掉点击事件
    override public func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    override public func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override public func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        updateHoveredCapsule(from: event)
    }

    override public func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        updateHoveredCapsule(from: event)
    }

    override public func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if hoveredCapsuleKind != nil {
            hoveredCapsuleKind = nil
            onHoverCapsuleChanged?(nil)
        }
    }

    private func updateHoveredCapsule(from event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard bounds.contains(localPoint) else {
            if hoveredCapsuleKind != nil {
                hoveredCapsuleKind = nil
                onHoverCapsuleChanged?(nil)
            }
            return
        }
        let matched = capsuleHotRects.first(where: { $0.rect.contains(localPoint) })?.kind
        if matched != hoveredCapsuleKind {
            hoveredCapsuleKind = matched
            onHoverCapsuleChanged?(matched)
        }
    }

    private func updateChromaticOverlayGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        chromaticOverlayLayer.frame = OmniWidgetRenderer.centeredOverlayFrame(
            imageSize: chromaticImageSize,
            in: bounds
        )
        chromaticOverlayLayer.contentsScale = chromaticRasterScale
        CATransaction.commit()
    }

    public func refreshForBackingOrBoundsChange() {
        let targetScale = max(
            window?.backingScaleFactor ?? 2.0,
            NSScreen.screens.map(\.backingScaleFactor).max() ?? 2.0,
            2.0
        )
        if let cached = cachedChromaticImage, targetScale > chromaticRasterScale + 0.01 {
            applyChromaticImage(cached, scale: targetScale)
        } else {
            updateChromaticOverlayGeometry()
        }
    }

    override public func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refreshForBackingOrBoundsChange()
    }

    override public func layout() {
        super.layout()
        updateChromaticOverlayGeometry()
        refreshCapsuleHotRects()
    }

    public func refreshCapsuleHotRects() {
        guard let stripLayout else { return }
        let offsetX = max(0, (bounds.width - stripLayout.totalWidth) / 2.0)
        capsuleHotRects = stripLayout.slots.map { slot in
            (
                kind: slot.kind,
                rect: CGRect(
                    x: offsetX + slot.frame.minX,
                    y: 0,
                    width: slot.frame.width,
                    height: bounds.height
                )
            )
        }
    }

    public func applyChromaticImage(_ chromaticImg: NSImage?, scale: CGFloat) {
        cachedChromaticImage = chromaticImg
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let chromaticImg {
            let targetScale = max(
                scale,
                window?.backingScaleFactor ?? 2.0,
                NSScreen.screens.map(\.backingScaleFactor).max() ?? 2.0,
                2.0
            )
            if let rasterized = OmniWidgetRenderer.rasterizeChromaticCGImage(
                chromaticImg,
                preferredScale: targetScale
            ) {
                chromaticImageSize = chromaticImg.size
                chromaticRasterScale = rasterized.contentsScale
                chromaticOverlayLayer.frame = OmniWidgetRenderer.centeredOverlayFrame(
                    imageSize: chromaticImageSize,
                    in: bounds
                )
                chromaticOverlayLayer.contentsScale = rasterized.contentsScale
                chromaticOverlayLayer.contents = rasterized.cgImage
                chromaticOverlayLayer.isHidden = false
            } else {
                chromaticImageSize = .zero
                chromaticOverlayLayer.contents = nil
                chromaticOverlayLayer.isHidden = true
            }
        } else {
            chromaticImageSize = .zero
            chromaticOverlayLayer.contents = nil
            chromaticOverlayLayer.isHidden = true
        }
        CATransaction.commit()
    }
}

/// Menu Bar 单 NSStatusItem 合体多胶囊（剪贴板 + 会议麦 + 性能 + 主控制台）与 Dock 双表面控制器
@MainActor
public final class OmniStatusItemController: NSObject, NSViewToolTipOwner {
    public private(set) var statusItem: NSStatusItem
    public let dualLayerView: OmniDualLayerStatusView
    public let panel: OmniAnchoredPanel
    public let clipboardPanel: OmniClipboardFloatingPanel
    private var focusTimerStatusItem: NSStatusItem?

    private let dockDecider = OmniDockTileUpdateDecider()
    private var currentStripLayout = OmniStatusBarStripLayout.compute(activeCapsules: [.primary], iconSizePt: 24.0, primaryIconStyle: .prismCapsule)
    private var currentClipboardPreferences = OmniClipboardPreferences()
    private var scrollEventMonitor: Any?
    private var currentRightClickAction: OmniRightClickAction = .contextMenu
    private var screenParametersObserver: NSObjectProtocol?
    private var hoverEnabledCapsules: Set<OmniMenuBarCapsuleKind> = OmniMenuBarCapsuleKind.defaultHoverEnabledCapsules
    private var hoverAutoDismissesOnMouseLeave: Bool = OmniHoverPreviewPolicy.defaultAutoDismissesOnMouseLeave
    private var hoverOpenDelayMs: Int = OmniHoverPreviewPolicy.initialOpenDelayMilliseconds
    private var enablesScrollWheelVolumeControl: Bool = false
    private var activeHoverPreviewKind: OmniMenuBarCapsuleKind? = nil
    private var lastHoverOpenedAt: Date? = nil
    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var hoverPanelMonitorTask: Task<Void, Never>?
    private var lastPluginTooltip: String?
    private var lastNowPlayingTooltip: String?

    public var onToggleAwakeQuickAction: (@MainActor () -> Void)?
    public var onToggleMicMuteQuickAction: (@MainActor () -> Void)?
    public var onToggleOutputMuteQuickAction: (@MainActor () -> Void)?
    public var onToggleWiFiQuickAction: (@MainActor () -> Void)?
    public var onRefreshAllQuickAction: (@MainActor () -> Void)?
    public var onPresentVitalsDetailsRequested: (@MainActor () -> Void)?
    public var onPresentAudioDetailsRequested: (@MainActor () -> Void)?
    public var onShouldDismissVitalsIfAlreadyActive: (@MainActor () -> Bool)?
    public var onCapsuleActivated: (@MainActor (OmniMenuBarCapsuleKind) -> Void)?
    public var onShouldDismissForCapsule: (@MainActor (OmniMenuBarCapsuleKind) -> Bool)?
    public var onPresentSummaryRequested: (@MainActor () -> Void)?
    public var onIsSummaryRouteActive: (@MainActor () -> Bool)?
    public var onClipboardPanelWillOpen: (@MainActor () -> Void)?
    public var onToggleClipboardPauseQuickAction: (@MainActor (_ ignoreNextOnly: Bool) -> Void)?
    public var onResolveFrontmostWindowFrame: (@MainActor () -> CGRect?)?
    public var onOpenSettingsRequested: (@MainActor () -> Void)?
    public var onOpenIconGuideRequested: (@MainActor () -> Void)?
    public var onQuitRequested: (@MainActor () -> Void)?
    public var onNotchCollapsedCountChanged: (@MainActor (Int) -> Void)?
    /// 当处于首次启动新手引导未完成阶段时，拦截菜单栏左键点击并聚焦新手引导窗口，不弹出下拉面板。
    public var onShouldInterceptLeftClick: (@MainActor () -> Bool)?

    public init(panel: OmniAnchoredPanel, clipboardPanel: OmniClipboardFloatingPanel? = nil) {
        self.panel = panel
        self.clipboardPanel = clipboardPanel ?? OmniClipboardFloatingPanel()
        // 首次创建前预置最右侧 Preferred Position（仅当键不存在时写入，不覆盖用户手动 Command+拖动）
        OmniStatusItemPositionPolicy.seedPreferredPositionIfUnset(
            autosaveName: OmniStatusItemPositionPolicy.mainAutosaveName,
            defaultPosition: OmniStatusItemPositionPolicy.defaultMainPreferredPosition
        )
        let initialItem = NSStatusBar.system.statusItem(withLength: 22.0)
        self.statusItem = initialItem
        self.dualLayerView = OmniDualLayerStatusView(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        super.init()

        dualLayerView.onHoverCapsuleChanged = { [weak self] kind in
            self?.handleCapsuleHoverChanged(kind)
        }
        configureMainStatusItem(initialItem)

        self.panel.statusBarWindowProvider = { [weak self] in
            self?.statusItem.button?.window
        }
        self.clipboardPanel.statusBarWindowProvider = { [weak self] in
            self?.statusItem.button?.window
        }

        // 只要用户在面板内进行了交互点击（如下钻到下一层页面、拖动滑块、点击「返回主面板」等），
        // 立即锁定当前面板为固定状态：避免子页面高度变化或操作期间触发悬停自动收起，也避免扫过菜单栏被切走当前页。
        panel.onUserInteractedInsidePanel = { [weak self] in
            self?.pinHoverPreview()
        }
        self.clipboardPanel.onUserInteractedInsidePanel = { [weak self] in
            self?.pinHoverPreview()
        }

        // 只在启用滚轮调节且指针确实落在主胶囊上时响应滚轮调音；未开启时不拦截事件
        scrollEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.enablesScrollWheelVolumeControl else { return event }
            guard let button = self.statusItem.button, let win = button.window else { return event }
            let screenPoint = NSEvent.mouseLocation
            let stripScreenRect = win.convertToScreen(button.convert(button.bounds, to: nil))
            guard stripScreenRect.contains(screenPoint) else { return event }
            let hitKind = self.resolvedCapsuleKindForCurrentPointer(on: button, fallbackEvent: event)
            guard hitKind == .primary else { return event }
            self.dualLayerView.onScrollWheelDelta?(Double(event.scrollingDeltaY), event.hasPreciseScrollingDeltas)
            return nil
        }

        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let button = self.statusItem.button else { return }
                self.dualLayerView.frame = button.bounds
                self.dualLayerView.refreshForBackingOrBoundsChange()
            }
        }
    }

    /// 注销本地事件监听（应用退出时调用）
    public func invalidate() {
        if let observer = screenParametersObserver {
            NotificationCenter.default.removeObserver(observer)
            screenParametersObserver = nil
        }
        hoverOpenTask?.cancel()
        hoverOpenTask = nil
        hoverCloseTask?.cancel()
        hoverCloseTask = nil
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = nil
        if let monitor = scrollEventMonitor {
            NSEvent.removeMonitor(monitor)
            scrollEventMonitor = nil
        }
        if let item = focusTimerStatusItem {
            NSStatusBar.system.removeStatusItem(item)
            focusTimerStatusItem = nil
        }
    }

    private func configureMainStatusItem(_ item: NSStatusItem) {
        item.autosaveName = OmniStatusItemPositionPolicy.mainAutosaveName
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(handleStatusButtonClick(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseUp])
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        dualLayerView.removeFromSuperview()
        dualLayerView.frame = button.bounds
        dualLayerView.autoresizingMask = [.width, .height]
        button.addSubview(dualLayerView)
    }

    /// 将菜单栏主图标（及已挂载的专注计时器胶囊）一键归位到第三方状态栏图标的最右侧区域
    public func resetStatusItemPositionToRightmost() {
        let wasVisible = statusItem.isVisible
        let currentLength = max(22.0, statusItem.length)
        let currentImage = statusItem.button?.image

        NSStatusBar.system.removeStatusItem(statusItem)
        OmniStatusItemPositionPolicy.resetPreferredPositionToRightmost(
            autosaveName: OmniStatusItemPositionPolicy.mainAutosaveName,
            defaultPosition: OmniStatusItemPositionPolicy.defaultMainPreferredPosition
        )

        let recreated = NSStatusBar.system.statusItem(withLength: currentLength)
        statusItem = recreated
        configureMainStatusItem(recreated)
        recreated.button?.image = currentImage
        recreated.isVisible = wasVisible
        if let button = recreated.button {
            dualLayerView.frame = button.bounds
            dualLayerView.refreshForBackingOrBoundsChange()
        }

        if let existingFocusItem = focusTimerStatusItem {
            let focusVisible = existingFocusItem.isVisible
            let focusLength = existingFocusItem.length
            let focusImage = existingFocusItem.button?.image
            let focusTitle = existingFocusItem.button?.title ?? ""
            let focusFont = existingFocusItem.button?.font
            NSStatusBar.system.removeStatusItem(existingFocusItem)
            OmniStatusItemPositionPolicy.resetPreferredPositionToRightmost(
                autosaveName: OmniStatusItemPositionPolicy.focusTimerAutosaveName,
                defaultPosition: OmniStatusItemPositionPolicy.defaultFocusTimerPreferredPosition
            )
            let recreatedFocus = NSStatusBar.system.statusItem(withLength: focusLength)
            recreatedFocus.autosaveName = OmniStatusItemPositionPolicy.focusTimerAutosaveName
            if let btn = recreatedFocus.button {
                btn.target = self
                btn.action = #selector(focusTimerStatusItemClicked(_:))
                btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
                btn.image = focusImage
                btn.imagePosition = .imageLeading
                btn.title = focusTitle
                btn.font = focusFont
            }
            recreatedFocus.isVisible = focusVisible
            focusTimerStatusItem = recreatedFocus
        }
    }

    /// 专注计时器激活且开启上栏显示时，按需创建独立状态栏胶囊显示倒计时；空闲立即移除不占位
    public func syncFocusTimerStatusItem(snapshot: OmniFocusTimerSnapshot, now: Date = Date()) {
        guard let badgeText = snapshot.menuBarBadgeText(at: now),
              statusItem.isVisible else {
            if let existing = focusTimerStatusItem {
                NSStatusBar.system.removeStatusItem(existing)
                focusTimerStatusItem = nil
            }
            return
        }
        let item: NSStatusItem
        if let existing = focusTimerStatusItem {
            item = existing
        } else {
            OmniStatusItemPositionPolicy.seedPreferredPositionIfUnset(
                autosaveName: OmniStatusItemPositionPolicy.focusTimerAutosaveName,
                defaultPosition: OmniStatusItemPositionPolicy.defaultFocusTimerPreferredPosition
            )
            let created = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            created.autosaveName = OmniStatusItemPositionPolicy.focusTimerAutosaveName
            if let btn = created.button {
                btn.target = self
                btn.action = #selector(focusTimerStatusItemClicked(_:))
                btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            focusTimerStatusItem = created
            item = created
        }
        guard let btn = item.button else { return }
        let symbolName = snapshot.phase == .paused
            ? "pause.circle.fill"
            : (snapshot.mode == .pomodoro && snapshot.isBreakPhase ? "cup.and.saucer.fill" : "timer")
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            img.isTemplate = true
            btn.image = img
            btn.imagePosition = .imageLeading
        }
        btn.title = " \(badgeText)"
        btn.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
    }

    @objc private func focusTimerStatusItemClicked(_ sender: NSStatusBarButton) {
        if let onShouldInterceptLeftClick, onShouldInterceptLeftClick() {
            return
        }
        onPresentSummaryRequested?()
        panel.toggle(anchoredTo: sender)
    }

    public func render(
        scene: OmniSceneState,
        skipDockUpdate: Bool = false,
        isClipboardPaused: Bool = false,
        clipboardIgnoresNextOnly: Bool = false,
        clipboardRecentCopyText: String? = nil,
        nowPlayingMarqueeOffsetPt: CGFloat = 0
    ) {
        currentRightClickAction = scene.rightClickAction
        currentClipboardPreferences = scene.clipboardPreferences
        lastPluginTooltip = scene.localPluginSnapshot?.tooltip
        if scene.nowPlaying.hasMetadata {
            let track = scene.nowPlaying
            lastNowPlayingTooltip = track.artist.isEmpty ? track.title : "\(track.title) · \(track.artist)"
        } else {
            lastNowPlayingTooltip = nil
        }
        enablesScrollWheelVolumeControl = scene.enablesScrollWheelVolumeControl
        hoverEnabledCapsules = scene.hoverEnabledCapsules
        hoverAutoDismissesOnMouseLeave = scene.hoverAutoDismissesOnMouseLeave
        hoverOpenDelayMs = OmniHoverPreviewPolicy.clampedOpenDelayMilliseconds(scene.hoverOpenDelayMs)
        if !hoverAutoDismissesOnMouseLeave {
            hoverCloseTask?.cancel()
            hoverCloseTask = nil
            hoverPanelMonitorTask?.cancel()
            hoverPanelMonitorTask = nil
        }
        if let activeKind = activeHoverPreviewKind,
           !OmniHoverPreviewPolicy.isHoverEnabled(for: activeKind, enabledCapsules: hoverEnabledCapsules) {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            pinHoverPreview()
        }
        statusItem.isVisible = (scene.iconPlacement != .dock)

        // 菜单栏实际物理高度约 24pt，渲染直径上限钳制至 26pt 防上下裁切；Dock 独立渲染保持 128px 高清
        let iconPt = CGFloat(max(16.0, min(26.0, scene.iconSizePt)))
        let orderedActiveCapsules = scene.activeMenuBarCapsules

        let recentCopyToDraw = (scene.showsClipboardCapsule && scene.clipboardPreferences.showRecentCopyInMenuBar)
            ? clipboardRecentCopyText
            : nil
        let trailingWidth = OmniWidgetRenderer.clipboardTrailingTextWidth(for: recentCopyToDraw)

        let targetScreen = statusItem.button?.window?.screen ?? NSScreen.main
        let maxNotchSafeWidth: CGFloat = {
            guard let screen = targetScreen,
                  let leftArea = screen.auxiliaryTopLeftArea,
                  let rightArea = screen.auxiliaryTopRightArea,
                  leftArea.width > 0,
                  rightArea.width > 0 else {
                return 0
            }
            // 刘海屏右侧辅助区域需为系统时钟、控制中心与聚焦等图标预留安全宽度
            let reservedSystemWidth: CGFloat = 148.0
            return max(110.0, rightArea.width - reservedSystemWidth)
        }()
        let hasNowPlayingMeta = scene.nowPlaying.hasMetadata
        let notchResolution = OmniNotchOverflowGuard.resolve(
            orderedActiveCapsules: orderedActiveCapsules,
            maxAllowedWidthPt: maxNotchSafeWidth,
            iconSizePt: iconPt,
            spacing: scene.capsuleSpacingPreset,
            clipboardTrailingTextWidthPt: trailingWidth,
            primaryIconStyle: scene.primaryIconStyle,
            nowPlayingHasMetadata: hasNowPlayingMeta,
            enabled: scene.autoCollapseCapsulesForNotch && maxNotchSafeWidth > 0
        )
        onNotchCollapsedCountChanged?(notchResolution.collapsed.count)
        let activeCapsules = notchResolution.visible
        let finalTrailingWidth = activeCapsules.contains(.clipboard) ? trailingWidth : 0.0

        let stripLayout = OmniStatusBarStripLayout.compute(
            activeCapsules: activeCapsules,
            iconSizePt: iconPt,
            barHeight: iconPt,
            spacing: scene.capsuleSpacingPreset,
            clipboardTrailingTextWidthPt: finalTrailingWidth,
            primaryIconStyle: scene.primaryIconStyle,
            nowPlayingHasMetadata: hasNowPlayingMeta
        )
        currentStripLayout = stripLayout
        statusItem.length = stripLayout.totalWidth

        let maxScreenScale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2.0
        let windowScale = statusItem.button?.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let renderScale = max(windowScale, maxScreenScale, 2.0)
        let (templateImg, chromaticImg) = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
            layout: stripLayout,
            iconPt: iconPt,
            scale: renderScale,
            scene: scene,
            isClipboardPaused: isClipboardPaused,
            clipboardIgnoresNextOnly: clipboardIgnoresNextOnly,
            clipboardRecentCopyText: recentCopyToDraw,
            nowPlayingMarqueeOffsetPt: nowPlayingMarqueeOffsetPt
        )
        if let button = statusItem.button {
            button.imageScaling = .scaleNone
            button.image = templateImg
            dualLayerView.frame = button.bounds
            dualLayerView.stripLayout = stripLayout
            let offsetX = max(0, (button.bounds.width - stripLayout.totalWidth) / 2.0)
            button.removeAllToolTips()
            for slot in stripLayout.slots {
                let tipRect = CGRect(
                    x: offsetX + slot.frame.minX,
                    y: 0,
                    width: slot.frame.width,
                    height: button.bounds.height
                )
                button.addToolTip(tipRect, owner: self, userData: nil)
            }
        }
        dualLayerView.applyChromaticImage(chromaticImg, scale: renderScale)

        guard !skipDockUpdate else { return }
        // 同步更新 Dock 图标（带分桶防抖 + 品牌蓝/静态/圆角瓷砖渲染）
        let decider = self.dockDecider
        Task { @MainActor in
            let shouldRedrawDock = await decider.shouldRedrawDock(for: scene)
            if shouldRedrawDock {
                if OmniWidgetRenderer.shouldUseNativeStaticAppIcon(for: scene) {
                    NSApp.applicationIconImage = nil
                } else {
                    NSApp.applicationIconImage = OmniWidgetRenderer.renderDockIcon(scene: scene, pixelSize: 128)
                }
                NSApp.dockTile.display()
            }
        }
    }

    @objc public func view(
        _ view: NSView,
        stringForToolTip tag: NSView.ToolTipTag,
        point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        guard let button = statusItem.button else { return OmniL10n.tr("statusItem.toolTip") }
        let kind = capsuleHitKind(atButtonLocalPoint: point, on: button)
        switch kind {
        case .clipboard: return OmniL10n.tr("capsule.clipboard.toolTip")
        case .focusMic: return OmniL10n.tr("capsule.focusMic.toolTip")
        case .vitals: return OmniL10n.tr("capsule.vitals.toolTip")
        case .cpu: return OmniL10n.tr("capsule.cpu.toolTip")
        case .gpu: return OmniL10n.tr("capsule.gpu.toolTip")
        case .memory: return OmniL10n.tr("capsule.memory.toolTip")
        case .network: return OmniL10n.tr("capsule.network.toolTip")
        case .temperature: return OmniL10n.tr("capsule.temperature.toolTip")
        case .fps: return OmniL10n.tr("capsule.fps.toolTip")
        case .disk: return OmniL10n.tr("capsule.disk.toolTip")
        case .power: return OmniL10n.tr("capsule.power.toolTip")
        case .nowPlaying:
            return lastNowPlayingTooltip ?? OmniL10n.tr("capsule.nowPlaying.toolTip")
        case .workBreak:
            return OmniL10n.tr("workBreak.title")
        case .plugin: return lastPluginTooltip ?? OmniL10n.tr("capsule.plugin.toolTip")
        case .primary: return OmniL10n.tr("statusItem.toolTip")
        }
    }

    /// 主动展开或切换主控制台面板
    public func presentPanelOnStartup() {
        clipboardPanel.dismissPanel()
        guard let button = statusItem.button else { return }
        let rect = screenRect(for: .primary, on: button)
        panel.present(anchoredToScreenRect: rect, on: button.window?.screen)
    }

    public func toggleMainPanelFromHotKey() {
        clipboardPanel.dismissPanel()
        guard let button = statusItem.button else { return }
        if onShouldInterceptLeftClick?() == true { return }
        let rect = screenRect(for: .primary, on: button)
        panel.toggle(anchoredToScreenRect: rect, on: button.window?.screen)
    }

    /// 主动展开独立剪贴板浮窗（若已显示则置顶聚焦）
    public func openClipboardPanel(forcedPosition: OmniClipboardPopupPosition? = .statusItem) {
        if clipboardPanel.isVisible {
            clipboardPanel.makeKeyAndOrderFront(nil)
            return
        }
        toggleClipboardPanel(forcedPosition: forcedPosition)
    }

    /// 通过全局热键呼出/切换独立剪贴板浮窗（默认遵循 popupPosition = .cursor 并启用长按循环）
    public func toggleClipboardPanelFromHotKey(combo: OmniHotKeyCombo?) {
        if onShouldInterceptLeftClick?() == true { return }
        pinHoverPreview()
        panel.dismissPanel()
        onClipboardPanelWillOpen?()
        let anchorInfo = resolvedClipboardAnchor()
        if let combo {
            clipboardPanel.toggleViaHotKey(
                combo: combo,
                preferences: currentClipboardPreferences,
                statusAnchorRect: anchorInfo.rect,
                statusScreen: anchorInfo.screen,
                activeWindowFrame: onResolveFrontmostWindowFrame?()
            )
        } else {
            toggleClipboardPanel(forcedPosition: nil)
        }
    }

    /// 呼出或收起独立剪贴板浮窗（点击菜单栏胶囊时固定锚定胶囊正下方）
    public func toggleClipboardPanel(forcedPosition: OmniClipboardPopupPosition? = .statusItem) {
        if onShouldInterceptLeftClick?() == true { return }
        pinHoverPreview()
        panel.dismissPanel()
        if clipboardPanel.isVisible {
            clipboardPanel.dismissPanel()
            return
        }
        onClipboardPanelWillOpen?()
        let anchorInfo = resolvedClipboardAnchor()
        clipboardPanel.present(
            preferences: currentClipboardPreferences,
            forcedPosition: forcedPosition,
            statusAnchorRect: anchorInfo.rect,
            statusScreen: anchorInfo.screen,
            activeWindowFrame: onResolveFrontmostWindowFrame?(),
            activatedViaHotKeyCombo: nil
        )
    }

    private func resolvedClipboardAnchor() -> (rect: CGRect?, screen: NSScreen?) {
        if let button = statusItem.button,
           button.window != nil,
           statusItem.isVisible {
            let anchorKind: OmniMenuBarCapsuleKind = currentStripLayout.slot(for: .clipboard) != nil ? .clipboard : .primary
            let rect = screenRect(for: anchorKind, on: button)
            if rect.width > 0 {
                return (rect, button.window?.screen)
            }
        }
        return (nil, nil)
    }

    private func capsuleHitKind(atButtonLocalPoint point: NSPoint, on button: NSStatusBarButton) -> OmniMenuBarCapsuleKind {
        let offsetX = max(0, (button.bounds.width - currentStripLayout.totalWidth) / 2.0)
        return currentStripLayout.hitTest(pointX: point.x - offsetX) ?? .primary
    }

    /// 优先用物理全局指针坐标 (`NSEvent.mouseLocation`) 结合各槽位屏幕热区解析命中胶囊，
    /// 彻底回避 macOS 26 跨窗口 / 失焦点击 `NSStatusBarButton` 时 `event.window == nil` 导致的局部坐标漂移错位。
    private func resolvedCapsuleKindForCurrentPointer(
        on button: NSStatusBarButton,
        fallbackEvent: NSEvent?
    ) -> OmniMenuBarCapsuleKind {
        if button.window != nil {
            let slotRects = currentStripLayout.slots.map { slot in
                (kind: slot.kind, rect: screenRect(for: slot.kind, on: button))
            }
            if let resolved = OmniStatusBarHitResolver.resolveCapsule(
                screenPoint: NSEvent.mouseLocation,
                slotScreenRects: slotRects
            ) {
                return resolved
            }
        }
        if let event = fallbackEvent,
           let buttonWindow = button.window,
           event.window === buttonWindow {
            let localPoint = button.convert(event.locationInWindow, from: nil)
            return capsuleHitKind(atButtonLocalPoint: localPoint, on: button)
        }
        return dualLayerView.hoveredCapsuleKind ?? .primary
    }

    private func screenRect(for slotKind: OmniMenuBarCapsuleKind, on button: NSStatusBarButton) -> CGRect {
        guard let win = button.window else { return .zero }
        if let slot = currentStripLayout.slot(for: slotKind) {
            let offsetX = max(0, (button.bounds.width - currentStripLayout.totalWidth) / 2.0)
            let localRect = CGRect(
                x: offsetX + slot.frame.minX,
                y: 0,
                width: slot.frame.width,
                height: button.bounds.height
            )
            return win.convertToScreen(button.convert(localRect, to: nil))
        }
        return win.convertToScreen(button.convert(button.bounds, to: nil))
    }

    @objc private func handleStatusButtonClick(_ sender: NSStatusBarButton) {
        hoverOpenTask?.cancel()
        hoverOpenTask = nil
        guard let event = NSApp.currentEvent else {
            if onShouldInterceptLeftClick?() == true { return }
            pinHoverPreview()
            clipboardPanel.dismissPanel()
            onPresentSummaryRequested?()
            panel.toggle(anchoredToScreenRect: screenRect(for: .primary, on: sender), on: sender.window?.screen)
            return
        }

        let hitKind = resolvedCapsuleKindForCurrentPointer(on: sender, fallbackEvent: event)
        let isRightClick = (event.type == .rightMouseUp
            || event.type == .rightMouseDown
            || event.modifierFlags.contains(.control))

        if isRightClick {
            pinHoverPreview()
            panel.dismissPanel()
            clipboardPanel.dismissPanel()
            if hitKind == .primary {
                performRightClickAction(for: statusItem, anchoredTo: sender)
            } else {
                presentContextMenu(for: statusItem, anchoredTo: sender)
            }
            return
        }

        // 保留 macOS 原生 Command + 拖拽重排状态栏图标的手势
        if event.modifierFlags.contains(.command) {
            return
        }

        if onShouldInterceptLeftClick?() == true { return }

        let shouldPinActiveHoverOnClick = OmniHoverPreviewPolicy.shouldPinInsteadOfDismissOnIconClick(
            autoDismissesOnMouseLeave: hoverAutoDismissesOnMouseLeave,
            elapsedSinceHoverOpen: lastHoverOpenedAt.map { Date().timeIntervalSince($0) }
        )

        switch hitKind {
        case .clipboard:
            let modMask = OmniClipboardModifierMask(nsFlags: event.modifierFlags)
            if modMask.contains(.option) {
                onToggleClipboardPauseQuickAction?(modMask.contains(.shift))
            } else if clipboardPanel.isVisible && activeHoverPreviewKind == .clipboard && shouldPinActiveHoverOnClick {
                // 移出自动收起模式或刚悬停弹出的瞬间单击：锁定为固定浮窗而非立即闪关
                pinHoverPreview()
            } else {
                toggleClipboardPanel(forcedPosition: .statusItem)
            }
        case .focusMic:
            onToggleMicMuteQuickAction?()
        case .workBreak:
            let shouldPinWB = (panel.isVisible && activeHoverPreviewKind == .workBreak && shouldPinActiveHoverOnClick)
            pinHoverPreview()
            if shouldPinWB {
                return
            }
            if panel.isVisible, onShouldDismissForCapsule?(.workBreak) == true {
                panel.dismissPanel()
                return
            }
            clipboardPanel.dismissPanel()
            onCapsuleActivated?(.workBreak)
            if let btn = statusItem.button {
                let anchorRect = screenRect(for: .workBreak, on: btn)
                panel.present(anchoredToScreenRect: anchorRect, on: btn.window?.screen)
            }
        case .vitals:
            let shouldPinVitals = (panel.isVisible && activeHoverPreviewKind == .vitals && shouldPinActiveHoverOnClick)
            pinHoverPreview()
            if shouldPinVitals {
                return
            }
            clipboardPanel.dismissPanel()
            if panel.isVisible && (onShouldDismissVitalsIfAlreadyActive?() == true) {
                panel.dismissPanel()
                return
            }
            onPresentVitalsDetailsRequested?()
            panel.present(anchoredToScreenRect: screenRect(for: .vitals, on: sender), on: sender.window?.screen)
        case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .nowPlaying, .plugin:
            let shouldPinSameCapsule = (panel.isVisible && activeHoverPreviewKind == hitKind && shouldPinActiveHoverOnClick)
            pinHoverPreview()
            if shouldPinSameCapsule {
                return
            }
            clipboardPanel.dismissPanel()
            if panel.isVisible && (onShouldDismissForCapsule?(hitKind) == true) {
                panel.dismissPanel()
                return
            }
            onCapsuleActivated?(hitKind)
            panel.present(anchoredToScreenRect: screenRect(for: hitKind, on: sender), on: sender.window?.screen)
        case .primary:
            clipboardPanel.dismissPanel()
            if panel.isVisible && activeHoverPreviewKind == .primary && shouldPinActiveHoverOnClick {
                // 移出自动收起模式或刚悬停弹出的瞬间单击主图标：锁定为固定面板而不是闪关
                pinHoverPreview()
                return
            }
            pinHoverPreview()
            if panel.isVisible && (onIsSummaryRouteActive?() ?? true) {
                panel.dismissPanel()
                return
            }
            onPresentSummaryRequested?()
            panel.present(anchoredToScreenRect: screenRect(for: .primary, on: sender), on: sender.window?.screen)
        }
    }

    public func clearHoverPreviewStateIfPanelsHidden() {
        if !panel.isVisible && !clipboardPanel.isVisible {
            pinHoverPreview()
        }
    }

    private func pinHoverPreview() {
        activeHoverPreviewKind = nil
        lastHoverOpenedAt = nil
        hoverCloseTask?.cancel()
        hoverCloseTask = nil
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = nil
    }

    private func handleCapsuleHoverChanged(_ kind: OmniMenuBarCapsuleKind?) {
        guard onShouldInterceptLeftClick?() != true else { return }

        if activeHoverPreviewKind != nil && !panel.isVisible && !clipboardPanel.isVisible {
            activeHoverPreviewKind = nil
            lastHoverOpenedAt = nil
        }

        guard let kind,
              OmniHoverPreviewPolicy.isHoverEnabled(for: kind, enabledCapsules: hoverEnabledCapsules) else {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            if hoverAutoDismissesOnMouseLeave,
               activeHoverPreviewKind != nil,
               (panel.isVisible || clipboardPanel.isVisible),
               hoverPanelMonitorTask == nil {
                scheduleHoverPreviewDismissCheck()
            }
            return
        }

        hoverCloseTask?.cancel()
        hoverCloseTask = nil
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = nil

        // 若已有用户主动固定的面板/浮窗，悬停其他图标时不劫持已固定界面
        if activeHoverPreviewKind == nil && (panel.isVisible || clipboardPanel.isVisible) {
            return
        }

        if activeHoverPreviewKind == kind {
            let currentlyVisible = (kind == .clipboard) ? clipboardPanel.isVisible : panel.isVisible
            if currentlyVisible { return }
        }

        let delayNs = OmniHoverPreviewPolicy.switchDelayNanoseconds(
            currentPreview: activeHoverPreviewKind,
            initialOpenDelayMs: hoverOpenDelayMs
        )
        hoverOpenTask?.cancel()
        hoverOpenTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNs)
            guard !Task.isCancelled, let self else { return }
            guard NSEvent.pressedMouseButtons == 0 else { return }
            guard OmniHoverPreviewPolicy.isHoverEnabled(for: kind, enabledCapsules: self.hoverEnabledCapsules) else {
                return
            }
            if self.activeHoverPreviewKind == nil && (self.panel.isVisible || self.clipboardPanel.isVisible) {
                return
            }
            guard let button = self.statusItem.button else { return }
            // 延时到期后二次核验物理鼠标指针仍在当前胶囊热区内，防止快速扫过或 macOS 偶发漏发 mouseExited 导致误触弹出
            let hotRect = self.screenRect(for: kind, on: button).insetBy(dx: -2, dy: -2)
            guard hotRect.width > 0, NSMouseInRect(NSEvent.mouseLocation, hotRect, false) else {
                return
            }
            self.presentHoverPreview(for: kind, on: button)
        }
    }

    private func presentHoverPreview(for kind: OmniMenuBarCapsuleKind, on button: NSStatusBarButton) {
        activeHoverPreviewKind = kind
        lastHoverOpenedAt = Date()
        let anchorRect = screenRect(for: kind, on: button)
        let targetScreen = button.window?.screen

        switch kind {
        case .clipboard:
            panel.dismissPanel()
            if !clipboardPanel.isVisible {
                onClipboardPanelWillOpen?()
                clipboardPanel.present(
                    preferences: currentClipboardPreferences,
                    forcedPosition: .statusItem,
                    statusAnchorRect: anchorRect,
                    statusScreen: targetScreen,
                    activeWindowFrame: onResolveFrontmostWindowFrame?(),
                    activatedViaHotKeyCombo: nil
                )
            }
        case .focusMic:
            clipboardPanel.dismissPanel()
            onPresentAudioDetailsRequested?()
        case .workBreak:
            clipboardPanel.dismissPanel()
            onCapsuleActivated?(.workBreak)
            panel.present(anchoredToScreenRect: anchorRect, on: targetScreen)
        case .vitals:
            clipboardPanel.dismissPanel()
            onPresentVitalsDetailsRequested?()
            panel.present(anchoredToScreenRect: anchorRect, on: targetScreen)
        case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .nowPlaying, .plugin:
            clipboardPanel.dismissPanel()
            onCapsuleActivated?(kind)
            panel.present(anchoredToScreenRect: anchorRect, on: targetScreen)
        case .primary:
            clipboardPanel.dismissPanel()
            onPresentSummaryRequested?()
            panel.present(anchoredToScreenRect: anchorRect, on: targetScreen)
        }
        if hoverAutoDismissesOnMouseLeave {
            monitorHoverUntilPointerLeaves()
        }
    }

    private func dismissActiveHoverPreview() {
        let closingKind = activeHoverPreviewKind
        activeHoverPreviewKind = nil
        lastHoverOpenedAt = nil
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = nil
        if closingKind == .clipboard {
            clipboardPanel.dismissPanel()
        } else {
            panel.dismissPanel()
        }
    }

    private func scheduleHoverPreviewDismissCheck() {
        hoverCloseTask?.cancel()
        hoverCloseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled, let self, self.activeHoverPreviewKind != nil else { return }
            guard self.panel.isVisible || self.clipboardPanel.isVisible else {
                self.activeHoverPreviewKind = nil
                return
            }
            if self.isPointerOverStatusOrPanel() {
                self.monitorHoverUntilPointerLeaves()
            } else {
                self.dismissActiveHoverPreview()
            }
        }
    }

    private func monitorHoverUntilPointerLeaves() {
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = Task { @MainActor [weak self] in
            var outsideTicks = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled, let self, self.activeHoverPreviewKind != nil else { return }
                guard self.panel.isVisible || self.clipboardPanel.isVisible else {
                    self.activeHoverPreviewKind = nil
                    return
                }
                outsideTicks = OmniHoverPreviewPolicy.nextOutsideTickCount(
                    current: outsideTicks,
                    isPointerInsideOrProtected: self.isPointerOverStatusOrPanel()
                )
                if OmniHoverPreviewPolicy.shouldDismissHoverPreview(outsideTicks: outsideTicks) {
                    self.dismissActiveHoverPreview()
                    return
                }
            }
        }
    }

    private func isPointerOverStatusOrPanel() -> Bool {
        if NSEvent.pressedMouseButtons != 0 { return true }
        if panel.attachedSheet != nil || clipboardPanel.attachedSheet != nil { return true }
        if let key = NSApp.keyWindow {
            let isMenuLike = key.level == .popUpMenu
                || NSStringFromClass(type(of: key)).contains("Menu")
            if isMenuLike { return true }
        }
        if panel.isVisible && (panel.firstResponder is NSTextView) { return true }
        if clipboardPanel.isVisible && (clipboardPanel.suppressAutoClose || clipboardPanel.firstResponder is NSTextView) {
            return true
        }

        let loc = NSEvent.mouseLocation
        if panel.isVisible {
            let bridgePanelRect = panel.frame.insetBy(dx: -8, dy: -4).union(
                CGRect(x: panel.frame.minX, y: panel.frame.maxY, width: panel.frame.width, height: 22)
            )
            if NSMouseInRect(loc, bridgePanelRect, false) { return true }
        }
        if clipboardPanel.isVisible {
            let bridgeClipRect = clipboardPanel.frame.insetBy(dx: -8, dy: -4).union(
                CGRect(x: clipboardPanel.frame.minX, y: clipboardPanel.frame.maxY, width: clipboardPanel.frame.width, height: 22)
            )
            if NSMouseInRect(loc, bridgeClipRect, false) { return true }
        }
        if let button = statusItem.button, let win = button.window {
            let stripRect = win.convertToScreen(button.convert(button.bounds, to: nil)).insetBy(dx: -4, dy: -4)
            if NSMouseInRect(loc, stripRect, false) { return true }
        }
        return false
    }

    private func performRightClickAction(for item: NSStatusItem, anchoredTo button: NSStatusBarButton) {
        switch currentRightClickAction {
        case .contextMenu:
            presentContextMenu(for: item, anchoredTo: button)
        case .toggleMute:
            onToggleOutputMuteQuickAction?()
        case .toggleMicMute:
            onToggleMicMuteQuickAction?()
        case .toggleAwake:
            onToggleAwakeQuickAction?()
        case .toggleWiFi:
            onToggleWiFiQuickAction?()
        case .refreshStatus:
            onRefreshAllQuickAction?()
        case .openSettings:
            onOpenSettingsRequested?()
        }
    }

    private func presentContextMenu(for item: NSStatusItem, anchoredTo button: NSStatusBarButton) {
        let menu = NSMenu(title: "Torus")
        let settingsItem = NSMenuItem(
            title: OmniL10n.tr("menu.settings"),
            action: #selector(handleOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let clipboardMenuItem = NSMenuItem(
            title: OmniL10n.tr("menu.openClipboard"),
            action: #selector(handleOpenClipboardFromMenu),
            keyEquivalent: "v"
        )
        clipboardMenuItem.target = self
        menu.addItem(clipboardMenuItem)

        let guideItem = NSMenuItem(
            title: OmniL10n.tr("menu.iconGuide"),
            action: #selector(handleOpenIconGuide),
            keyEquivalent: "g"
        )
        guideItem.target = self
        menu.addItem(guideItem)

        menu.addItem(.separator())
        let awakeItem = NSMenuItem(
            title: OmniL10n.tr("menu.awakeToggle"),
            action: #selector(handleQuickAwakeToggle),
            keyEquivalent: "a"
        )
        awakeItem.target = self
        menu.addItem(awakeItem)

        let muteOutItem = NSMenuItem(
            title: OmniL10n.tr("menu.muteToggle"),
            action: #selector(handleQuickOutputMuteToggle),
            keyEquivalent: ""
        )
        muteOutItem.target = self
        menu.addItem(muteOutItem)

        let micItem = NSMenuItem(
            title: OmniL10n.tr("menu.micMuteToggle"),
            action: #selector(handleQuickMicMuteToggle),
            keyEquivalent: "m"
        )
        micItem.target = self
        menu.addItem(micItem)

        let refreshItem = NSMenuItem(
            title: OmniL10n.tr("menu.refreshStatus"),
            action: #selector(handleQuickRefreshAll),
            keyEquivalent: "r"
        )
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(
            title: OmniL10n.tr("menu.quit"),
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
        let _ = item
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func handleOpenSettings() {
        onOpenSettingsRequested?()
    }

    @objc private func handleOpenClipboardFromMenu() {
        toggleClipboardPanel()
    }

    @objc private func handleOpenIconGuide() {
        onOpenIconGuideRequested?()
    }

    @objc private func handleQuickAwakeToggle() {
        onToggleAwakeQuickAction?()
    }

    @objc private func handleQuickOutputMuteToggle() {
        onToggleOutputMuteQuickAction?()
    }

    @objc private func handleQuickMicMuteToggle() {
        onToggleMicMuteQuickAction?()
    }

    @objc private func handleQuickRefreshAll() {
        onRefreshAllQuickAction?()
    }

    @objc private func handleQuit() {
        onQuitRequested?()
        NSApp.terminate(nil)
    }
}
#endif
