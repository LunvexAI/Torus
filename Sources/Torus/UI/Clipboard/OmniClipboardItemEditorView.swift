import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 屏蔽浮窗背景拖动并原生响应 ⌘C/⌘A/⌘X/⌘V/⌘Z 的 NSTextView 子类
@MainActor
private final class OmniSelectableTextView: NSTextView {
    override var mouseDownCanMoveWindow: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased()
        if flags == .command {
            switch key {
            case "c":
                copy(nil)
                return true
            case "a":
                selectAll(nil)
                return true
            case "x" where isEditable:
                cut(nil)
                return true
            case "v" where isEditable:
                paste(nil)
                return true
            case "z" where isEditable:
                undoManager?.undo()
                return true
            default:
                break
            }
        } else if flags == [.command, .shift], key == "z", isEditable {
            undoManager?.redo()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// 高性能基于 NSTextView 的只读或可编辑大文本视图（避免万字级剪贴板条目卡死 SwiftUI TextEditor/Text）
@MainActor
public struct OmniClipboardLargeTextView: NSViewRepresentable {
    @Binding public var text: String
    public let isEditable: Bool
    public let font: NSFont
    public let contentInset: NSSize

    public init(
        text: Binding<String>,
        isEditable: Bool,
        font: NSFont = .systemFont(ofSize: 12),
        contentInset: NSSize = NSSize(width: 4, height: 6)
    ) {
        self._text = text
        self.isEditable = isEditable
        self.font = font
        self.contentInset = contentInset
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = OmniSelectableTextView()
        textView.delegate = context.coordinator
        textView.isEditable = isEditable
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = isEditable
        textView.drawsBackground = false
        textView.font = font
        textView.textColor = .labelColor
        textView.textContainerInset = contentInset
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.string = text
        if #available(macOS 15.1, *) {
            textView.writingToolsBehavior = isEditable ? .complete : .limited
        }

        scrollView.documentView = textView
        return scrollView
    }

    public func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
        }
        textView.isEditable = isEditable
        textView.font = font
        textView.textContainerInset = contentInset
        if #available(macOS 15.1, *) {
            textView.writingToolsBehavior = isEditable ? .complete : .limited
        }
    }

    public final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: OmniClipboardLargeTextView

        init(_ parent: OmniClipboardLargeTextView) {
            self.parent = parent
        }

        public func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let next = tv.string
            if parent.text != next {
                parent.text = next
            }
        }
    }
}

/// 剪贴板历史条目独立编辑器（别名、置顶永久单字符快捷键与纯文本内容编辑）
@MainActor
public struct OmniClipboardItemEditorView: View {
    private static let editableCharacterLimit = 50_000

    public let entry: OmniClipboardEntry
    public let initialBodyText: String
    public let availablePinKeys: [String]
    public let brandAccent: Color
    public let onSave: @MainActor (_ customTitle: String?, _ pinKey: String?, _ updatedPlainText: String?) -> Void
    public let onCancel: @MainActor () -> Void

    @State private var editableTitle: String
    @State private var editableBody: String
    @State private var selectedPinKey: String?

    private var canEditBody: Bool {
        (entry.contentKind == .text || entry.contentKind == .link) && initialBodyText.count <= Self.editableCharacterLimit
    }

    private var isBodyTooLarge: Bool {
        (entry.contentKind == .text || entry.contentKind == .link) && initialBodyText.count > Self.editableCharacterLimit
    }

    private var bodyModified: Bool {
        canEditBody && editableBody != initialBodyText
    }

    private var hasAnyChange: Bool {
        let origTitle = entry.customTitle ?? ""
        return editableTitle != origTitle || selectedPinKey != entry.pinKey || bodyModified
    }

