import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 全局热键驱动状态（短按切换开关 vs 长按连续循环选择）
public enum OmniClipboardHotkeySessionState: Sendable, Equatable {
    case toggle
    case opening
    case cycle
}

/// 独立可拖动、可缩放、支持侧滑预览展开的剪贴板浮窗宿主面板
@MainActor
public final class OmniClipboardFloatingPanel: NSPanel, NSWindowDelegate {
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localPointerMonitor: Any?
    private var globalPointerMonitor: Any?
    private var hotKeyMonitor: Any?
    private var resignKeyObserver: Any?
    private var resignActiveObserver: Any?
    private var wasPointerInsidePanel = false

    public var popupPosition: OmniClipboardPopupPosition = .cursor
    public var slideoutPlacement: OmniSlideoutPlacement = .right
    public var isSlideoutExpanded: Bool = false
    public var slideoutWidth: CGFloat = 360
    public var contentWidth: CGFloat = 420
    public var minContentWidth: CGFloat = 320
    public var minHeight: CGFloat = 280

    /// 当弹窗内正在打开编辑 Sheet 或确认 Alert 时设为 true，阻止点击或失焦误关闭
    public var suppressAutoClose: Bool = false

    public var onVisibilityChanged: (@MainActor (Bool) -> Void)?
    public var onGeometryPersisted: (@MainActor (_ width: CGFloat, _ height: CGFloat, _ relX: CGFloat, _ relY: CGFloat, _ previewWidth: CGFloat) -> Void)?
    public var onSlideoutPlacementChanged: (@MainActor (OmniSlideoutPlacement) -> Void)?
    public var onMainColumnWidthChanged: (@MainActor (CGFloat) -> Void)?
    public var onCycleStepRequested: (@MainActor () -> Void)?
    public var onCycleCommitRequested: (@MainActor (_ modifiers: OmniClipboardModifierMask) -> Void)?
    public var onPressedPinnedOrIndexShortcut: (@MainActor (_ keyCode: UInt16, _ modifiers: OmniClipboardModifierMask) -> Bool)?
    public var onPointerMovedInPanel: (@MainActor (_ windowPoint: NSPoint, _ screenPoint: NSPoint) -> Void)?
    public var onUserInteractedInsidePanel: (@MainActor () -> Void)?
    public var statusBarWindowProvider: (@MainActor () -> NSWindow?)?

    private var activeHotKeyCombo: OmniHotKeyCombo?
    private var hotKeySessionState: OmniClipboardHotkeySessionState = .toggle
    private var isResizingSlideout = false
    private var baseContentOriginBeforeSlideout: CGPoint?

    override public var isMovable: Bool {
        get { popupPosition != .statusItem }
        set {}
    }

    override public var canBecomeKey: Bool { true }
    override public var canBecomeMain: Bool { true }

    override public func performClose(_ sender: Any?) {
        dismissPanel()
    }

    public init(
        contentRect: NSRect = NSRect(
            x: 0,
            y: 0,
            width: OmniClipboardPreferences.defaultWindowWidth,
            height: OmniClipboardPreferences.defaultWindowHeight
        )
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .resizable, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        self.delegate = self
        self.animationBehavior = .none
        self.isFloatingPanel = true
        self.level = .statusBar
        self.collectionBehavior = [.auxiliary, .stationary, .moveToActiveSpace, .fullScreenAuxiliary]
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = true
        self.becomesKeyOnlyIfNeeded = false
        self.hidesOnDeactivate = false
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.titlebarSeparatorStyle = .none
        self.acceptsMouseMovedEvents = true
        self.ignoresMouseEvents = false

        self.standardWindowButton(.closeButton)?.isHidden = true
        self.standardWindowButton(.miniaturizeButton)?.isHidden = true
        self.standardWindowButton(.zoomButton)?.isHidden = true
    }

    public func setRootContent<Content: View>(_ view: Content) {
        let wrapped = view
            .ignoresSafeArea()
        let hosting = OmniFirstMouseHostingView(rootView: wrapped)
        hosting.autoresizingMask = [.width, .height]
        self.contentView = hosting
        applyRoundedContentMask()
    }

