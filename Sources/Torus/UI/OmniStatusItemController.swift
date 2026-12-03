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
    private var hoverTrackingArea: NSTrackingArea?
    /// 主胶囊在局部视图中的热区（多胶囊合体时仅对主胶囊生效悬停预览）
    public var hoverHotRect: CGRect? {
        didSet {
            if hoverHotRect != oldValue {
                updateTrackingAreas()
            }
        }
    }
    public var onScrollWheelDelta: (@MainActor (Double, Bool) -> Void)?
    public var onHoverChanged: (@MainActor (Bool) -> Void)?

    override public init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        chromaticOverlayLayer.frame = bounds
        chromaticOverlayLayer.contentsGravity = .center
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
        let targetRect = hoverHotRect ?? bounds
        let area = NSTrackingArea(
            rect: targetRect,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override public func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    override public func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }

    override public func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        chromaticOverlayLayer.frame = bounds
        CATransaction.commit()
    }

    public func applyChromaticImage(_ chromaticImg: NSImage?, scale: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        chromaticOverlayLayer.contentsScale = scale
        if let chromaticImg {
            var rect = CGRect(origin: .zero, size: chromaticImg.size)
            chromaticOverlayLayer.contents = chromaticImg.cgImage(forProposedRect: &rect, context: nil, hints: nil)
            chromaticOverlayLayer.isHidden = false
        } else {
            chromaticOverlayLayer.contents = nil
            chromaticOverlayLayer.isHidden = true
        }
        CATransaction.commit()
    }
}

/// Menu Bar 单 NSStatusItem 合体多胶囊（剪贴板 + 会议麦 + 性能 + 主控制台）与 Dock 双表面控制器
@MainActor
public final class OmniStatusItemController: NSObject, NSViewToolTipOwner {
    public let statusItem: NSStatusItem
    public let dualLayerView: OmniDualLayerStatusView
    public let panel: OmniAnchoredPanel
    public let clipboardPanel: OmniClipboardFloatingPanel

    private let dockDecider = OmniDockTileUpdateDecider()
    private var currentStripLayout = OmniStatusBarStripLayout.compute(activeCapsules: [.primary], iconSizePt: 24.0)
    private var currentClipboardPreferences = OmniClipboardPreferences()
    private var scrollEventMonitor: Any?
    private var currentRightClickAction: OmniRightClickAction = .contextMenu
    private var enablesHoverToOpenPanel: Bool = false
    private var isHoverPreviewActive: Bool = false
    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var hoverPanelMonitorTask: Task<Void, Never>?
    private var lastPluginTooltip: String?

    public var onToggleAwakeQuickAction: (@MainActor () -> Void)?
    public var onToggleMicMuteQuickAction: (@MainActor () -> Void)?
    public var onToggleOutputMuteQuickAction: (@MainActor () -> Void)?
    public var onToggleWiFiQuickAction: (@MainActor () -> Void)?
    public var onRefreshAllQuickAction: (@MainActor () -> Void)?
    public var onPresentVitalsDetailsRequested: (@MainActor () -> Void)?
    public var onShouldDismissVitalsIfAlreadyActive: (@MainActor () -> Bool)?
    public var onCapsuleActivated: (@MainActor (OmniMenuBarCapsuleKind) -> Void)?
    public var onShouldDismissForCapsule: (@MainActor (OmniMenuBarCapsuleKind) -> Bool)?
    public var onPresentSummaryRequested: (@MainActor () -> Void)?
    public var onClipboardPanelWillOpen: (@MainActor () -> Void)?
    public var onToggleClipboardPauseQuickAction: (@MainActor (_ ignoreNextOnly: Bool) -> Void)?
    public var onResolveFrontmostWindowFrame: (@MainActor () -> CGRect?)?
    public var onOpenSettingsRequested: (@MainActor () -> Void)?
    public var onOpenIconGuideRequested: (@MainActor () -> Void)?
    public var onQuitRequested: (@MainActor () -> Void)?
    /// 当处于首次启动新手引导未完成阶段时，拦截菜单栏左键点击并聚焦新手引导窗口，不弹出下拉面板。
    public var onShouldInterceptLeftClick: (@MainActor () -> Bool)?

