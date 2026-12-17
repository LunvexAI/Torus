import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit
import SwiftUI
#endif
#if canImport(ApplicationServices)
import ApplicationServices
#endif

#if canImport(AppKit)
/// 清洁屏幕全屏遮罩与防误触锁屏控制器：
/// 为所有显示器盖上纯黑全屏窗口；若已授辅助功能权限则启用 CGEventTap 屏蔽常规按键误触，
/// 同时始终保留 `⌥⌘C`、2 秒内连按 3 次 `Esc` 与居中退出按钮作为安全退出通道。
@MainActor
public final class OmniScreenCleaningController {
    public static let shared = OmniScreenCleaningController()

    private var windows: [NSWindow] = []
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var localKeyMonitor: Any?
    private var onExitCallback: (@MainActor () -> Void)?
    private var recentEscapeTimestamps: [TimeInterval] = []
    public private(set) var isActive: Bool = false

    private init() {}

    public func start(onExit: (@MainActor () -> Void)? = nil) {
        guard !isActive else { return }
        isActive = true
        onExitCallback = onExit
        recentEscapeTimestamps.removeAll()

        let keyboardLocked = installKeyboardLockIfAuthorized()
        installLocalExitKeyMonitor()

        let screens = NSScreen.screens
        let primaryScreen = NSScreen.main ?? screens.first
        for screen in screens {
            let win = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            win.setFrame(screen.frame, display: true)
            win.level = .screenSaver
            win.backgroundColor = .black
            win.isOpaque = true
            win.hasShadow = false
            win.ignoresMouseEvents = false
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

            if screen === primaryScreen {
                let overlay = OmniScreenCleaningOverlayView(
                    isKeyboardLocked: keyboardLocked,
                    onExit: { [weak self] in
                        self?.stop()
                    }
                )
                let host = NSHostingView(rootView: overlay)
                host.frame = CGRect(origin: .zero, size: screen.frame.size)
                host.autoresizingMask = [.width, .height]
                win.contentView = host
            }
            win.makeKeyAndOrderFront(nil)
            windows.append(win)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    public func stop() {
        guard isActive else { return }
        isActive = false
        recentEscapeTimestamps.removeAll()

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
            eventTap = nil
            runLoopSource = nil
        }

        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }

        let closing = windows
        windows.removeAll()
        for win in closing {
            win.orderOut(nil)
        }

        let cb = onExitCallback
        onExitCallback = nil
        cb?()
    }

    private func installLocalExitKeyMonitor() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isActive else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Option + Command + C (keyCode 8) 立即退出
            if event.keyCode == 8, flags.contains([.option, .command]) {
                self.stop()
                return nil
            }
            // Escape (keyCode 53) 在 2 秒内连按 3 次立即退出
            if event.keyCode == 53, self.registerEscapeAndCheckExit() {
                self.stop()
                return nil
            }
            return nil
        }
    }

    private func installKeyboardLockIfAuthorized() -> Bool {
        #if canImport(ApplicationServices)
        guard AXIsProcessTrusted() else { return false }
        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: omniCleanScreenEventTapCallback,
            userInfo: userInfo
        ) else {
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
        return true
        #else
        return false
        #endif
    }

    fileprivate func shouldSuppressTappedKeyEvent(isTapDisabled: Bool, isKeyDown: Bool, keyCode: Int64, hasOptCmd: Bool) -> Bool {
        if isTapDisabled {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return false
        }
        guard isActive else { return false }
        if isKeyDown {
            if keyCode == 8 && hasOptCmd {
                DispatchQueue.main.async { [weak self] in
                    self?.stop()
                }
                return true
            }
            if keyCode == 53 && registerEscapeAndCheckExit() {
                DispatchQueue.main.async { [weak self] in
                    self?.stop()
                }
                return true
            }
        }
        return true
    }

    private func registerEscapeAndCheckExit() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        recentEscapeTimestamps = recentEscapeTimestamps.filter { now - $0 <= 2.0 }
        recentEscapeTimestamps.append(now)
        return recentEscapeTimestamps.count >= 3
    }
}

private let omniCleanScreenEventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let controller = Unmanaged<OmniScreenCleaningController>.fromOpaque(userInfo).takeUnretainedValue()
    let isDisabled = (type == .tapDisabledByTimeout || type == .tapDisabledByUserInput)
    let isKeyDown = (type == .keyDown)
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags
    let hasOptCmd = flags.contains(.maskAlternate) && flags.contains(.maskCommand)
    let suppress = MainActor.assumeIsolated {
        controller.shouldSuppressTappedKeyEvent(
            isTapDisabled: isDisabled,
            isKeyDown: isKeyDown,
            keyCode: keyCode,
            hasOptCmd: hasOptCmd
        )
    }
    return suppress ? nil : Unmanaged.passUnretained(event)
}

private struct OmniScreenCleaningOverlayView: View {
    let isKeyboardLocked: Bool
    let onExit: @MainActor () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: isKeyboardLocked ? "lock.display" : "sparkles.rectangle.stack.fill")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.86))

                Text(OmniL10n.tr("cleanScreen.title"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)

                Text(OmniL10n.tr(isKeyboardLocked ? "cleanScreen.subtitleWithLock" : "cleanScreen.subtitleWindowOnly"))
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)

                Text(OmniL10n.tr("cleanScreen.exitHint"))
                    .font(.system(size: 12, weight: .medium).monospaced())
                    .foregroundStyle(Color.white.opacity(0.75))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())

                Button(action: onExit) {
                    Text(OmniL10n.tr("cleanScreen.exitButton"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.16))
                        .overlay(
                            Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(28)
        }
    }
}

