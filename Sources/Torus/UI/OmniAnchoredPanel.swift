import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit
import SwiftUI

/// 支持首次点击直达（First-Mouse）且禁用隐式窗口尺寸约束的宿主视图。
/// 彻底消除 `.nonactivatingPanel` 首次点击吞事件、以及 `NSHostingView.sizingOptions` 自动布局约束导致的底部按钮热区偏移。
@MainActor
public final class OmniFirstMouseHostingView<Content: View>: NSHostingView<Content> {
    required public init(rootView: Content) {
        super.init(rootView: rootView)
        self.sizingOptions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

/// 无箭头锚定悬浮面板 (`OmniAnchoredPanel` — OB-M4-01)
/// 直接继承自 NSPanel，使用 [.borderless, .nonactivatingPanel]，彻底解决 NSPopover 带来的顶部三角箭头与全屏 Space 跳走问题
@MainActor
public final class OmniAnchoredPanel: NSPanel {
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var localMouseMonitor: Any?
    private var resignKeyObserver: Any?
    private var resignActiveObserver: Any?
    public var onPanelVisibilityChanged: (@MainActor (Bool) -> Void)?
    /// 面板展开动效（由设置持久化驱动）。
    public var openAnimation: OmniPanelOpenAnimation = .fade
    private weak var rootHostingView: NSView?
    private var hostContainerView: NSView?
    private var nativeGlassView: AnyObject?
    /// 当面板根据当前屏幕 `visibleFrame` 钳制实际宽高时回调，驱动 ViewModel 与窗口尺寸 1:1 严格对齐。
    public var designSize: NSSize = NSSize(width: OmniDesign.panelWidth, height: OmniDesign.panelHeight)
    public var onEffectiveSizeResolved: (@MainActor (CGSize) -> Void)?
    public var onEffectiveHeightResolved: (@MainActor (CGFloat) -> Void)?
    public var onUserInteractedInsidePanel: (@MainActor () -> Void)?
    public var statusBarWindowProvider: (@MainActor () -> NSWindow?)?
    /// 是否由面板底层默认拦截 Esc 关闭窗口（剪贴板浮窗等需优先按 Esc 清空搜索框时设为 false）
    public var interceptsEscapeKey: Bool = true

    /// 尺寸必须与 `OmniDesign.panelWidth / panelHeight`（也就是
    /// `OmniConsoleView.body` 的 `.frame`）一致。历史上这里是 412×660 而 SwiftUI 根视图
    /// 是 412×720，60pt 的错位让窗口边缘露出直角透明框，并使底部按钮的命中区域
    /// 偏出窗口 bounds 而点击无反应。
    public init(contentRect: NSRect = NSRect(
        x: 0, y: 0,
        width: OmniDesign.panelWidth,
        height: OmniDesign.panelHeight
    )) {
        self.designSize = contentRect.size
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.isOpaque = false
        self.backgroundColor = .clear
        // 窗口阴影保留，但 contentView 会被 applyRoundedContentMask() 裁成圆角：
        // transparent borderless 窗口的阴影由窗口 backing store 的 alpha 形状推导，
        // 圆角内容 → 圆角阴影，不会再出现矩形阴影框。
        self.hasShadow = true
        self.level = .statusBar
        // 严禁开启 isMovableByWindowBackground，否则拖拽音量/亮度滑块或滑动 ScrollView 时会被窗口拖拽劫持导致卡顿断触
        self.isMovableByWindowBackground = false
        self.becomesKeyOnlyIfNeeded = false
        self.acceptsMouseMovedEvents = true
        self.hidesOnDeactivate = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    /// 安装 SwiftUI 根视图到稳定的中间容器中：
    /// 保证在切换 `NSGlassEffectView` / 普通 `NSView` 作为窗口根 `contentView` 时，无需销毁或重建 `NSHostingView`。
    public func installRootContent(_ view: NSView) {
        self.rootHostingView = view
        let container: NSView
        if let existing = hostContainerView {
            container = existing
        } else {
            let fresh = NSView(frame: NSRect(origin: .zero, size: designSize))
            fresh.wantsLayer = true
            fresh.autoresizingMask = [.width, .height]
            self.hostContainerView = fresh
            container = fresh
        }

        if view.superview !== container {
            view.removeFromSuperview()
            view.autoresizingMask = [.width, .height]
            view.frame = container.bounds
            container.addSubview(view)
        }

        if self.contentView !== container && nativeGlassView == nil {
            self.contentView = container
        }
    }

    /// 同步窗口级 `NSGlassEffectView` 宿主材质（仅 macOS 26+ 且启用液态玻璃时启用，避免与 SwiftUI 层双重堆叠）。
    public func syncNativeGlassBackdrop(
        usesNativeGlass: Bool,
        prefersClearStyle: Bool,
        tintColor: NSColor?,
        cornerRadius: CGFloat = OmniDesign.panelCornerRadius
    ) {
        guard let container = hostContainerView ?? self.contentView else { return }
        if hostContainerView == nil {
            hostContainerView = container
        }

        #if compiler(>=6.2)
        if #available(macOS 26.0, *), usesNativeGlass {
            let glassView: NSGlassEffectView
            if let existing = nativeGlassView as? NSGlassEffectView {
                glassView = existing
            } else {
                let created = NSGlassEffectView(frame: NSRect(origin: .zero, size: frame.size))
                created.autoresizingMask = [.width, .height]
                nativeGlassView = created
                glassView = created
            }

            let targetStyle: NSGlassEffectView.Style = prefersClearStyle ? .clear : .regular
            if glassView.style != targetStyle {
                glassView.style = targetStyle
            }
            if abs(glassView.cornerRadius - cornerRadius) > 0.5 {
                glassView.cornerRadius = cornerRadius
            }
            if glassView.tintColor != tintColor {
                glassView.tintColor = tintColor
            }

            let currentSize = frame.size
            if container.superview !== glassView || glassView.contentView !== container {
                container.removeFromSuperview()
                container.autoresizingMask = [.width, .height]
                container.frame = NSRect(origin: .zero, size: currentSize)
                glassView.contentView = container
            }
            if self.contentView !== glassView {
                glassView.frame = NSRect(origin: .zero, size: currentSize)
                self.contentView = glassView
            }
            rootHostingView?.frame = container.bounds
            applyRoundedContentMask(radius: cornerRadius)
            return
        }
        #endif

        if container.superview != nil && self.contentView !== container {
            container.removeFromSuperview()
        }
        if self.contentView !== container {
            container.frame = NSRect(origin: .zero, size: frame.size)
            self.contentView = container
        }
        if #available(macOS 26.0, *) {
            if let existingGlass = nativeGlassView as? NSView {
                if existingGlass.responds(to: NSSelectorFromString("setContentView:")) {
                    existingGlass.perform(NSSelectorFromString("setContentView:"), with: nil)
                }
            }
        }
        nativeGlassView = nil
        rootHostingView?.frame = container.bounds
        applyRoundedContentMask(radius: cornerRadius)
    }

    /// AppKit 层兜底：把容器 / contentView 的 layer 裁成圆角。
    /// SwiftUI 的 `.clipShape` 管不到 AppKit 注入的 `NSVisualEffectView`／
    /// 窗口合成层，任何矩形子图层都会在这里被再次裁掉，杜绝直角边框。
    public func applyRoundedContentMask(radius: CGFloat = OmniDesign.panelCornerRadius) {
        if let container = hostContainerView {
            container.wantsLayer = true
            if let layer = container.layer {
                layer.cornerRadius = radius
                layer.cornerCurve = .continuous
                layer.masksToBounds = true
                layer.backgroundColor = NSColor.clear.cgColor
            }
        }
        guard let contentView else { return }
        // 若由 NSGlassEffectView 托管，其自身通过 cornerRadius 完成边缘折射裁切，避免额外 masksToBounds 截断高光边框
        let isNativeGlassHost: Bool
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), contentView is NSGlassEffectView {
            isNativeGlassHost = true
        } else {
            isNativeGlassHost = false
        }
        #else
        isNativeGlassHost = false
        #endif
        guard !isNativeGlassHost else { return }
        contentView.wantsLayer = true
        guard let layer = contentView.layer else { return }
        layer.cornerRadius = radius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.backgroundColor = NSColor.clear.cgColor
    }

