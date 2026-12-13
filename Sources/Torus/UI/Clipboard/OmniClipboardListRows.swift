import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 列表行内多格式条目视图（应用图标、HEX 色块、可调高图片缩略图、四模式搜索高亮、多选编号与实时修饰键快捷键提示）
@MainActor
public struct OmniClipboardListRowView: View {
    public let hit: OmniClipboardSearchHit
    public let shortcutKeyLabel: String?
    public let activeModifiers: OmniClipboardModifierMask
    public let selectionIndex: Int?
    public let isSelected: Bool
    public let isHovered: Bool
    public let justCopied: Bool
    public let preferences: OmniClipboardPreferences
    public let brandAccent: Color
    public let isKeyboardNavigating: Bool
    public let hoverRegistry: OmniClipboardRowHoverRegistry
    public let imageDataLoader: @MainActor (UUID) -> Data?
    public let onHoverSelect: @MainActor () -> Void
    public let onTapSelect: @MainActor (_ modifiers: OmniClipboardModifierMask) -> Void
    public let onTogglePin: @MainActor () -> Void
    public let onEdit: @MainActor () -> Void
    public let onDelete: @MainActor () -> Void

    @State private var thumbnail: NSImage? = nil
    @State private var thumbnailTask: Task<Void, Never>? = nil

