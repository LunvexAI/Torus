import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#if canImport(Vision)
import Vision
#endif

/// 借鉴 `Snow Shot` Pin to Screen：独立可拖拽、滚轮缩放、三档透明、按需 OCR 识字的置顶贴图悬浮窗管理器
@MainActor
public final class OmniPinnedOverlayController {
    private var windows: [UUID: OmniPinnedOverlayWindow] = [:]
    public var onToastMessage: (@MainActor (String) -> Void)?

    public init() {}

    public func pinImage(
        _ image: NSImage,
        cachedOCRText: String? = nil,
        visualTheme: OmniVisualTheme = .classic,
        accentTheme: OmniAccentTheme = .pine
    ) {
        let id = UUID()
        let baseSize = resolvedInitialImageSize(image)
        let origin = cascadedOrigin(for: baseSize)
        let panel = makePanel(id: id, contentSize: baseSize, origin: origin, visualTheme: visualTheme, accentTheme: accentTheme, kind: .image(image, initialOCR: cachedOCRText))
        windows[id] = panel
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    public func pinText(
        _ text: String,
        visualTheme: OmniVisualTheme = .classic,
        accentTheme: OmniAccentTheme = .pine
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let id = UUID()
        let baseSize = CGSize(width: 340, height: 210)
        let origin = cascadedOrigin(for: baseSize)
        let panel = makePanel(id: id, contentSize: baseSize, origin: origin, visualTheme: visualTheme, accentTheme: accentTheme, kind: .text(trimmed))
        windows[id] = panel
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    public func closeAll() {
        let all = Array(windows.values)
        windows.removeAll()
        for win in all {
            win.close()
        }
    }

    private func closeWindow(id: UUID) {
        if let win = windows.removeValue(forKey: id) {
            win.close()
        }
    }

    private func resolvedInitialImageSize(_ image: NSImage) -> CGSize {
        let screenVisible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let maxW = min(560.0, screenVisible.width * 0.45)
        let maxH = min(460.0, screenVisible.height * 0.50)
        var w = max(120.0, image.size.width)
        var h = max(100.0, image.size.height)
        let scale = min(1.0, min(maxW / w, maxH / h))
        w = max(160.0, (w * scale).rounded())
        h = max(120.0, (h * scale).rounded())
        return CGSize(width: w, height: h)
    }

    private func cascadedOrigin(for size: CGSize) -> CGPoint {
        let screenVisible = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let offset = CGFloat((windows.count % 6) * 24)
        let x = (screenVisible.midX - size.width / 2.0 + offset).rounded()
        let y = (screenVisible.midY - size.height / 2.0 - offset).rounded()
        return CGPoint(
            x: max(screenVisible.minX + 12, min(screenVisible.maxX - size.width - 12, x)),
            y: max(screenVisible.minY + 12, min(screenVisible.maxY - size.height - 12, y))
        )
    }

    private func makePanel(
        id: UUID,
        contentSize: CGSize,
        origin: CGPoint,
        visualTheme: OmniVisualTheme,
        accentTheme: OmniAccentTheme,
        kind: OmniPinnedOverlayKind
    ) -> OmniPinnedOverlayWindow {
        let rect = NSRect(origin: origin, size: contentSize)
        let panel = OmniPinnedOverlayWindow(contentRect: rect, baseSize: contentSize)
        panel.onEscPressed = { [weak self] in
            self?.closeWindow(id: id)
        }
        panel.onWillCloseCleanup = { [weak self] in
            self?.windows.removeValue(forKey: id)
        }

        let rootView = OmniPinnedOverlayView(
            kind: kind,
            visualTheme: visualTheme,
            accentTheme: accentTheme,
            onCopy: { [weak self] payload in
                self?.writeToPasteboard(payload)
                self?.onToastMessage?(OmniL10n.tr("pinned.toast.copied"))
            },
            onCopyOCR: { [weak self] image, existingOCR in
                guard let self else { return false }
                let resolved = await self.resolveOCRText(image: image, existing: existingOCR)
                if let resolved, !resolved.isEmpty {
                    self.writeToPasteboard(.text(resolved))
                    self.onToastMessage?(OmniL10n.tr("pinned.toast.ocrCopied"))
                    return true
                } else {
                    self.onToastMessage?(OmniL10n.tr("pinned.toast.ocrEmpty"))
                    return false
                }
            },
            onCycleOpacity: { [weak panel] in
                guard let panel else { return 1.0 }
                return panel.cycleOpacity()
            },
            onResetScale: { [weak panel] in
                panel?.resetScale()
            },
            onClose: { [weak self] in
                self?.closeWindow(id: id)
            }
        )
        let hosting = OmniPinnedHostingView(rootView: rootView)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.applyRoundedMask()
        return panel
    }

    private func writeToPasteboard(_ payload: OmniPinnedOverlayCopyPayload) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch payload {
        case .text(let str):
            pb.setString(str, forType: .string)
        case .image(let img):
            pb.writeObjects([img])
        }
    }

    private func resolveOCRText(image: NSImage, existing: String?) async -> String? {
        if let existing, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return existing.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #if canImport(Vision)
        guard let tiffData = image.tiffRepresentation else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"]
            let handler = VNImageRequestHandler(data: tiffData, options: [:])
            try? handler.perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }.value
        #else
        return nil
        #endif
    }
}