    /// 让窗口 contentSize 与 SwiftUI 根视图 frame 精确一致，并按当前屏幕可见高度安全钳制，避免命中测试坐标偏移。
    @discardableResult
    public func syncContentSizeToDesign(screen: NSScreen? = nil) -> CGFloat {
        let targetScreen = screen ?? self.screen ?? NSScreen.main
        let effectiveWidth: CGFloat
        let effectiveHeight: CGFloat
        if let visibleFrame = targetScreen?.visibleFrame {
            effectiveWidth = min(designSize.width, max(360.0, visibleFrame.width - 16.0)).rounded(.down)
            effectiveHeight = OmniPanelGeometryCalculator.effectivePanelHeight(
                screenVisibleFrame: visibleFrame,
                designHeight: designSize.height
            )
        } else {
            effectiveWidth = designSize.width
            effectiveHeight = designSize.height
        }
        onEffectiveSizeResolved?(CGSize(width: effectiveWidth, height: effectiveHeight))
        onEffectiveHeightResolved?(effectiveHeight)
        let size = NSSize(width: effectiveWidth, height: effectiveHeight)
        if frame.size != size {
            setContentSize(size)
        }
        let targetBounds = NSRect(origin: .zero, size: size)
        contentView?.frame = targetBounds
        hostContainerView?.frame = targetBounds
        rootHostingView?.frame = targetBounds
        return effectiveHeight
    }

