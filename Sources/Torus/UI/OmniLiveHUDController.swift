import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 顶部非激活液态玻璃 Live HUD 状态胶囊管理器（静音、防休眠、电源接入、专注计时到期等瞬态反馈）
@MainActor
public final class OmniLiveHUDController {
    private final class State: ObservableObject {
        @Published var notice: OmniLiveHUDNotice?
        @Published var accentTheme: OmniAccentTheme = .cobalt
        @Published var visualTheme: OmniVisualTheme = .classic
        @Published var backdropStyle: OmniPanelBackdropStyle = .glass
        @Published var glassIntensity: Double = 0.65
    }

    private var hudPanel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private let state = State()

    public init() {}

    public func show(
        _ notice: OmniLiveHUDNotice,
        accentTheme: OmniAccentTheme,
        visualTheme: OmniVisualTheme,
        backdropStyle: OmniPanelBackdropStyle,
        glassIntensity: Double
    ) {
        dismissTask?.cancel()
        dismissTask = nil

        state.notice = notice
        state.accentTheme = accentTheme
        state.visualTheme = visualTheme
        state.backdropStyle = backdropStyle
        state.glassIntensity = glassIntensity

        let panel = ensurePanel()
        let fittingSize = resolvedFittingSize(for: panel)
        let origin = resolvedOrigin(for: fittingSize)
        panel.setFrame(NSRect(origin: origin, size: fittingSize), display: true)
        panel.alphaValue = 1.0
        panel.orderFrontRegardless()

        let durationNs = UInt64(notice.durationSeconds * 1_000_000_000)
        dismissTask = Task { @MainActor [weak self, weak panel] in
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled, let self, let panel else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                panel.animator().alphaValue = 0.0
            } completionHandler: {
                Task { @MainActor [weak self, weak panel] in
                    guard let self, let panel else { return }
                    if self.dismissTask == nil || panel.alphaValue < 0.05 {
                        panel.orderOut(nil)
                    }
                }
            }
        }
    }

    public func dismissImmediately() {
        dismissTask?.cancel()
        dismissTask = nil
        hudPanel?.orderOut(nil)
    }

    private func ensurePanel() -> NSPanel {
        if let hudPanel { return hudPanel }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 38),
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
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false

        let hostingView = NSHostingView(rootView: OmniLiveHUDView(state: state))
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
        self.hudPanel = panel
        return panel
    }

    private func resolvedFittingSize(for panel: NSPanel) -> CGSize {
        guard let hosting = panel.contentView as? NSHostingView<OmniLiveHUDView> else {
            return CGSize(width: 220, height: 38)
        }
        hosting.layoutSubtreeIfNeeded()
        let raw = hosting.fittingSize
        let width = min(360, max(168, ceil(raw.width)))
        let height = min(64, max(36, ceil(raw.height)))
        return CGSize(width: width, height: height)
    }

    private func resolvedOrigin(for size: CGSize) -> CGPoint {
        let mouseScreen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
        let screen = mouseScreen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = (visible.midX - size.width / 2.0).rounded()
        let y = (visible.maxY - size.height - 10.0).rounded()
        return CGPoint(x: x, y: y)
    }

    private struct OmniLiveHUDView: View {
        @ObservedObject var state: State
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            if let notice = state.notice {
                let brand = OmniDesign.accent(
                    for: state.accentTheme,
                    visualTheme: state.visualTheme,
                    colorScheme: colorScheme
                )
                let tint = resolvedColor(for: notice.tint, brand: brand)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Image(systemName: notice.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(tint)
                            .frame(width: 20, height: 20)
                            .background(tint.opacity(colorScheme == .dark ? 0.22 : 0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 1) {
                            Text(notice.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if let detail = notice.detail {
                                Text(detail)
                                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    if let progress = notice.progress {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.12))
                                Capsule()
                                    .fill(tint)
                                    .frame(width: max(4, geo.size.width * CGFloat(progress)))
                            }
                        }
                        .frame(height: 3)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minWidth: 168, maxWidth: 348, alignment: .leading)
                .background {
                    OmniPanelBackdrop(
                        cornerRadius: 18,
                        theme: state.accentTheme,
                        visualTheme: state.visualTheme,
                        backdropStyle: state.backdropStyle,
                        glassIntensity: state.glassIntensity
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            OmniDesign.liquidGlassRimGradient(
                                colorScheme: colorScheme,
                                tint: tint,
                                emphasized: false
                            ),
                            lineWidth: 0.85
                        )
                )
            }
        }

        private func resolvedColor(for semantic: OmniLiveHUDTint, brand: Color) -> Color {
            switch semantic {
            case .brand: return brand
            case .green: return .green
            case .orange: return .orange
            case .red: return .red
            case .blue: return .blue
            }
        }
    }
}
#endif