/// 键盘清洁锁启动结果
public enum OmniKeyboardCleaningStartResult: Equatable, Sendable {
    case started
    case alreadyActive
    case missingAccessibilityPermission
    case eventTapFailed
}

/// 独立键盘清洁控制器：不遮挡屏幕，保持触控板/鼠标可用；通过 CGEventTap 屏蔽键盘输入以便擦拭键盘，
/// 顶部展示可点击的液态玻璃提示横幅，同时支持 `⌃⌥⇧⌘ + Return` 快捷键即时退出。
@MainActor
public final class OmniKeyboardCleaningController {
    public static let shared = OmniKeyboardCleaningController()

    private var bannerPanel: NSPanel?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var onExitCallback: (@MainActor () -> Void)?
    public private(set) var isActive: Bool = false

    private init() {}

    @discardableResult
    public func start(promptIfUntrusted: Bool = true, onExit: (@MainActor () -> Void)? = nil) -> OmniKeyboardCleaningStartResult {
        guard !isActive else { return .alreadyActive }
        #if canImport(ApplicationServices)
        let trusted: Bool
        if promptIfUntrusted {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            trusted = AXIsProcessTrustedWithOptions(options)
        } else {
            trusted = AXIsProcessTrusted()
        }
        guard trusted else {
            return .missingAccessibilityPermission
        }
        #else
        return .missingAccessibilityPermission
        #endif

        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: omniCleanKeyboardEventTapCallback,
            userInfo: userInfo
        ) else {
            return .eventTapFailed
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
        self.isActive = true
        self.onExitCallback = onExit

        showBannerPanel()
        return .started
    }

    public func stop() {
        guard isActive else { return }
        isActive = false

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
            eventTap = nil
            runLoopSource = nil
        }

        bannerPanel?.orderOut(nil)
        bannerPanel = nil

        let cb = onExitCallback
        onExitCallback = nil
        cb?()
    }

    private func showBannerPanel() {
        bannerPanel?.orderOut(nil)
        bannerPanel = nil

        let targetScreen = NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let bannerSize = NSSize(width: 440, height: 48)
        let origin = NSPoint(
            x: visibleFrame.midX - bannerSize.width / 2.0,
            y: visibleFrame.maxY - bannerSize.height - 12.0
        )

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: bannerSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false,
            screen: targetScreen
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let rootView = OmniKeyboardCleaningBannerView { [weak self] in
            self?.stop()
        }
        let host = NSHostingView(rootView: rootView)
        host.frame = NSRect(origin: .zero, size: bannerSize)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.orderFrontRegardless()
        self.bannerPanel = panel
    }

    fileprivate func shouldSuppressTappedKeyEvent(
        isTapDisabled: Bool,
        isKeyDown: Bool,
        keyCode: Int64,
        hasQuitCombo: Bool
    ) -> Bool {
        if isTapDisabled {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return false
        }
        guard isActive else { return false }
        // ⌃⌥⇧⌘ + Return (keyCode 36 / 76) 即时退出键盘清洁模式
        if isKeyDown, hasQuitCombo, (keyCode == 36 || keyCode == 76) {
            Task { @MainActor [weak self] in
                self?.stop()
            }
            return true
        }
        return true
    }
}

private let omniCleanKeyboardEventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let controller = Unmanaged<OmniKeyboardCleaningController>.fromOpaque(userInfo).takeUnretainedValue()
    let isDisabled = (type == .tapDisabledByTimeout || type == .tapDisabledByUserInput)
    let isKeyDown = (type == .keyDown)
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags
    let hasQuitCombo = flags.contains([.maskControl, .maskAlternate, .maskShift, .maskCommand])
    let suppress = MainActor.assumeIsolated {
        controller.shouldSuppressTappedKeyEvent(
            isTapDisabled: isDisabled,
            isKeyDown: isKeyDown,
            keyCode: keyCode,
            hasQuitCombo: hasQuitCombo
        )
    }
    return suppress ? nil : Unmanaged.passUnretained(event)
}

private struct OmniKeyboardCleaningBannerView: View {
    let onExit: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "keyboard.badge.ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 1) {
                Text(OmniL10n.tr("cleanKeyboard.banner.title"))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(OmniL10n.tr("cleanKeyboard.banner.exitHint"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Button(action: onExit) {
                Text(OmniL10n.tr("cleanKeyboard.banner.exitButton"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.18), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(Color.accentColor.opacity(0.4), lineWidth: 0.8)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            bannerGlassBackground
        }
        .clipShape(Capsule())
    }

    @ViewBuilder
    private var bannerGlassBackground: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Capsule()
                .fill(Color.clear)
                .glassEffect(.regular, in: Capsule())
        } else {
            Capsule()
                .fill(.regularMaterial)
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.8))
        }
        #else
        Capsule()
            .fill(.regularMaterial)
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.8))
        #endif
    }
}
#endif