    /// 按当前路由或预设动态切换面板设计尺寸；若面板正在显示则保持顶部锚点与水平中心平稳缩放且无跳动。
    public func updateDesignSize(
        _ newSize: NSSize,
        anchoredToTop: Bool = true,
        screen: NSScreen? = nil
    ) {
        self.designSize = newSize
        let targetScreen = screen ?? self.screen ?? NSScreen.main
        let previousFrame = self.frame

        guard self.isVisible, anchoredToTop else {
            syncContentSizeToDesign(screen: targetScreen)
            applyRoundedContentMask()
            return
        }

        let effectiveWidth: CGFloat
        let effectiveHeight: CGFloat
        if let visibleFrame = targetScreen?.visibleFrame {
            effectiveWidth = min(newSize.width, max(360.0, visibleFrame.width - 16.0)).rounded(.down)
            effectiveHeight = OmniPanelGeometryCalculator.effectivePanelHeight(
                screenVisibleFrame: visibleFrame,
                designHeight: newSize.height
            )
        } else {
            effectiveWidth = newSize.width
            effectiveHeight = newSize.height
        }

        let resolvedSize = NSSize(width: effectiveWidth, height: effectiveHeight)
        onEffectiveSizeResolved?(resolvedSize)
        onEffectiveHeightResolved?(effectiveHeight)

        var nextOriginX = (previousFrame.midX - resolvedSize.width / 2.0).rounded()
        var nextOriginY = (previousFrame.maxY - resolvedSize.height).rounded()
        if let visibleFrame = targetScreen?.visibleFrame {
            let maxX = max(visibleFrame.minX + 8.0, visibleFrame.maxX - resolvedSize.width - 8.0)
            nextOriginX = min(max(nextOriginX, visibleFrame.minX + 8.0), maxX)
            let maxY = visibleFrame.maxY - resolvedSize.height
            nextOriginY = min(max(nextOriginY, visibleFrame.minY + 8.0), maxY)
        }

        let targetFrame = NSRect(origin: CGPoint(x: nextOriginX, y: nextOriginY), size: resolvedSize)
        if self.frame != targetFrame {
            self.setFrame(targetFrame, display: true, animate: false)
        }
        let targetBounds = NSRect(origin: .zero, size: resolvedSize)
        contentView?.frame = targetBounds
        hostContainerView?.frame = targetBounds
        rootHostingView?.frame = targetBounds
        applyRoundedContentMask()
    }

    override public var canBecomeKey: Bool { true }
    override public var canBecomeMain: Bool { true }

    /// 计算状态栏按钮在屏幕坐标系中的矩形并将面板水平居中锚定在其下方 4pt 处；若被刘海屏遮挡无法获取坐标则回退至屏幕右上角
    public func anchor(to statusButton: NSStatusBarButton) {
        let screen = statusButton.window?.screen ?? NSScreen.main
        if let buttonWindow = statusButton.window {
            let buttonScreenRect = buttonWindow.convertToScreen(statusButton.convert(statusButton.bounds, to: nil))
            anchor(toScreenRect: buttonScreenRect, on: screen)
            return
        }
        anchor(toScreenRect: .zero, on: screen)
    }