    public func applyRoundedContentMask(radius: CGFloat = OmniDesign.panelCornerRadius) {
        for targetView in [contentView, contentView?.superview].compactMap({ $0 }) {
            targetView.wantsLayer = true
            targetView.layer?.cornerRadius = radius
            targetView.layer?.cornerCurve = .continuous
            targetView.layer?.masksToBounds = true
            targetView.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    /// 按偏好位置（指针 / 状态栏 / 窗口居中 / 屏幕居中 / 记忆位置）呈现在屏幕
    public func present(
        preferences: OmniClipboardPreferences,
        forcedPosition: OmniClipboardPopupPosition? = nil,
        statusAnchorRect: CGRect? = nil,
        statusScreen: NSScreen? = nil,
        activeWindowFrame: CGRect? = nil,
        activatedViaHotKeyCombo: OmniHotKeyCombo? = nil
    ) {
        let effectivePosition = forcedPosition ?? preferences.popupPosition
        popupPosition = effectivePosition
        contentWidth = max(minContentWidth, CGFloat(preferences.windowWidth))
        slideoutWidth = max(240, CGFloat(preferences.previewWidth))
        isSlideoutExpanded = false
        baseContentOriginBeforeSlideout = nil

        let targetScreen = resolveTargetScreen(
            position: effectivePosition,
            screenIndex: preferences.popupScreenIndex,
            statusScreen: statusScreen,
            anchorRect: statusAnchorRect
        )
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let panelHeight = min(max(minHeight, CGFloat(preferences.windowHeight)), max(minHeight, visibleFrame.height - 24))
        let panelWidth = min(contentWidth, max(minContentWidth, visibleFrame.width - 24))
        contentWidth = panelWidth
        onMainColumnWidthChanged?(panelWidth)

        let targetSize = NSSize(width: panelWidth, height: panelHeight)
        let origin = OmniClipboardPopupGeometry.origin(
            position: effectivePosition,
            panelSize: targetSize,
            screenVisibleFrame: visibleFrame,
            cursorLocation: NSEvent.mouseLocation,
            statusAnchorRect: statusAnchorRect,
            activeWindowFrame: activeWindowFrame,
            savedRelativeOrigin: CGPoint(x: preferences.savedRelativeWindowX, y: preferences.savedRelativeWindowY)
        )

        self.setFrame(NSRect(origin: origin, size: targetSize), display: true)
        applyRoundedContentMask()
        updateSlideoutPlacement(screenFrame: visibleFrame)

        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        self.makeKeyAndOrderFront(nil)
        self.orderFrontRegardless()

        if let combo = activatedViaHotKeyCombo {
            activeHotKeyCombo = combo
            hotKeySessionState = .opening
        } else {
            activeHotKeyCombo = nil
            hotKeySessionState = .toggle
        }

        installMonitors()
        onVisibilityChanged?(true)
    }

    public func toggleViaHotKey(
        combo: OmniHotKeyCombo,
        preferences: OmniClipboardPreferences,
        statusAnchorRect: CGRect?,
        statusScreen: NSScreen?,
        activeWindowFrame: CGRect?
    ) {
        if !self.isVisible {
            present(
                preferences: preferences,
                forcedPosition: nil,
                statusAnchorRect: statusAnchorRect,
                statusScreen: statusScreen,
                activeWindowFrame: activeWindowFrame,
                activatedViaHotKeyCombo: combo
            )
            return
        }
        if hotKeySessionState == .toggle {
            dismissPanel()
        }
    }

    public func dismissPanel() {
        removeMonitors()
        activeHotKeyCombo = nil
        hotKeySessionState = .toggle
        isSlideoutExpanded = false
        baseContentOriginBeforeSlideout = nil
        guard self.isVisible else { return }
        self.orderOut(nil)
        onVisibilityChanged?(false)
    }

    /// 展开或收起侧滑预览栏，依据屏幕剩余空间向左或向右切换宽度并钳制于屏幕内
    public func setSlideoutExpanded(_ expanded: Bool, previewWidth: CGFloat, animated: Bool = false) {
        slideoutWidth = max(240, previewWidth)
        guard isSlideoutExpanded != expanded else { return }

        let visible = (self.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if expanded {
            updateSlideoutPlacement(screenFrame: visible)
            baseContentOriginBeforeSlideout = self.frame.origin
            contentWidth = self.frame.width
            onMainColumnWidthChanged?(contentWidth)
        }

        isSlideoutExpanded = expanded
        let desiredWidth = expanded ? (contentWidth + slideoutWidth) : contentWidth
        let targetWidth = min(desiredWidth, max(minContentWidth, visible.width - 16))
        var targetOrigin = self.frame.origin
        if expanded {
            if slideoutPlacement == .left {
                targetOrigin.x -= (targetWidth - contentWidth)
            }
        } else {
            if let savedBase = baseContentOriginBeforeSlideout {
                targetOrigin.x = savedBase.x
            } else if slideoutPlacement == .left {
                targetOrigin.x += slideoutWidth
            }
            baseContentOriginBeforeSlideout = nil
        }

        let targetSize = NSSize(width: targetWidth, height: self.frame.height)
        let clampedOrigin = OmniClipboardPopupGeometry.clampOrigin(
            targetOrigin,
            panelSize: targetSize,
            toVisibleFrame: visible
        )
        let targetFrame = NSRect(origin: clampedOrigin, size: targetSize)

        isResizingSlideout = true
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                self.animator().setFrame(targetFrame, display: true)
            } completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.isResizingSlideout = false
                    self?.applyRoundedContentMask()
                }
            }
        } else {
            self.setFrame(targetFrame, display: true)
            isResizingSlideout = false
            applyRoundedContentMask()
        }
    }

    /// 通过拖拽中缝更新侧滑预览宽度并保持窗口锚点稳定
    public func adjustSlideoutWidth(to newPreviewWidth: CGFloat) {
        let clamped = max(240, min(580, newPreviewWidth.rounded()))
        guard isSlideoutExpanded else {
            slideoutWidth = clamped
            return
        }
        let delta = clamped - slideoutWidth
        slideoutWidth = clamped
        var frame = self.frame
        frame.size.width = contentWidth + clamped
        if slideoutPlacement == .left {
            frame.origin.x -= delta
        }
        isResizingSlideout = true
        self.setFrame(frame, display: true)
        isResizingSlideout = false
        persistCurrentGeometry()
    }

    // MARK: - NSWindowDelegate

    public func windowDidMove(_ notification: Notification) {
        guard !isResizingSlideout, let screenFrame = (self.screen ?? NSScreen.main)?.visibleFrame else { return }
        if isSlideoutExpanded {
            baseContentOriginBeforeSlideout = nil
        } else {
            updateSlideoutPlacement(screenFrame: screenFrame)
        }
        persistCurrentGeometry()
    }

    public func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        var result = frameSize
        let minW = isSlideoutExpanded ? (minContentWidth + 240) : minContentWidth
        result.width = max(minW, result.width)
        result.height = max(minHeight, result.height)
        return result
    }

    public func windowDidEndLiveResize(_ notification: Notification) {
        guard !isResizingSlideout else { return }
        if isSlideoutExpanded {
            let proposedPreview = max(240, self.frame.width - contentWidth)
            slideoutWidth = proposedPreview
        } else {
            contentWidth = self.frame.width
            onMainColumnWidthChanged?(contentWidth)
        }
        applyRoundedContentMask()
        persistCurrentGeometry()
    }

    public func windowDidResignKey(_ notification: Notification) {
        guard !suppressAutoClose, NSApp.alertWindow == nil, self.attachedSheet == nil else { return }
        if let sbWin = statusBarWindowProvider?() {
            if NSApp.currentEvent?.window === sbWin
                || (sbWin.frame.contains(NSEvent.mouseLocation) && NSEvent.pressedMouseButtons != 0) {
                return
            }
        }
        if let key = NSApp.keyWindow {
            let cls = NSStringFromClass(type(of: key))
            if key.level == .popUpMenu || cls.contains("Menu") {
                return
            }
        }
        dismissPanel()
    }

    // MARK: - 坐标计算与热键循环

    private func resolveTargetScreen(
        position: OmniClipboardPopupPosition,
        screenIndex: Int,
        statusScreen: NSScreen?,
        anchorRect: CGRect?
    ) -> NSScreen? {
        let allScreens = NSScreen.screens
        if position == .statusItem {
            if let statusScreen { return statusScreen }
            if let anchorRect {
                return allScreens.first { NSMouseInRect(CGPoint(x: anchorRect.midX, y: anchorRect.midY), $0.frame, false) }
            }
        }
        if (position == .center || position == .lastPosition), screenIndex > 0, (screenIndex - 1) < allScreens.count {
            return allScreens[screenIndex - 1]
        }
        let pointer = NSEvent.mouseLocation
        return allScreens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? NSScreen.main ?? allScreens.first
    }

    private func updateSlideoutPlacement(screenFrame: CGRect) {
        let next = OmniClipboardPopupGeometry.preferredSlideoutPlacement(
            panelFrame: self.frame,
            slideoutWidth: slideoutWidth,
            screenFrame: screenFrame
        )
        if next != slideoutPlacement {
            slideoutPlacement = next
            onSlideoutPlacementChanged?(next)
        }
    }

    private func persistCurrentGeometry() {
        let visible = (self.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        guard visible.width > 0, visible.height > 0 else { return }
        let widthToSave = isSlideoutExpanded ? contentWidth : self.frame.width
        let heightToSave = self.frame.height
        let baseMinX = (isSlideoutExpanded && slideoutPlacement == .left)
            ? (self.frame.minX + slideoutWidth)
            : self.frame.minX
        let anchorX = baseMinX + widthToSave / 2.0 - visible.minX
        let anchorY = self.frame.maxY - visible.minY
        let relX = max(0.0, min(1.0, anchorX / visible.width))
        let relY = max(0.0, min(1.0, anchorY / visible.height))
        onGeometryPersisted?(widthToSave, heightToSave, relX, relY, slideoutWidth)
    }

    private func installMonitors() {
        removeMonitors()
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.suppressAutoClose else { return }
                if let sbWin = self.statusBarWindowProvider?(),
                   sbWin.frame.contains(NSEvent.mouseLocation) {
                    return
                }
                self.dismissPanel()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            let eventWin = event.window
            let shouldClose: Bool = MainActor.assumeIsolated {
                guard let self, !self.suppressAutoClose else { return false }
                guard let eventWin else { return false }
                if eventWin === self || eventWin === self.attachedSheet {
                    self.onUserInteractedInsidePanel?()
                    return false
                }
                if let sbWin = self.statusBarWindowProvider?(), eventWin === sbWin { return false }
                let cls = NSStringFromClass(type(of: eventWin))
                if eventWin.level == .popUpMenu || cls.contains("Menu") { return false }
                return true
            }
            if shouldClose {
                Task { @MainActor [weak self] in
                    self?.dismissPanel()
                }
            }
            return event
        }
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.suppressAutoClose else { return }
                self.dismissPanel()
            }
        }
        hotKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let eventType = event.type
            let keyCode = event.keyCode
            let modFlags = OmniClipboardModifierMask(nsFlags: event.modifierFlags)
            let handled: Bool = MainActor.assumeIsolated {
                guard let self, self.isVisible, !self.suppressAutoClose else { return false }
                return self.handleCycleOrPinEvent(type: eventType, keyCode: keyCode, modifiers: modFlags)
            }
            return handled ? nil : event
        }
        localPointerMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .scrollWheel]) { [weak self] event in
            let eventType = event.type
            let dispatchedSync: Bool = MainActor.assumeIsolated {
                guard let self, self.isVisible else { return true }
                if eventType == .mouseMoved {
                    self.dispatchPointerHitCheck()
                    return true
                }
                return false
            }
            if !dispatchedSync && eventType == .scrollWheel {
                Task { @MainActor [weak self] in
                    guard let self, self.isVisible else { return }
                    self.dispatchPointerHitCheck()
                }
            }
            return event
        }
        globalPointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.dispatchPointerHitCheck()
            }
        }
    }

    private func dispatchPointerHitCheck() {
        guard isVisible,
              !suppressAutoClose,
              attachedSheet == nil,
              NSApp.alertWindow == nil else {
            return
        }
        if let keyWin = NSApp.keyWindow {
            let cls = NSStringFromClass(type(of: keyWin))
            if keyWin.level == .popUpMenu || cls.contains("Menu") {
                return
            }
        }
        let screenPoint = NSEvent.mouseLocation
        let inside = frame.contains(screenPoint)
        guard inside || wasPointerInsidePanel else { return }
        wasPointerInsidePanel = inside
        let windowPoint = convertPoint(fromScreen: screenPoint)
        onPointerMovedInPanel?(windowPoint, screenPoint)
    }

    private func handleCycleOrPinEvent(
        type: NSEvent.EventType,
        keyCode: UInt16,
        modifiers: OmniClipboardModifierMask
    ) -> Bool {
        if type == .keyDown, let handledPinned = onPressedPinnedOrIndexShortcut?(keyCode, modifiers), handledPinned {
            return true
        }
        guard let combo = activeHotKeyCombo else { return false }

        if type == .keyDown && UInt32(keyCode) == combo.keyCode {
            if hotKeySessionState == .opening {
                hotKeySessionState = .cycle
            }
            if hotKeySessionState == .cycle {
                onCycleStepRequested?()
                return true
            }
            let expectedMods = carbonToMask(combo.modifiers)
            if hotKeySessionState == .toggle && modifiers == expectedMods {
                dismissPanel()
                return true
            }
        } else if type == .flagsChanged {
            if hotKeySessionState == .cycle && modifiers.isEmpty {
                hotKeySessionState = .toggle
                activeHotKeyCombo = nil
                onCycleCommitRequested?([])
                return true
            }
            if hotKeySessionState == .opening && modifiers.isEmpty {
                hotKeySessionState = .toggle
                activeHotKeyCombo = nil
            }
        }
        return false
    }

    private func carbonToMask(_ carbon: UInt32) -> OmniClipboardModifierMask {
        var mask: OmniClipboardModifierMask = []
        if (carbon & OmniHotKeyCombo.commandMask) != 0 { mask.insert(.command) }
        if (carbon & OmniHotKeyCombo.optionMask) != 0 { mask.insert(.option) }
        if (carbon & OmniHotKeyCombo.shiftMask) != 0 { mask.insert(.shift) }
        if (carbon & OmniHotKeyCombo.controlMask) != 0 { mask.insert(.control) }
        return mask
    }

    private func removeMonitors() {
        wasPointerInsidePanel = false
        if let m = globalMouseMonitor {
            NSEvent.removeMonitor(m)
            globalMouseMonitor = nil
        }
        if let m = localMouseMonitor {
            NSEvent.removeMonitor(m)
            localMouseMonitor = nil
        }
        if let m = localPointerMonitor {
            NSEvent.removeMonitor(m)
            localPointerMonitor = nil
        }
        if let m = globalPointerMonitor {
            NSEvent.removeMonitor(m)
            globalPointerMonitor = nil
        }
        if let m = hotKeyMonitor {
            NSEvent.removeMonitor(m)
            hotKeyMonitor = nil
        }
        if let obs = resignActiveObserver {
            NotificationCenter.default.removeObserver(obs)
            resignActiveObserver = nil
        }
    }
}

private extension NSApplication {
    var alertWindow: NSWindow? {
        windows.first { $0.className == "_NSAlertPanel" || $0.level == .modalPanel }
    }
}
#endif