private enum OmniPinnedOverlayKind {
    case image(NSImage, initialOCR: String?)
    case text(String)
}

private enum OmniPinnedOverlayCopyPayload {
    case image(NSImage)
    case text(String)
}

@MainActor
private final class OmniPinnedOverlayWindow: NSPanel {
    private let baseSize: CGSize
    private var currentScale: CGFloat = 1.0
    private let opacityLevels: [CGFloat] = [1.0, 0.78, 0.48]
    private var opacityIndex: Int = 0

    var onEscPressed: (@MainActor () -> Void)?
    var onWillCloseCleanup: (@MainActor () -> Void)?

    override var canBecomeKey: Bool { true }

    init(contentRect: NSRect, baseSize: CGSize) {
        self.baseSize = baseSize
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.isMovableByWindowBackground = false
        self.hidesOnDeactivate = false
        self.hasShadow = true
        self.isOpaque = false
        self.backgroundColor = .clear
        self.minSize = NSSize(width: 120, height: 90)
    }

    func applyRoundedMask() {
        for view in [contentView, contentView?.superview].compactMap({ $0 }) {
            view.wantsLayer = true
            view.layer?.cornerRadius = 14
            view.layer?.cornerCurve = .continuous
            view.layer?.masksToBounds = true
            view.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    func cycleOpacity() -> CGFloat {
        opacityIndex = (opacityIndex + 1) % opacityLevels.count
        let level = opacityLevels[opacityIndex]
        self.alphaValue = level
        return level
    }

    func resetScale() {
        currentScale = 1.0
        applyScaledFrame(baseSize)
    }

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.option) {
            let step: CGFloat = event.scrollingDeltaY > 0 ? 0.06 : -0.06
            self.alphaValue = max(0.25, min(1.0, self.alphaValue + step))
            return
        }
        guard abs(event.scrollingDeltaY) > 0.05 else {
            super.scrollWheel(with: event)
            return
        }
        let factor: CGFloat = event.scrollingDeltaY > 0 ? 1.05 : 0.95
        currentScale = max(0.25, min(4.0, currentScale * factor))
        let target = CGSize(
            width: max(120, (baseSize.width * currentScale).rounded()),
            height: max(90, (baseSize.height * currentScale).rounded())
        )
        applyScaledFrame(target)
    }

    private func applyScaledFrame(_ targetSize: CGSize) {
        var next = frame
        let center = CGPoint(x: next.midX, y: next.midY)
        next.size = targetSize
        next.origin = CGPoint(
            x: (center.x - targetSize.width / 2.0).rounded(),
            y: (center.y - targetSize.height / 2.0).rounded()
        )
        setFrame(next, display: true)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscPressed?()
            return
        }
        super.keyDown(with: event)
    }

    override func close() {
        onWillCloseCleanup?()
        super.close()
    }
}

private final class OmniPinnedHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

private struct OmniPinnedWindowDragView: NSViewRepresentable {
    func makeNSView(context: Context) -> OmniPinnedWindowDragNSView {
        OmniPinnedWindowDragNSView()
    }

    func updateNSView(_ nsView: OmniPinnedWindowDragNSView, context: Context) {}