    /// 精确锚定到指定屏幕坐标系矩形（用于单 NSStatusItem 多胶囊合体横条下各子胶囊独立锚定）
    public func anchor(toScreenRect anchorScreenRect: CGRect, on screen: NSScreen? = nil) {
        let targetScreen = screen
            ?? NSScreen.screens.first(where: { NSMouseInRect(CGPoint(x: anchorScreenRect.midX, y: anchorScreenRect.midY), $0.frame, false) })
            ?? NSScreen.main
        guard let visibleFrame = targetScreen?.visibleFrame else { return }

        if anchorScreenRect.width > 0 && anchorScreenRect.origin.x >= targetScreen?.frame.minX ?? 0 {
            let origin = OmniPanelGeometryCalculator.anchoredOrigin(
                buttonFrameOnScreen: anchorScreenRect,
                panelSize: self.frame.size,
                screenVisibleFrame: visibleFrame
            )
            self.setFrameOrigin(origin)
            return
        }

        // Fallback：若菜单栏过满导致按钮被刘海隐藏，默认锚定在目标屏幕右上角菜单栏正下方
        let fallbackOrigin = CGPoint(
            x: visibleFrame.maxX - self.frame.width - 16.0,
            y: visibleFrame.maxY - self.frame.height - 8.0
        )
        self.setFrameOrigin(fallbackOrigin)
    }

    public func toggle(anchoredTo statusButton: NSStatusBarButton) {
        if self.isVisible {
            dismissPanel()
        } else {
            present(anchoredTo: statusButton)
        }
    }

    public func present(anchoredTo statusButton: NSStatusBarButton) {
        // 每次显示都重新对齐窗口尺寸与圆角 mask：Space 切换、外接显示器插拔、
        // 系统重建 backing store 都可能让 contentView.layer 的 cornerRadius 丢失，
        // 或让 contentSize 与 SwiftUI 根视图 frame 再次错位（露出直角透明框、
        // 底部按钮点不动）。两个方法都是幂等的，重复调用无副作用。
        syncContentSizeToDesign(screen: statusButton.window?.screen ?? NSScreen.main)
        applyRoundedContentMask()
        anchor(to: statusButton)
        showAndInstallDismissMonitors()
    }

    public func present(anchoredToScreenRect anchorScreenRect: CGRect, on screen: NSScreen? = nil) {
        let resolvedScreen = screen
            ?? NSScreen.screens.first(where: { NSMouseInRect(CGPoint(x: anchorScreenRect.midX, y: anchorScreenRect.midY), $0.frame, false) })
            ?? NSScreen.main
        syncContentSizeToDesign(screen: resolvedScreen)
        applyRoundedContentMask()
        anchor(toScreenRect: anchorScreenRect, on: resolvedScreen)
        showAndInstallDismissMonitors()
    }

    public func toggle(anchoredToScreenRect anchorScreenRect: CGRect, on screen: NSScreen? = nil) {
        if self.isVisible {
            dismissPanel()
        } else {
            present(anchoredToScreenRect: anchorScreenRect, on: screen)
        }
    }

    /// 在「仅程序坞」模式或用户点击 Dock 图标时，按程序坞所处屏幕边缘（底/左/右）安全锚定展开。
    public func presentAnchoredToDock(pointerLocation: CGPoint? = NSEvent.mouseLocation) {
        let pointerScreen: NSScreen? = pointerLocation.flatMap { loc in
            NSScreen.screens.first { NSMouseInRect(loc, $0.frame, false) }
        }
        let targetScreen = pointerScreen ?? self.screen ?? NSScreen.main ?? NSScreen.screens.first
        syncContentSizeToDesign(screen: targetScreen)
        applyRoundedContentMask()
        if let targetScreen {
            let origin = OmniPanelGeometryCalculator.dockAnchoredOrigin(
                panelSize: self.frame.size,
                screenFrame: targetScreen.frame,
                screenVisibleFrame: targetScreen.visibleFrame,
                pointerLocation: pointerLocation
            )
            self.setFrameOrigin(origin)
        }
        showAndInstallDismissMonitors()
    }

