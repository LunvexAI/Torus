import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 工作休息提醒浮窗控制器（右上角温和 Liquid Glass 浮窗 + 多屏全屏遮罩，支持立即休息切全屏、锁屏与休眠）
@MainActor
public final class OmniWorkBreakOverlayController {
    private final class OverlayState: ObservableObject {
        @Published var mode: OmniWorkBreakReminderStyle = .cornerOverlay
        @Published var title: String = ""
        @Published var subtitle: String = ""
        @Published var isResting: Bool = false
        @Published var isLongBreak: Bool = false
        @Published var remainingSeconds: Int = 0
        @Published var totalSeconds: Int = 300
        @Published var pausedByActivity: Bool = false
        @Published var autoLockRemainingSeconds: Int? = nil
        @Published var autoLockEnabled: Bool = true
        @Published var autoLockDelaySeconds: Int = 120
        @Published var idleAction: OmniWorkBreakIdleAction = .screenSaver
        @Published var accentTheme: OmniAccentTheme = .cobalt
        @Published var glassIntensity: Double = 0.65
    }

    private var cornerPanel: NSPanel?
    private var fullScreenPanels: [NSPanel] = []
    private let state = OverlayState()

    public var onStartBreakFullScreen: (() -> Void)?
    public var onSnooze: (() -> Void)?
    public var onExtendBreak: (() -> Void)?
    public var onSkip: (() -> Void)?
    public var onDismiss: (() -> Void)?
    public var onLockScreen: (() -> Void)?
    public var onSleepMac: (() -> Void)?
    public var onToggleAutoLock: (() -> Void)?

    public init() {}

    public func showCorner(
        title: String,
        subtitle: String,
        isLongBreak: Bool,
        isResting: Bool,
        remainingSeconds: Int,
        totalSeconds: Int,
        pausedByActivity: Bool,
        accentTheme: OmniAccentTheme,
        glassIntensity: Double
    ) {
        dismissFullScreen()
        state.mode = .cornerOverlay
        state.title = title
        state.subtitle = subtitle
        state.isLongBreak = isLongBreak
        state.isResting = isResting
        state.remainingSeconds = remainingSeconds
        state.totalSeconds = max(1, totalSeconds)
        state.pausedByActivity = pausedByActivity
        state.accentTheme = accentTheme
        state.glassIntensity = min(OmniLiquidGlassProfile.maxGlassTransparency, max(0.0, glassIntensity))

        let panel = ensureCornerPanel()
        let size = CGSize(width: 344, height: 128)
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = CGPoint(x: visible.maxX - size.width - 16, y: visible.maxY - size.height - 14)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
    }

    public func showFullScreen(
        title: String,
        subtitle: String,
        isLongBreak: Bool,
        isResting: Bool,
        remainingSeconds: Int,
        totalSeconds: Int,
        pausedByActivity: Bool,
        accentTheme: OmniAccentTheme,
        glassIntensity: Double
    ) {
        dismissCorner()
        state.mode = .fullScreenOverlay
        state.title = title
        state.subtitle = subtitle
        state.isLongBreak = isLongBreak
        state.isResting = isResting
        state.remainingSeconds = remainingSeconds
        state.totalSeconds = max(1, totalSeconds)
        state.pausedByActivity = pausedByActivity
        state.accentTheme = accentTheme
        state.glassIntensity = min(OmniLiquidGlassProfile.maxGlassTransparency, max(0.0, glassIntensity))

        let screens = NSScreen.screens
        if fullScreenPanels.count != screens.count {
            dismissFullScreen()
            fullScreenPanels = screens.map { makeFullScreenPanel(for: $0) }
        }
        for (idx, panel) in fullScreenPanels.enumerated() where idx < screens.count {
            panel.setFrame(screens[idx].frame, display: true)
            panel.orderFrontRegardless()
        }
    }