    public init(
        entry: OmniClipboardEntry,
        initialBodyText: String,
        availablePinKeys: [String],
        brandAccent: Color,
        onSave: @escaping @MainActor (_ customTitle: String?, _ pinKey: String?, _ updatedPlainText: String?) -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        self.entry = entry
        self.initialBodyText = initialBodyText
        self.availablePinKeys = availablePinKeys
        self.brandAccent = brandAccent
        self.onSave = onSave
        self.onCancel = onCancel
        self._editableTitle = State(initialValue: entry.customTitle ?? "")
        self._editableBody = State(initialValue: initialBodyText)
        self._selectedPinKey = State(initialValue: entry.pinKey)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(OmniL10n.tr("clipboard.editor.header"))
                .font(.system(size: 14, weight: .bold))

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(OmniL10n.tr("clipboard.editor.aliasLabel"))
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 84, alignment: .leading)
                    TextField(OmniL10n.tr("clipboard.editor.aliasPlaceholder"), text: $editableTitle)
                        .textFieldStyle(.roundedBorder)
                        .disabled(entry.contentKind == .image)
                }

                if entry.isPinned {
                    let choices = OmniClipboardPinPool.sortedPins(Set(availablePinKeys + [entry.pinKey, selectedPinKey].compactMap { $0 }))
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(OmniL10n.tr("clipboard.editor.pinKeyLabel"))
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 84, alignment: .leading)
                        Picker("", selection: $selectedPinKey) {
                            ForEach(choices, id: \.self) { pin in
                                Text(pin.uppercased()).tag(Optional(pin))
                            }
                        }
                        .labelsHidden()
                        .frame(width: 140, alignment: .leading)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(OmniL10n.tr("clipboard.editor.contentLabel"))
                        .font(.system(size: 12.5, weight: .semibold))
                    if isBodyTooLarge {
                        Label(OmniL10n.tr("clipboard.editor.tooLargeWarning"), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if entry.hasRichFormatting && bodyModified {
                        Label(OmniL10n.tr("clipboard.editor.richTextWarning"), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Group {
                    if entry.contentKind == .text || entry.contentKind == .link {
                        OmniClipboardLargeTextView(
                            text: $editableBody,
                            isEditable: canEditBody,
                            font: .systemFont(ofSize: 12)
                        )
                    } else {
                        Text(OmniL10n.tr("clipboard.editor.nonTextNotice"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(10)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 190, maxHeight: 280)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            OmniGlassControlGroup(spacing: 8) {
                HStack {
                    Spacer()
                    Button(OmniL10n.tr("clipboard.editor.cancel"), role: .cancel, action: onCancel)
                        .keyboardShortcut(.cancelAction)
                        .omniGlassActionButton(prominent: false)

                    Button(OmniL10n.tr("clipboard.editor.save")) {
                        let cleanTitle = editableTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(
                            cleanTitle.isEmpty ? nil : cleanTitle,
                            selectedPinKey,
                            bodyModified ? editableBody : nil
                        )
                    }
                    .omniGlassActionButton(prominent: true, tint: brandAccent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!hasAnyChange)
                }
            }
        }
        .padding(16)
        .frame(width: 520, height: 390)
    }
}

/// 常用剪贴板片段（Snippets）新建与编辑独立弹窗
@MainActor
public struct OmniClipboardSnippetEditorView: View {
    public let existing: OmniClipboardSnippet?
    public let brandAccent: Color
    public let onSave: @MainActor (_ title: String, _ keyword: String, _ content: String) -> Void
    public let onCancel: @MainActor () -> Void

    @State private var title: String
    @State private var keyword: String
    @State private var content: String

    public init(
        existing: OmniClipboardSnippet?,
        brandAccent: Color,
        onSave: @escaping @MainActor (_ title: String, _ keyword: String, _ content: String) -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        self.existing = existing
        self.brandAccent = brandAccent
        self.onSave = onSave
        self.onCancel = onCancel
        self._title = State(initialValue: existing?.title ?? "")
        self._keyword = State(initialValue: existing?.keyword ?? "")
        self._content = State(initialValue: existing?.content ?? "")
    }

    private var canSave: Bool {
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(OmniL10n.tr(existing == nil ? "clipboard.snippet.editor.newTitle" : "clipboard.snippet.editor.editTitle"))
                .font(.system(size: 14, weight: .bold))

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(OmniL10n.tr("clipboard.snippet.editor.titleLabel"))
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 84, alignment: .leading)
                    TextField(OmniL10n.tr("clipboard.snippet.editor.titlePlaceholder"), text: $title)
                        .textFieldStyle(.roundedBorder)
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(OmniL10n.tr("clipboard.snippet.editor.keywordLabel"))
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 84, alignment: .leading)
                    TextField(OmniL10n.tr("clipboard.snippet.editor.keywordPlaceholder"), text: $keyword)
                        .textFieldStyle(.roundedBorder)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(OmniL10n.tr("clipboard.editor.contentLabel"))
                    .font(.system(size: 12.5, weight: .semibold))
                OmniClipboardLargeTextView(
                    text: $content,
                    isEditable: true,
                    font: .systemFont(ofSize: 12)
                )
                .frame(maxWidth: .infinity, minHeight: 170, maxHeight: 250)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            OmniGlassControlGroup(spacing: 8) {
                HStack {
                    Spacer()
                    Button(OmniL10n.tr("clipboard.editor.cancel"), role: .cancel, action: onCancel)
                        .keyboardShortcut(.cancelAction)
                        .omniGlassActionButton(prominent: false)

                    Button(OmniL10n.tr("clipboard.editor.save")) {
                        onSave(title, keyword, content)
                    }
                    .omniGlassActionButton(prominent: true, tint: brandAccent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSave)
                }
            }
        }
        .padding(16)
        .frame(width: 480, height: 370)
    }
}
#endif