    private func showAndInstallDismissMonitors() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        let effectiveAnimation: OmniPanelOpenAnimation =
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .none : openAnimation
        let targetOrigin = self.frame.origin

        switch effectiveAnimation {
        case .none:
            self.alphaValue = 1.0
            self.makeKeyAndOrderFront(nil)
            self.orderFrontRegardless()
        case .fade:
            self.alphaValue = 0.0
            self.makeKeyAndOrderFront(nil)
            self.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = 1.0
            }
        case .quick:
            self.alphaValue = 0.0
            self.makeKeyAndOrderFront(nil)
            self.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.09
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = 1.0
            }
        case .drop:
            self.alphaValue = 0.0
            self.setFrameOrigin(NSPoint(x: targetOrigin.x, y: targetOrigin.y + 8.0))
            self.makeKeyAndOrderFront(nil)
            self.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                self.animator().alphaValue = 1.0
                self.animator().setFrameOrigin(targetOrigin)
            }
        case .slide:
            self.alphaValue = 0.0
            self.setFrameOrigin(NSPoint(x: targetOrigin.x, y: targetOrigin.y + 18.0))
            self.makeKeyAndOrderFront(nil)
            self.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.20
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
                self.animator().alphaValue = 1.0
                self.animator().setFrameOrigin(targetOrigin)
            }
        }
        onPanelVisibilityChanged?(true)

        removeEventMonitors()
        // 1. 全局监听外部 App 的鼠标点击：点击其他应用窗口立即收起面板
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if let sbWin = self.statusBarWindowProvider?(),
                   sbWin.frame.contains(NSEvent.mouseLocation) {
                    return
                }
                self.dismissPanel()
            }
        }
        // 2. 本地监听同进程内点击：
        //    - 点击面板自身内部时通知控制器将悬停预览锁定为固定状态；
        //    - 点击状态栏图标时交由状态栏点击事件决定展开/收起；
        //    - 点击其他普通窗口立即收起面板（Picker/Menu 弹出窗跳过防误关闭）。
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self = self else { return event }
            if let window = event.window {
                if window === self {
                    Task { @MainActor in
                        self.onUserInteractedInsidePanel?()
                    }
                } else if window === self.statusBarWindowProvider?() {
                    return event
                } else {
                    let isMenuLike = window.level == .popUpMenu
                        || NSStringFromClass(type(of: window)).contains("Menu")
                    if !isMenuLike {
                        Task { @MainActor in
                            self.dismissPanel()
                        }
                    }
                }
            }
            return event
        }
        // 3. Escape 键收起面板（允许剪贴板等自定义 Esc 行为的面板交由内部视图处理）
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, let self, self.interceptsEscapeKey {
                Task { @MainActor in
                    self.dismissPanel()
                }
                return nil
            }
            return event
        }
        // 4. 面板失去焦点（如点击跳转到系统设置，系统设置窗口成为 Key Window）自动收起。
        //    Picker / Menu 弹出或点击状态栏图标时跳过防误收起。
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: self,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if let sbWin = self.statusBarWindowProvider?() {
                    if NSApp.currentEvent?.window === sbWin
                        || (sbWin.frame.contains(NSEvent.mouseLocation) && NSEvent.pressedMouseButtons != 0) {
                        return
                    }
                }
                if let key = NSApp.keyWindow {
                    let isMenuLike = key.level == .popUpMenu
                        || NSStringFromClass(type(of: key)).contains("Menu")
                    if isMenuLike { return }
                }
                self.dismissPanel()
            }
        }
        // 5. 应用切到后台自动收起
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.dismissPanel()
            }
        }
    }

    public func dismissPanel() {
        removeEventMonitors()
        guard self.isVisible else { return }
        self.orderOut(nil)
        self.alphaValue = 1.0
        onPanelVisibilityChanged?(false)
    }

    private func removeEventMonitors() {
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
        if let obs = resignKeyObserver {
            NotificationCenter.default.removeObserver(obs)
            resignKeyObserver = nil
        }
        if let obs = resignActiveObserver {
            NotificationCenter.default.removeObserver(obs)
            resignActiveObserver = nil
        }
    }
}
#endif