    final class OmniPinnedWindowDragNSView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

private struct OmniPinnedOverlayView: View {
    let kind: OmniPinnedOverlayKind
    let visualTheme: OmniVisualTheme
    let accentTheme: OmniAccentTheme
    let onCopy: @MainActor (OmniPinnedOverlayCopyPayload) -> Void
    let onCopyOCR: @MainActor (NSImage, String?) async -> Bool
    let onCycleOpacity: @MainActor () -> CGFloat
    let onResetScale: @MainActor () -> Void
    let onClose: @MainActor () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false
    @State private var currentOpacity: CGFloat = 1.0
    @State private var isRecognizingOCR = false
    @State private var inlineFeedback: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    var body: some View {
        let accent = OmniDesign.accent(for: accentTheme, visualTheme: visualTheme, colorScheme: colorScheme)
        ZStack(alignment: .topTrailing) {
            Group {
                switch kind {
                case .image(let img, _):
                    ZStack {
                        Image(nsImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08))
                        OmniPinnedWindowDragView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                case .text(let str):
                    ZStack(alignment: .top) {
                        ScrollView(.vertical, showsIndicators: true) {
                            Text(str)
                                .font(.system(size: 13))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .padding(.top, 28)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            OmniThemeAtmosphereLayer(
                                visualTheme: visualTheme,
                                accentTheme: accentTheme,
                                solidOpaque: true
                            )
                        }

                        OmniPinnedWindowDragView()
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                    }
                }
            }

            // 始终保留在视图树内避免首次点击因刚插入而失效；非悬停时保持柔和半透明
            HStack(spacing: 4) {
                toolbarButton(systemImage: "doc.on.doc", help: OmniL10n.tr("pinned.btn.copy")) {
                    switch kind {
                    case .image(let img, _): onCopy(.image(img))
                    case .text(let str): onCopy(.text(str))
                    }
                    showInlineFeedback(OmniL10n.tr("pinned.toast.copied"))
                }
                if case .image(let img, let existingOCR) = kind {
                    toolbarButton(
                        systemImage: isRecognizingOCR ? "hourglass" : "text.viewfinder",
                        help: OmniL10n.tr("pinned.btn.ocr")
                    ) {
                        guard !isRecognizingOCR else { return }
                        isRecognizingOCR = true
                        showInlineFeedback(OmniL10n.tr("pinned.status.ocrRunning"), persist: true)
                        Task { @MainActor in
                            let succeeded = await onCopyOCR(img, existingOCR)
                            isRecognizingOCR = false
                            showInlineFeedback(
                                OmniL10n.tr(succeeded ? "pinned.toast.ocrCopied" : "pinned.toast.ocrEmpty")
                            )
                        }
                    }
                }
                toolbarButton(
                    systemImage: currentOpacity < 0.95 ? "circle.lefthalf.filled" : "circle.fill",
                    help: OmniL10n.tr("pinned.btn.opacity")
                ) {
                    let next = onCycleOpacity()
                    currentOpacity = next
                    showInlineFeedback("\(Int((next * 100).rounded()))%")
                }
                toolbarButton(systemImage: "1.magnifyingglass", help: OmniL10n.tr("pinned.btn.resetSize")) {
                    onResetScale()
                    showInlineFeedback("100%")
                }
                toolbarButton(systemImage: "xmark", help: OmniL10n.tr("pinned.btn.close")) {
                    onClose()
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7))
            .padding(8)
            .opacity(isHovered ? 1.0 : 0.36)
        }
        .overlay(alignment: .bottom) {
            if let inlineFeedback {
                Text(inlineFeedback)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(accent.opacity(0.45), lineWidth: 0.8))
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accent.opacity(isHovered ? 0.72 : 0.35), lineWidth: isHovered ? 1.5 : 1.0)
                .allowsHitTesting(false)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }

    private func showInlineFeedback(_ text: String, persist: Bool = false) {
        feedbackTask?.cancel()
        withAnimation(.easeOut(duration: 0.14)) {
            inlineFeedback = text
        }
        guard !persist else { return }
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                inlineFeedback = nil
            }
        }
    }

    private func toolbarButton(
        systemImage: String,
        help: String,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 22, height: 22)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
#endif