    public var body: some View {
        let entry = hit.entry
        let displayTitle = entry.displayTitle(showSpecialSymbols: preferences.showSpecialSymbols)

        HStack(spacing: 7) {
            if preferences.showApplicationIcons {
                appOrKindIcon(for: entry)
            }

            if preferences.showHexColorSwatch, let rgba = entry.hexColor {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha))
                    .frame(width: 13, height: 13)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.7)
                    )
            }

            if entry.contentKind == .image {
                imageThumbnailView(for: entry, fallbackTitle: displayTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                highlightedTitleView(displayTitle: displayTitle, ranges: hit.titleRanges, isPinned: entry.isPinned)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isHovered || isSelected {
                quickRowActions(for: entry)
            }

            HStack(spacing: 4) {
                if let selectionIndex {
                    Text("\(selectionIndex + 1)")
                        .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(brandAccent, in: Capsule())
                }

                if justCopied {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(brandAccent)
                } else if let shortcutBadgeText {
                    Text(shortcutBadgeText)
                        .font(.system(size: 9.5, weight: .medium).monospaced())
                        .foregroundStyle(isSelected ? brandAccent : Color.secondary.opacity(0.75))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(isSelected ? brandAccent.opacity(0.15) : Color.primary.opacity(0.045))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, entry.contentKind == .image ? 5 : 4)
        .frame(minHeight: entry.contentKind == .image ? max(28, CGFloat(preferences.imageMaxHeightPt) + 6) : 26)
        .background {
            ZStack {
                rowBackground
                OmniClipboardRowBoundsAnchor(
                    target: .entry(entry.id),
                    registry: hoverRegistry
                )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(isSelected ? brandAccent.opacity(0.45) : Color.clear, lineWidth: 0.9)
        )
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering && !isKeyboardNavigating {
                onHoverSelect()
            }
        }
        .onChange(of: isKeyboardNavigating) { _, isKB in
            if !isKB && isHovered {
                onHoverSelect()
            }
        }
        .onTapGesture {
            let flags = OmniClipboardModifierMask(nsFlags: NSEvent.modifierFlags)
            onTapSelect(flags)
        }
    }

    private var rowBackground: Color {
        if isSelected { return brandAccent.opacity(0.15) }
        if isHovered { return Color.primary.opacity(0.06) }
        // macOS 26 会跳过纯 Color.clear 的 SwiftUI 悬停命中，保留微透明占位确保全行触发
        return Color.white.opacity(0.001)
    }

    private var shortcutBadgeText: String? {
        guard let key = shortcutKeyLabel, !key.isEmpty else { return nil }
        let action = OmniClipboardActionResolver.resolveAction(
            modifiers: activeModifiers,
            pasteByDefault: preferences.pasteByDefault,
            removeFormattingByDefault: preferences.removeFormattingByDefault
        )
        let resolvedMods: OmniClipboardModifierMask
        if action != .unknown && !activeModifiers.isEmpty {
            resolvedMods = activeModifiers
        } else {
            let defaultAction: OmniClipboardAction = preferences.pasteByDefault
                ? (preferences.removeFormattingByDefault ? .pasteWithoutFormatting : .paste)
                : .copy
            resolvedMods = OmniClipboardActionResolver.modifierMask(
                for: defaultAction,
                pasteByDefault: preferences.pasteByDefault,
                removeFormattingByDefault: preferences.removeFormattingByDefault
            )
        }
        return "\(resolvedMods.displaySymbols)\(key.uppercased())"
    }

    @ViewBuilder
    private func appOrKindIcon(for entry: OmniClipboardEntry) -> some View {
        if let bundleID = entry.sourceAppBundleID,
           let icon = OmniClipboardAppIconResolver.icon(forBundleID: bundleID) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 15, height: 15)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        } else {
            Image(systemName: symbolName(for: entry.contentKind))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(brandAccent)
                .frame(width: 15, height: 15)
        }
    }

    @ViewBuilder
    private func imageThumbnailView(for entry: OmniClipboardEntry, fallbackTitle: String) -> some View {
        let maxHeight = CGFloat(max(16.0, min(200.0, preferences.imageMaxHeightPt)))
        let displayThumb = thumbnail ?? OmniClipboardPreviewCache.cachedThumbnail(for: entry.id, maxHeightPt: maxHeight)
        HStack(spacing: 7) {
            ZStack {
                if let displayThumb {
                    Image(nsImage: displayThumb)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 200, maxHeight: maxHeight)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .onAppear {
                loadThumbnailIfNeeded(for: entry, maxHeight: maxHeight)
            }
            .onDisappear {
                thumbnailTask?.cancel()
                thumbnailTask = nil
            }
            .onChange(of: entry.id) { _, _ in
                loadThumbnailIfNeeded(for: entry, maxHeight: maxHeight)
            }
            .onChange(of: Int(maxHeight.rounded())) { _, _ in
                loadThumbnailIfNeeded(for: entry, maxHeight: maxHeight)
            }

            if let ocr = entry.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
                Text(ocr.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if let w = entry.imagePixelWidth, let h = entry.imagePixelHeight {
                Text("\(w) × \(h)")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func highlightedTitleView(displayTitle: String, ranges: [Range<String.Index>], isPinned: Bool) -> some View {
        HStack(spacing: 4) {
            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(brandAccent)
            }
            if !ranges.isEmpty, let attr = buildHighlightedAttributedString(title: displayTitle, ranges: ranges) {
                Text(attr)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                Text(displayTitle)
                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    private func buildHighlightedAttributedString(title: String, ranges: [Range<String.Index>]) -> AttributedString? {
        let short = String(title.prefix(500))
        var attributed = AttributedString(short)
        for range in ranges where range.upperBound <= short.endIndex {
            if let lower = AttributedString.Index(range.lowerBound, within: attributed),
               let upper = AttributedString.Index(range.upperBound, within: attributed) {
                switch preferences.highlightStyle {
                case .bold:
                    attributed[lower..<upper].font = .system(size: 12, weight: .bold)
                case .italic:
                    attributed[lower..<upper].font = .system(size: 12).italic()
                case .underline:
                    attributed[lower..<upper].underlineStyle = .single
                case .color:
                    attributed[lower..<upper].backgroundColor = Color.yellow.opacity(0.65)
                    attributed[lower..<upper].foregroundColor = .black
                }
            }
        }
        return attributed
    }

    private func quickRowActions(for entry: OmniClipboardEntry) -> some View {
        HStack(spacing: 3) {
            if entry.contentKind == .text || entry.contentKind == .link {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("clipboard.preview.editItem"))
            }

            Button(action: onTogglePin) {
                Image(systemName: entry.isPinned ? "pin.slash" : "pin")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(entry.isPinned ? brandAccent : .secondary)
                    .frame(width: 18, height: 18)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(OmniL10n.tr(entry.isPinned ? "console.clipboard.unpin" : "console.clipboard.pin"))

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(OmniL10n.tr("console.clipboard.delete"))
        }
    }

    private func loadThumbnailIfNeeded(for entry: OmniClipboardEntry, maxHeight: CGFloat) {
        if let hit = OmniClipboardPreviewCache.cachedThumbnail(for: entry.id, maxHeightPt: maxHeight) {
            thumbnail = hit
            return
        }
        thumbnailTask?.cancel()
        thumbnail = nil
        guard let data = imageDataLoader(entry.id), !data.isEmpty else { return }
        let targetID = entry.id
        thumbnailTask = Task { @MainActor in
            let decoded = await OmniClipboardPreviewCache.decodeThumbnailOffMain(id: targetID, data: data, maxHeightPt: maxHeight)
            guard !Task.isCancelled else { return }
            thumbnail = decoded
        }
    }

    private func symbolName(for kind: OmniClipboardContentKind) -> String {
        switch kind {
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "doc.on.doc"
        }
    }
}

/// 窗口级行可见区域注册表：记录每条剪贴板行及粘贴栈锚点对应的底层 NSView，
/// 由浮动面板在 mouseMoved / scrollWheel 时统一做 AppKit visibleRect 坐标命中测试，
/// 避免 SwiftUI LazyVStack / 非激活浮窗 / 窗口扩缩后 NSTrackingArea 失效导致只触发首次悬停的问题。
@MainActor
public final class OmniClipboardRowHoverRegistry {
    public enum HitTarget: Equatable, Sendable {
        case entry(UUID)
        case pasteStack
        case previewArea
    }

    private final class AnchorBox {
        var target: HitTarget
        weak var view: NSView?

        init(target: HitTarget, view: NSView) {
            self.target = target
            self.view = view
        }
    }

    private var boxesByViewID: [ObjectIdentifier: AnchorBox] = [:]

    public init() {}

    public func register(target: HitTarget, view: NSView) {
        let key = ObjectIdentifier(view)
        boxesByViewID[key] = AnchorBox(target: target, view: view)
    }

    public func unregister(target: HitTarget, view: NSView) {
        let key = ObjectIdentifier(view)
        guard let box = boxesByViewID[key],
              box.target == target,
              box.view === view || box.view == nil else {
            return
        }
        boxesByViewID.removeValue(forKey: key)
    }

    public func removeView(_ view: NSView) {
        boxesByViewID.removeValue(forKey: ObjectIdentifier(view))
    }

    public func hitTarget(atWindowPoint windowPoint: NSPoint, in window: NSWindow) -> HitTarget? {
        var staleKeys: [ObjectIdentifier] = []
        var matched: HitTarget? = nil
        var fallbackPreview: HitTarget? = nil

        for (key, box) in boxesByViewID {
            guard let view = box.view else {
                staleKeys.append(key)
                continue
            }
            guard view.window === window, !view.isHiddenOrHasHiddenAncestor else {
                continue
            }
            let visible = view.visibleRect
            guard !visible.isEmpty else { continue }
            let rectInWindow = view.convert(visible, to: nil)
            if rectInWindow.contains(windowPoint) {
                if case .previewArea = box.target {
                    fallbackPreview = .previewArea
                } else {
                    matched = box.target
                    break
                }
            }
        }

        for key in staleKeys {
            boxesByViewID.removeValue(forKey: key)
        }
        return matched ?? fallbackPreview
    }
}

/// 穿透式行矩形锚点视图（hitTest 返回 nil，不拦截任何点击、滚动或拖拽事件）。
@MainActor
public struct OmniClipboardRowBoundsAnchor: NSViewRepresentable {
    public let target: OmniClipboardRowHoverRegistry.HitTarget
    public let registry: OmniClipboardRowHoverRegistry

    public init(
        target: OmniClipboardRowHoverRegistry.HitTarget,
        registry: OmniClipboardRowHoverRegistry
    ) {
        self.target = target
        self.registry = registry
    }

    public func makeNSView(context: Context) -> OmniClipboardRowAnchorNSView {
        let view = OmniClipboardRowAnchorNSView(frame: .zero)
        view.attach(target: target, registry: registry)
        return view
    }

    public func updateNSView(_ nsView: OmniClipboardRowAnchorNSView, context: Context) {
        nsView.attach(target: target, registry: registry)
    }

    public static func dismantleNSView(_ nsView: OmniClipboardRowAnchorNSView, coordinator: ()) {
        nsView.detachFromRegistry()
    }
}

@MainActor
public final class OmniClipboardRowAnchorNSView: NSView {
    private weak var registry: OmniClipboardRowHoverRegistry?
    private var currentTarget: OmniClipboardRowHoverRegistry.HitTarget?

    override public func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, let registry, let currentTarget {
            registry.register(target: currentTarget, view: self)
        }
    }

    fileprivate func attach(target: OmniClipboardRowHoverRegistry.HitTarget, registry: OmniClipboardRowHoverRegistry) {
        let registryChanged = self.registry !== registry
        let targetChanged = self.currentTarget != target
        if registryChanged || targetChanged {
            detachFromRegistry()
            self.registry = registry
            self.currentTarget = target
        }
        registry.register(target: target, view: self)
    }

    fileprivate func detachFromRegistry() {
        if let registry {
            if let currentTarget {
                registry.unregister(target: currentTarget, view: self)
            } else {
                registry.removeView(self)
            }
        }
        currentTarget = nil
    }
}
#endif