    public init(panel: OmniAnchoredPanel, clipboardPanel: OmniClipboardFloatingPanel? = nil) {
        self.panel = panel
        self.clipboardPanel = clipboardPanel ?? OmniClipboardFloatingPanel()
        self.statusItem = NSStatusBar.system.statusItem(withLength: 28.0)
        self.dualLayerView = OmniDualLayerStatusView(frame: NSRect(x: 0, y: 0, width: 28, height: 22))
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusButtonClick(_:))
            button.sendAction(on: [.leftMouseDown, .rightMouseUp])
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            dualLayerView.frame = button.bounds
            dualLayerView.autoresizingMask = [.width, .height]
            dualLayerView.onHoverChanged = { [weak self] entering in
                self?.handleStatusHover(entering: entering)
            }
            button.addSubview(dualLayerView)
        }

        self.panel.statusBarWindowProvider = { [weak self] in
            self?.statusItem.button?.window
        }
        self.clipboardPanel.statusBarWindowProvider = { [weak self] in
            self?.statusItem.button?.window
        }

        panel.onUserInteractedInsidePanel = { [weak self] in
            self?.pinHoverPreview()
        }

        // 只接受指针确实落在主胶囊上的滚轮调音；面板、设置窗口以及其他胶囊不受误伤
        scrollEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let button = self.statusItem.button, event.window === button.window else { return event }
            let point = button.convert(event.locationInWindow, from: nil)
            guard button.bounds.contains(point) else { return event }
            let hitKind = self.capsuleHitKind(atButtonLocalPoint: point, on: button)
            guard hitKind == .primary else { return event }
            self.dualLayerView.onScrollWheelDelta?(Double(event.scrollingDeltaY), event.hasPreciseScrollingDeltas)
            return nil
        }
    }

    /// 注销本地事件监听（应用退出时调用）
    public func invalidate() {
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
    }

    public func render(
        scene: OmniSceneState,
        skipDockUpdate: Bool = false,
        isClipboardPaused: Bool = false,
        clipboardIgnoresNextOnly: Bool = false,
        clipboardRecentCopyText: String? = nil
    ) {
        currentRightClickAction = scene.rightClickAction
        currentClipboardPreferences = scene.clipboardPreferences
        lastPluginTooltip = scene.localPluginSnapshot?.tooltip
        enablesHoverToOpenPanel = scene.enablesHoverToOpenPanel
        if !enablesHoverToOpenPanel {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            pinHoverPreview()
        }
        statusItem.isVisible = (scene.iconPlacement != .dock)

        // 菜单栏实际物理高度约 24pt，渲染直径上限钳制至 26pt 防上下裁切；Dock 独立渲染保持 128px 高清
        let iconPt = CGFloat(max(16.0, min(26.0, scene.iconSizePt)))
        let activeCapsules = scene.activeMenuBarCapsules

        let recentCopyToDraw = (scene.showsClipboardCapsule && scene.clipboardPreferences.showRecentCopyInMenuBar)
            ? clipboardRecentCopyText
            : nil
        let trailingWidth = OmniWidgetRenderer.clipboardTrailingTextWidth(for: recentCopyToDraw)

        let stripLayout = OmniStatusBarStripLayout.compute(
            activeCapsules: activeCapsules,
            iconSizePt: iconPt,
            barHeight: iconPt,
            spacing: scene.capsuleSpacingPreset,
            clipboardTrailingTextWidthPt: trailingWidth
        )
        currentStripLayout = stripLayout
        statusItem.length = stripLayout.totalWidth

        let scale = statusItem.button?.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let (templateImg, chromaticImg) = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
            layout: stripLayout,
            iconPt: iconPt,
            scale: scale,
            scene: scene,
            isClipboardPaused: isClipboardPaused,
            clipboardIgnoresNextOnly: clipboardIgnoresNextOnly,
            clipboardRecentCopyText: recentCopyToDraw
        )
        if let button = statusItem.button {
            button.imageScaling = .scaleNone
            button.image = templateImg
            dualLayerView.frame = button.bounds
            if let primarySlot = stripLayout.slot(for: .primary) {
                let offsetX = max(0, (button.bounds.width - stripLayout.totalWidth) / 2.0)
                dualLayerView.hoverHotRect = CGRect(
                    x: offsetX + primarySlot.frame.minX,
                    y: 0,
                    width: primarySlot.frame.width,
                    height: button.bounds.height
                )
            } else {
                dualLayerView.hoverHotRect = nil
            }
            button.removeAllToolTips()
            for slot in stripLayout.slots {
                let offsetX = max(0, (button.bounds.width - stripLayout.totalWidth) / 2.0)
                let tipRect = CGRect(
                    x: offsetX + slot.frame.minX,
                    y: 0,
                    width: slot.frame.width,
                    height: button.bounds.height
                )
                button.addToolTip(tipRect, owner: self, userData: nil)
            }
        }
        dualLayerView.applyChromaticImage(chromaticImg, scale: scale)

        guard !skipDockUpdate else { return }
        // 同步更新 Dock 图标（带分桶防抖 + 圆角瓷砖渲染）
        let decider = self.dockDecider
        Task { @MainActor in
            let shouldRedrawDock = await decider.shouldRedrawDock(for: scene)
            if shouldRedrawDock {
                NSApp.applicationIconImage = OmniWidgetRenderer.renderDockIcon(scene: scene, pixelSize: 128)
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

        let localPoint = sender.convert(event.locationInWindow, from: nil)
        let hitKind = capsuleHitKind(atButtonLocalPoint: localPoint, on: sender)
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

        switch hitKind {
        case .clipboard:
            let modMask = OmniClipboardModifierMask(nsFlags: event.modifierFlags)
            if modMask.contains(.option) {
                onToggleClipboardPauseQuickAction?(modMask.contains(.shift))
            } else {
                toggleClipboardPanel(forcedPosition: .statusItem)
            }
        case .focusMic:
            onToggleMicMuteQuickAction?()
        case .vitals:
            pinHoverPreview()
            clipboardPanel.dismissPanel()
            if panel.isVisible && (onShouldDismissVitalsIfAlreadyActive?() == true) {
                panel.dismissPanel()
                return
            }
            onPresentVitalsDetailsRequested?()
            panel.present(anchoredToScreenRect: screenRect(for: .vitals, on: sender), on: sender.window?.screen)
        case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power:
            pinHoverPreview()
            clipboardPanel.dismissPanel()
            if panel.isVisible && (onShouldDismissForCapsule?(hitKind) == true) {
                panel.dismissPanel()
                return
            }
            onCapsuleActivated?(hitKind)
            panel.present(anchoredToScreenRect: screenRect(for: hitKind, on: sender), on: sender.window?.screen)
        case .plugin:
            pinHoverPreview()
            clipboardPanel.dismissPanel()
            panel.dismissPanel()
            onCapsuleActivated?(.plugin)
        case .primary:
            clipboardPanel.dismissPanel()
            if panel.isVisible && isHoverPreviewActive {
                // 悬停预览期间单击图标：直接锁定为固定面板而不是关闭
                pinHoverPreview()
                return
            }
            pinHoverPreview()
            if panel.isVisible {
                panel.dismissPanel()
                return
            }
            onPresentSummaryRequested?()
            panel.present(anchoredToScreenRect: screenRect(for: .primary, on: sender), on: sender.window?.screen)
        }
    }

    private func pinHoverPreview() {
        isHoverPreviewActive = false
        hoverCloseTask?.cancel()
        hoverCloseTask = nil
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = nil
    }

    private func handleStatusHover(entering: Bool) {
        guard enablesHoverToOpenPanel else { return }
        guard onShouldInterceptLeftClick?() != true else { return }
        if entering {
            hoverCloseTask?.cancel()
            hoverCloseTask = nil
            hoverPanelMonitorTask?.cancel()
            hoverPanelMonitorTask = nil
            guard !panel.isVisible else { return }
            hoverOpenTask?.cancel()
            hoverOpenTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard !Task.isCancelled, let self, self.enablesHoverToOpenPanel else { return }
                guard !self.panel.isVisible, let button = self.statusItem.button else { return }
                self.clipboardPanel.dismissPanel()
                self.isHoverPreviewActive = true
                self.onPresentSummaryRequested?()
                let rect = self.screenRect(for: .primary, on: button)
                self.panel.present(anchoredToScreenRect: rect, on: button.window?.screen)
            }
        } else {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            guard isHoverPreviewActive, panel.isVisible else { return }
            scheduleHoverPreviewDismissCheck()
        }
    }

    private func scheduleHoverPreviewDismissCheck() {
        hoverCloseTask?.cancel()
        hoverCloseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled, let self, self.isHoverPreviewActive, self.panel.isVisible else { return }
            if self.isPointerOverStatusOrPanel() {
                self.monitorHoverUntilPointerLeaves()
            } else {
                self.isHoverPreviewActive = false
                self.panel.dismissPanel()
            }
        }
    }

    private func monitorHoverUntilPointerLeaves() {
        hoverPanelMonitorTask?.cancel()
        hoverPanelMonitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled, let self, self.isHoverPreviewActive, self.panel.isVisible else { return }
                if !self.isPointerOverStatusOrPanel() {
                    self.isHoverPreviewActive = false
                    self.panel.dismissPanel()
                    return
                }
            }
        }
    }

    private func isPointerOverStatusOrPanel() -> Bool {
        let loc = NSEvent.mouseLocation
        let bridgePanelRect = panel.frame.insetBy(dx: -8, dy: -4).union(
            CGRect(x: panel.frame.minX, y: panel.frame.maxY, width: panel.frame.width, height: 18)
        )
        if NSMouseInRect(loc, bridgePanelRect, false) { return true }
        if let button = statusItem.button, button.window != nil {
            let primaryRect = screenRect(for: .primary, on: button).insetBy(dx: -3, dy: -4)
            if NSMouseInRect(loc, primaryRect, false) { return true }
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