    public func updateCountdown(
        remainingSeconds: Int,
        pausedByActivity: Bool,
        autoLockRemainingSeconds: Int? = nil,
        autoLockEnabled: Bool = true,
        autoLockDelaySeconds: Int = 120,
        idleAction: OmniWorkBreakIdleAction = .screenSaver
    ) {
        state.remainingSeconds = remainingSeconds
        state.pausedByActivity = pausedByActivity
        state.autoLockRemainingSeconds = autoLockRemainingSeconds
        state.autoLockEnabled = autoLockEnabled
        state.autoLockDelaySeconds = autoLockDelaySeconds
        state.idleAction = idleAction
    }

    public func dismissAll() {
        dismissCorner()
        dismissFullScreen()
    }

    private func dismissCorner() {
        cornerPanel?.orderOut(nil)
    }

    private func dismissFullScreen() {
        for p in fullScreenPanels {
            p.orderOut(nil)
        }
        fullScreenPanels.removeAll()
    }

    private func ensureCornerPanel() -> NSPanel {
        if let cornerPanel { return cornerPanel }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 344, height: 128),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false

        let view = OmniWorkBreakCornerCardView(
            state: state,
            onStartBreakFullScreen: { [weak self] in self?.onStartBreakFullScreen?() },
            onSnooze: { [weak self] in self?.onSnooze?() },
            onExtendBreak: { [weak self] in self?.onExtendBreak?() },
            onSkip: { [weak self] in self?.onSkip?() },
            onDismiss: { [weak self] in self?.onDismiss?() }
        )
        panel.contentView = NSHostingView(rootView: view)
        self.cornerPanel = panel
        return panel
    }

    private func makeFullScreenPanel(for screen: NSScreen) -> NSPanel {
        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false

        let view = OmniWorkBreakFullScreenView(
            state: state,
            onStartBreakFullScreen: { [weak self] in self?.onStartBreakFullScreen?() },
            onSnooze: { [weak self] in self?.onSnooze?() },
            onExtendBreak: { [weak self] in self?.onExtendBreak?() },
            onSkip: { [weak self] in self?.onSkip?() },
            onLockScreen: { [weak self] in self?.onLockScreen?() },
            onSleepMac: { [weak self] in self?.onSleepMac?() },
            onToggleAutoLock: { [weak self] in self?.onToggleAutoLock?() }
        )
        panel.contentView = NSHostingView(rootView: view)
        return panel
    }

    private struct OmniWorkBreakCornerCardView: View {
        @ObservedObject var state: OverlayState
        let onStartBreakFullScreen: () -> Void
        let onSnooze: () -> Void
        let onExtendBreak: () -> Void
        let onSkip: () -> Void
        let onDismiss: () -> Void

        private var formattedTime: String {
            let m = state.remainingSeconds / 60
            let s = state.remainingSeconds % 60
            return String(format: "%02d:%02d", m, s)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                    Text(state.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if state.isResting {
                        Text(formattedTime)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white)
                    } else {
                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(state.pausedByActivity ? OmniL10n.tr("workBreak.overlay.pausedByActivity") : state.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(2)

                HStack(spacing: 8) {
                    // 无论是否已开始倒计时，始终提供「立即休息」按钮，点击直达全屏遮罩
                    Button(action: onStartBreakFullScreen) {
                        Text(OmniL10n.tr("workBreak.action.startBreak"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.28)))
                            .foregroundStyle(Color.white)
                    }
                    .buttonStyle(.plain)

                    Button(action: onSnooze) {
                        Text(OmniL10n.tr("workBreak.action.snooze"))
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .foregroundStyle(Color.white.opacity(0.92))
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Button(action: onSkip) {
                        Text(OmniL10n.tr("workBreak.action.skip"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.82))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.26))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75)
            )
            .environment(\.colorScheme, .dark)
        }
    }

    private struct OmniWorkBreakFullScreenView: View {
        @ObservedObject var state: OverlayState
        let onStartBreakFullScreen: () -> Void
        let onSnooze: () -> Void
        let onExtendBreak: () -> Void
        let onSkip: () -> Void
        let onLockScreen: () -> Void
        let onSleepMac: () -> Void
        let onToggleAutoLock: () -> Void

        private var formattedTime: String {
            let m = state.remainingSeconds / 60
            let s = state.remainingSeconds % 60
            return String(format: "%02d:%02d", m, s)
        }

        private var progress: Double {
            guard state.totalSeconds > 0 else { return 0 }
            return min(1, max(0, Double(state.totalSeconds - state.remainingSeconds) / Double(state.totalSeconds)))
        }

        var body: some View {
            ZStack {
                Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
                Rectangle().fill(Color.black.opacity(0.34)).ignoresSafeArea()

                VStack(spacing: 24) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(Color.white)

                    Text(state.title)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(Color.white)

                    Text(state.pausedByActivity ? OmniL10n.tr("workBreak.overlay.pausedByActivity") : state.subtitle)
                        .font(.system(size: 16))
                        .foregroundStyle(Color.white.opacity(0.86))

                    if state.isResting {
                        Text(formattedTime)
                            .font(.system(size: 68, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white)
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(Color.white)
                            .frame(width: 300)
                    }

                    // 主要操作：推迟 / 跳过(结束休息) / 开始休息
                    HStack(spacing: 14) {
                        if !state.isResting {
                            Button(action: onStartBreakFullScreen) {
                                Text(OmniL10n.tr("workBreak.action.startBreak"))
                                    .font(.system(size: 14, weight: .semibold))
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(Color.white.opacity(0.28)))
                                    .foregroundStyle(Color.white)
                            }
                            .buttonStyle(.plain)
                        }
                        Button(action: state.isResting ? onExtendBreak : onSnooze) {
                            Text(OmniL10n.tr(state.isResting ? "workBreak.action.extendBreak" : "workBreak.action.snooze"))
                                .font(.system(size: 14, weight: .medium))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.white.opacity(0.16)))
                                .foregroundStyle(Color.white)
                        }
                        .buttonStyle(.plain)
                        Button(action: onSkip) {
                            Text(OmniL10n.tr(state.isResting ? "workBreak.action.endBreak" : "workBreak.action.skip"))
                                .font(.system(size: 14, weight: .medium))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.white.opacity(0.12)))
                                .foregroundStyle(Color.white.opacity(0.92))
                        }
                        .buttonStyle(.plain)
                    }

                    // 快捷系统控制：锁屏 / 休眠
                    HStack(spacing: 12) {
                        Button(action: onLockScreen) {
                            Label(OmniL10n.tr("workBreak.action.lockScreen"), systemImage: "lock.fill")
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                                .foregroundStyle(Color.white.opacity(0.92))
                        }
                        .buttonStyle(.plain)

                        Button(action: onSleepMac) {
                            Label(OmniL10n.tr("workBreak.action.sleep"), systemImage: "moon.zzz.fill")
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                                .foregroundStyle(Color.white.opacity(0.92))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)

                    if state.isResting {
                        let isSaver = (state.idleAction == .screenSaver)
                        HStack(spacing: 10) {
                            if state.autoLockEnabled, let lockRem = state.autoLockRemainingSeconds {
                                let lm = lockRem / 60
                                let ls = lockRem % 60
                                Text(OmniL10n.trFormat(
                                    isSaver ? "workBreak.overlay.autoSaverHint" : "workBreak.overlay.autoLockHint",
                                    String(format: "%02d:%02d", lm, ls)
                                ))
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.72))
                            } else {
                                Text(OmniL10n.tr(isSaver ? "workBreak.overlay.autoSaverOff" : "workBreak.overlay.autoLockOff"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.white.opacity(0.62))
                            }

                            Button(action: onToggleAutoLock) {
                                Label(
                                    OmniL10n.tr(
                                        state.autoLockEnabled
                                            ? (isSaver ? "workBreak.overlay.disableAutoSaver" : "workBreak.overlay.disableAutoLock")
                                            : (isSaver ? "workBreak.overlay.enableAutoSaver" : "workBreak.overlay.enableAutoLock")
                                    ),
                                    systemImage: state.autoLockEnabled
                                        ? (isSaver ? "sparkles.slash" : "lock.slash")
                                        : (isSaver ? "sparkles" : "lock.fill")
                                )
                                .font(.system(size: 11.5, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(state.autoLockEnabled ? 0.14 : 0.24)))
                                .foregroundStyle(Color.white.opacity(0.92))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(40)
            }
            .environment(\.colorScheme, .dark)
        }
    }
}
#endif
