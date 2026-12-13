import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 剪贴板列表顶部顺序粘贴栈叠层卡与侧滑明细队列视图
@MainActor
public struct OmniClipboardPasteStackView: View {
    public let snapshot: OmniClipboardPasteStackSnapshot
    public let entriesByID: [UUID: OmniClipboardEntry]
    public let isSelected: Bool
    public let brandAccent: Color
    public let onSelectStack: @MainActor () -> Void
    public let onStopStack: @MainActor () -> Void

    public init(
        snapshot: OmniClipboardPasteStackSnapshot,
        entriesByID: [UUID: OmniClipboardEntry],
        isSelected: Bool,
        brandAccent: Color,
        onSelectStack: @escaping @MainActor () -> Void,
        onStopStack: @escaping @MainActor () -> Void
    ) {
        self.snapshot = snapshot
        self.entriesByID = entriesByID
        self.isSelected = isSelected
        self.brandAccent = brandAccent
        self.onSelectStack = onSelectStack
        self.onStopStack = onStopStack
    }

    public var body: some View {
        let previewItems = Array(snapshot.entryIDs.prefix(3))
        if let headID = previewItems.first, let headEntry = entriesByID[headID] {
            ZStack(alignment: .top) {
                if previewItems.count >= 3 {
                    stackCardLayer(title: nil, subtitle: nil, remaining: nil)
                        .scaleEffect(0.94, anchor: .bottom)
                        .offset(y: 6)
                        .opacity(0.42)
                }
                if previewItems.count >= 2 {
                    stackCardLayer(title: nil, subtitle: nil, remaining: nil)
                        .scaleEffect(0.97, anchor: .bottom)
                        .offset(y: 3)
                        .opacity(0.68)
                }
                stackCardLayer(
                    title: headEntry.displayTitle(showSpecialSymbols: true),
                    subtitle: OmniL10n.tr(snapshot.removeFormatting ? "clipboard.stack.modePlain" : "clipboard.stack.modeOriginal"),
                    remaining: snapshot.entryIDs.count
                )
            }
            .padding(.bottom, previewItems.count > 1 ? 6 : 0)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelectStack()
            }
        }
    }

    private func stackCardLayer(title: String?, subtitle: String?, remaining: Int?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(brandAccent)

            if let title {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }

            if let remaining {
                Text("\(remaining)")
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(brandAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(brandAccent.opacity(0.15))
                    .clipShape(Capsule())

                Button(action: onStopStack) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("clipboard.stack.stop"))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(isSelected ? brandAccent.opacity(0.18) : Color.primary.opacity(0.06))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? brandAccent.opacity(0.55) : Color.primary.opacity(0.12), lineWidth: 0.9)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// 侧滑面板中的顺序粘贴栈完整队列列表
@MainActor
public struct OmniClipboardPasteStackDetailView: View {
    public let snapshot: OmniClipboardPasteStackSnapshot
    public let entriesByID: [UUID: OmniClipboardEntry]
    public let brandAccent: Color
    public let onStopStack: @MainActor () -> Void

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(OmniL10n.tr("clipboard.stack.queueTitle"), systemImage: "square.stack.3d.up")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button(OmniL10n.tr("clipboard.stack.stop"), action: onStopStack)
                    .controlSize(.mini)
            }
            Text(OmniL10n.tr("clipboard.stack.queueHint"))
                .font(.caption2)
                .foregroundStyle(.secondary)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(snapshot.entryIDs.enumerated()), id: \.offset) { idx, entryID in
                        if let entry = entriesByID[entryID] {
                            HStack(spacing: 6) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(idx == 0 ? brandAccent : .secondary)
                                    .frame(width: 18)
                                Text(entry.displayTitle(showSpecialSymbols: true))
                                    .font(.system(size: 11, weight: idx == 0 ? .semibold : .regular))
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(idx == 0 ? brandAccent.opacity(0.12) : Color.primary.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                }
            }
        }
    }
}
#endif
