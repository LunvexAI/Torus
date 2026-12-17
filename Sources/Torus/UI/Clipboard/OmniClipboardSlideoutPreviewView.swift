import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import ImageIO
#if canImport(CoreImage)
import CoreImage
#endif
import SwiftUI

/// 全局共享剪贴板媒体/长文本内存缓存（使用 ImageIO 后台降采样，彻底消除重复磁盘读取与主线程卡顿）
@MainActor
public enum OmniClipboardPreviewCache {
    private static let previewImageCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 32
        return c
    }()

    private static let thumbnailCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 120
        return c
    }()

    private static var thumbnailKeysByID: [UUID: Set<NSString>] = [:]
    private static var fullTextCache: [UUID: String] = [:]
    private static var fullTextOrder: [UUID] = []

    private static func previewKey(for id: UUID) -> NSString {
        id.uuidString as NSString
    }

    private static func thumbKey(for id: UUID, maxHeightPt: CGFloat) -> NSString {
        "\(id.uuidString)-\(Int(maxHeightPt.rounded()))" as NSString
    }

    public static func cachedPreviewImage(for id: UUID) -> NSImage? {
        previewImageCache.object(forKey: previewKey(for: id))
    }

    public static func cachedThumbnail(for id: UUID, maxHeightPt: CGFloat) -> NSImage? {
        thumbnailCache.object(forKey: thumbKey(for: id, maxHeightPt: maxHeightPt))
    }

    public static func cachedFullText(for id: UUID) -> String? {
        fullTextCache[id]
    }

    public static func storeFullText(_ text: String, for id: UUID) {
        if fullTextCache[id] == nil {
            fullTextOrder.append(id)
            if fullTextOrder.count > 64 {
                let evicted = fullTextOrder.removeFirst()
                fullTextCache.removeValue(forKey: evicted)
            }
        }
        fullTextCache[id] = text
    }

    public static func invalidate(id: UUID) {
        previewImageCache.removeObject(forKey: previewKey(for: id))
        if let keys = thumbnailKeysByID.removeValue(forKey: id) {
            for key in keys {
                thumbnailCache.removeObject(forKey: key)
            }
        }
        fullTextCache.removeValue(forKey: id)
        fullTextOrder.removeAll { $0 == id }
    }

    public static func invalidateAll() {
        previewImageCache.removeAllObjects()
        thumbnailCache.removeAllObjects()
        thumbnailKeysByID.removeAll()
        fullTextCache.removeAll()
        fullTextOrder.removeAll()
    }

    public static func decodePreviewImageOffMain(id: UUID, data: Data) async -> NSImage? {
        if let hit = cachedPreviewImage(for: id) {
            return hit
        }
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.decodeImageIO(data: data, maxPixelSize: 1600)
        }.value
        if let decoded {
            previewImageCache.setObject(decoded, forKey: previewKey(for: id))
        }
        return decoded
    }

    public static func decodeThumbnailOffMain(id: UUID, data: Data, maxHeightPt: CGFloat) async -> NSImage? {
        if let hit = cachedThumbnail(for: id, maxHeightPt: maxHeightPt) {
            return hit
        }
        let maxPx = max(64, Int((maxHeightPt * 2.5).rounded()))
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.decodeImageIO(data: data, maxPixelSize: maxPx)
        }.value
        if let decoded {
            let key = thumbKey(for: id, maxHeightPt: maxHeightPt)
            thumbnailCache.setObject(decoded, forKey: key)
            thumbnailKeysByID[id, default: []].insert(key)
        }
        return decoded
    }

    nonisolated private static func decodeImageIO(data: Data, maxPixelSize: Int) -> NSImage? {
        guard !data.isEmpty else { return nil }
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        if let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) {
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixelSize),
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
                return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            }
            let fullOptions: [CFString: Any] = [
                kCGImageSourceShouldCacheImmediately: true
            ]
            if let cgImage = CGImageSourceCreateImageAtIndex(source, 0, fullOptions as CFDictionary) {
                return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            }
        }
        return NSImage(data: data)
    }
}

/// 侧滑独立预览面板：零延迟共享图像缓存、双击缩放、大文本查看、OCR 复制、HEX 色卡与完整元数据
@MainActor
public struct OmniClipboardSlideoutPreviewView: View {
    public let selectedEntry: OmniClipboardEntry?
    public let pasteStackSnapshot: OmniClipboardPasteStackSnapshot?
    public let entriesByID: [UUID: OmniClipboardEntry]
    public let isStackSelected: Bool
    public let fullTextLoader: @MainActor (OmniClipboardEntry) -> String
    public let imageDataLoader: @MainActor (UUID) -> Data?
    public let pinShortcutLabel: String?
    public let deleteShortcutLabel: String?
    public let brandAccent: Color
    public let isAppleIntelligenceAvailable: Bool

    public let onCopyOCRText: @MainActor (String) -> Void
    public let onRequestOCR: @MainActor (UUID) -> Void
    public let onRerunOCR: @MainActor (UUID) -> Void
    public let onSaveAsSnippet: @MainActor (OmniClipboardEntry) -> Void
    public let onTransformWithAI: @MainActor (OmniClipboardEntry, OmniAIClipboardTransformMode) async -> Result<String, OmniAppleIntelligenceError>
    public let onExtractTagsWithAI: @MainActor (OmniClipboardEntry) async -> Result<[String], OmniAppleIntelligenceError>
    public let onSearchByTag: @MainActor (String) -> Void
    public let onSmartSaveSnippetWithAI: @MainActor (OmniClipboardEntry) async -> OmniAISnippetSuggestion?
    public let onPinToScreen: @MainActor (OmniClipboardEntry) -> Void
    public let onShareViaAirDrop: @MainActor (OmniClipboardEntry) -> Void
    public let onTogglePin: @MainActor (OmniClipboardEntry) -> Void
    public let onEditEntry: @MainActor (OmniClipboardEntry) -> Void
    public let onDeleteEntry: @MainActor (OmniClipboardEntry) -> Void
    public let onStopPasteStack: @MainActor () -> Void

    private enum ImagePreviewState {
        case idle
        case loading(UUID)
        case loaded(UUID, NSImage)
        case unavailable(UUID)
    }

    @Environment(\.colorScheme) private var colorScheme
    @State private var imageState: ImagePreviewState = .idle
    @State private var fullText: String = ""
    @State private var fullTextEntryID: UUID? = nil
    @State private var isZoomed: Bool = false
    @State private var loadTask: Task<Void, Never>? = nil
    @State private var detectedQRCodeText: String? = nil
    @State private var qrScanTask: Task<Void, Never>? = nil
    @State private var aiResultText: String? = nil
    @State private var aiExtractedTags: [String] = []
    @State private var aiErrorText: String? = nil
    @State private var isRunningAIAction: Bool = false

    public init(
        selectedEntry: OmniClipboardEntry?,
        pasteStackSnapshot: OmniClipboardPasteStackSnapshot?,
        entriesByID: [UUID: OmniClipboardEntry],
        isStackSelected: Bool,
        fullTextLoader: @escaping @MainActor (OmniClipboardEntry) -> String,
        imageDataLoader: @escaping @MainActor (UUID) -> Data?,
        pinShortcutLabel: String?,
        deleteShortcutLabel: String?,
        brandAccent: Color,
        isAppleIntelligenceAvailable: Bool = false,
        onCopyOCRText: @escaping @MainActor (String) -> Void,
        onRequestOCR: @escaping @MainActor (UUID) -> Void = { _ in },
        onRerunOCR: @escaping @MainActor (UUID) -> Void = { _ in },
        onSaveAsSnippet: @escaping @MainActor (OmniClipboardEntry) -> Void = { _ in },
        onTransformWithAI: @escaping @MainActor (OmniClipboardEntry, OmniAIClipboardTransformMode) async -> Result<String, OmniAppleIntelligenceError> = { _, _ in .failure(.emptyInput) },
        onExtractTagsWithAI: @escaping @MainActor (OmniClipboardEntry) async -> Result<[String], OmniAppleIntelligenceError> = { _ in .failure(.emptyInput) },
        onSearchByTag: @escaping @MainActor (String) -> Void = { _ in },
        onSmartSaveSnippetWithAI: @escaping @MainActor (OmniClipboardEntry) async -> OmniAISnippetSuggestion? = { _ in nil },
        onPinToScreen: @escaping @MainActor (OmniClipboardEntry) -> Void = { _ in },
        onShareViaAirDrop: @escaping @MainActor (OmniClipboardEntry) -> Void = { _ in },
        onTogglePin: @escaping @MainActor (OmniClipboardEntry) -> Void,
        onEditEntry: @escaping @MainActor (OmniClipboardEntry) -> Void,
        onDeleteEntry: @escaping @MainActor (OmniClipboardEntry) -> Void,
        onStopPasteStack: @escaping @MainActor () -> Void
    ) {
        self.selectedEntry = selectedEntry
        self.pasteStackSnapshot = pasteStackSnapshot
        self.entriesByID = entriesByID
        self.isStackSelected = isStackSelected
        self.fullTextLoader = fullTextLoader
        self.imageDataLoader = imageDataLoader
        self.pinShortcutLabel = pinShortcutLabel
        self.deleteShortcutLabel = deleteShortcutLabel
        self.brandAccent = brandAccent
        self.isAppleIntelligenceAvailable = isAppleIntelligenceAvailable
        self.onCopyOCRText = onCopyOCRText
        self.onRequestOCR = onRequestOCR
        self.onRerunOCR = onRerunOCR
        self.onSaveAsSnippet = onSaveAsSnippet
        self.onTransformWithAI = onTransformWithAI
        self.onExtractTagsWithAI = onExtractTagsWithAI
        self.onSearchByTag = onSearchByTag
        self.onSmartSaveSnippetWithAI = onSmartSaveSnippetWithAI
        self.onPinToScreen = onPinToScreen
        self.onShareViaAirDrop = onShareViaAirDrop
        self.onTogglePin = onTogglePin
        self.onEditEntry = onEditEntry
        self.onDeleteEntry = onDeleteEntry
        self.onStopPasteStack = onStopPasteStack
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbarSection

            if isStackSelected, let pasteStackSnapshot {
                OmniClipboardPasteStackDetailView(
                    snapshot: pasteStackSnapshot,
                    entriesByID: entriesByID,
                    brandAccent: brandAccent,
                    onStopStack: onStopPasteStack
                )
            } else if let entry = selectedEntry {
                contentBody(for: entry)
                Spacer(minLength: 4)
                Divider()
                metadataFooter(for: entry)
            } else {
                Spacer()
                Text(OmniL10n.tr("clipboard.preview.nothingSelected"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            syncAndLoadContent(for: selectedEntry)
        }
        .onDisappear {
            loadTask?.cancel()
            loadTask = nil
            qrScanTask?.cancel()
            qrScanTask = nil
        }
        .onChange(of: selectedEntry?.id) { _, _ in
            syncAndLoadContent(for: selectedEntry)
        }
    }

    private func syncAndLoadContent(for entry: OmniClipboardEntry?) {
        loadTask?.cancel()
        loadTask = nil
        qrScanTask?.cancel()
        qrScanTask = nil
        detectedQRCodeText = nil
        aiResultText = nil
        aiExtractedTags = []
        aiErrorText = nil
        isRunningAIAction = false
        isZoomed = false

        guard let entry else {
            imageState = .idle
            fullText = ""
            fullTextEntryID = nil
            return
        }

        if entry.contentKind == .image {
            fullText = entry.ocrText ?? ""
            fullTextEntryID = entry.id
            if (entry.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
                onRequestOCR(entry.id)
            }
            if let cached = OmniClipboardPreviewCache.cachedPreviewImage(for: entry.id) {
                imageState = .loaded(entry.id, cached)
                scheduleQRCodeDetection(for: entry.id, image: cached)
                return
            }
            guard let rawData = imageDataLoader(entry.id), !rawData.isEmpty else {
                imageState = .unavailable(entry.id)
                return
            }
            let targetID = entry.id
            imageState = .loading(targetID)
            loadTask = Task { @MainActor in
                let decoded = await OmniClipboardPreviewCache.decodePreviewImageOffMain(id: targetID, data: rawData)
                guard !Task.isCancelled, selectedEntry?.id == targetID else { return }
                if let decoded {
                    imageState = .loaded(targetID, decoded)
                    scheduleQRCodeDetection(for: targetID, image: decoded)
                } else {
                    imageState = .unavailable(targetID)
                }
            }
            return
        }

        imageState = .idle
        if let cachedText = OmniClipboardPreviewCache.cachedFullText(for: entry.id) {
            fullText = cachedText
            fullTextEntryID = entry.id
            return
        }

        let summary = entry.plainTextRepresentation
        fullText = summary
        fullTextEntryID = entry.id
        if entry.contentKind == .text || entry.contentKind == .link {
            let targetID = entry.id
            let targetEntry = entry
            loadTask = Task { @MainActor in
                let resolved = fullTextLoader(targetEntry)
                OmniClipboardPreviewCache.storeFullText(resolved, for: targetID)
                guard !Task.isCancelled, selectedEntry?.id == targetID else { return }
                fullText = resolved
                fullTextEntryID = targetID
            }
        }
    }

    private var toolbarSection: some View {
        HStack(spacing: 8) {
            if let entry = selectedEntry {
                Text(OmniL10n.tr("clipboard.preview.title"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)

                OmniGlassControlGroup(spacing: 5) {
                    HStack(spacing: 5) {
                        if entry.contentKind == .image {
                            Button {
                                isZoomed.toggle()
                            } label: {
                                Image(systemName: isZoomed ? "minus.magnifyingglass" : "plus.magnifyingglass")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(isZoomed ? brandAccent : Color.primary.opacity(0.84))
                                    .frame(width: 24, height: 24)
                                    .omniGlassCapsule(
                                        tint: isZoomed ? brandAccent.opacity(0.18) : nil,
                                        interactive: true,
                                        fallbackFillOpacity: 0.08
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("clipboard.preview.zoomToggle"))

                            let ocr = (entry.ocrText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            Button {
                                if !ocr.isEmpty {
                                    onCopyOCRText(ocr)
                                }
                            } label: {
                                Image(systemName: "text.viewfinder")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(ocr.isEmpty ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.88))
                                    .frame(width: 24, height: 24)
                                    .omniGlassCapsule(
                                        tint: ocr.isEmpty ? nil : brandAccent.opacity(0.16),
                                        interactive: !ocr.isEmpty,
                                        fallbackFillOpacity: 0.08
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(ocr.isEmpty)
                            .help(OmniL10n.tr("clipboard.preview.copyOCR"))
                        }

                        if entry.contentKind == .link,
                           let linkURL = URL(string: entry.plainTextRepresentation.trimmingCharacters(in: .whitespacesAndNewlines)),
                           let scheme = linkURL.scheme?.lowercased(),
                           scheme == "http" || scheme == "https" {
                            Button {
                                NSWorkspace.shared.open(linkURL)
                            } label: {
                                Image(systemName: "safari")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(brandAccent)
                                    .frame(width: 24, height: 24)
                                    .omniGlassCapsule(tint: brandAccent.opacity(0.14), interactive: true, fallbackFillOpacity: 0.08)
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("clipboard.preview.openURL"))
                        }

                        if entry.contentKind == .text || entry.contentKind == .link {
                            Button {
                                let resolved = (fullTextEntryID == entry.id && !fullText.isEmpty)
                                    ? fullText
                                    : entry.plainTextRepresentation
                                onCopyOCRText(resolved)
                            } label: {
                                Image(systemName: "doc.plaintext")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color.primary.opacity(0.84))
                                    .frame(width: 24, height: 24)
                                    .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("clipboard.preview.copyPlainText"))
                        }

                        if entry.contentKind == .text || entry.contentKind == .link || !(entry.ocrText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                onSaveAsSnippet(entry)
                            } label: {
                                Image(systemName: "text.badge.plus")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(brandAccent)
                                    .frame(width: 24, height: 24)
                                    .omniGlassCapsule(tint: brandAccent.opacity(0.14), interactive: true, fallbackFillOpacity: 0.08)
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("clipboard.preview.saveAsSnippet"))
                        }

                        if entry.contentKind == .image || entry.contentKind == .text || entry.contentKind == .link {
                            Button {
                                onPinToScreen(entry)
                            } label: {
                                Image(systemName: "rectangle.on.rectangle.angled")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(brandAccent)
                                    .frame(width: 24, height: 24)
                                    .omniGlassCapsule(tint: brandAccent.opacity(0.14), interactive: true, fallbackFillOpacity: 0.08)
                            }
                            .buttonStyle(.plain)
                            .help(OmniL10n.tr("clipboard.preview.pinToScreen"))
                        }

                        Button {
                            onShareViaAirDrop(entry)
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(brandAccent)
                                .frame(width: 24, height: 24)
                                .omniGlassCapsule(tint: brandAccent.opacity(0.14), interactive: true, fallbackFillOpacity: 0.08)
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("clipboard.preview.shareAirDrop"))

                        Button {
                            onTogglePin(entry)
                        } label: {
                            Image(systemName: entry.isPinned ? "pin.slash.fill" : "pin")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(entry.isPinned ? brandAccent : Color.primary.opacity(0.84))
                                .frame(width: 24, height: 24)
                                .omniGlassCapsule(
                                    tint: entry.isPinned ? brandAccent.opacity(0.18) : nil,
                                    interactive: true,
                                    fallbackFillOpacity: 0.08
                                )
                        }
                        .buttonStyle(.plain)
                        .help(pinHelpText(isPinned: entry.isPinned))

                        Button {
                            onEditEntry(entry)
                        } label: {
                            Image(systemName: "pencil.and.list.clipboard")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.84))
                                .frame(width: 24, height: 24)
                                .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                        }
                        .buttonStyle(.plain)
                        .help(OmniL10n.tr("clipboard.preview.editItem"))

                        Button {
                            onDeleteEntry(entry)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.primary.opacity(0.84))
                                .frame(width: 24, height: 24)
                                .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                        }
                        .buttonStyle(.plain)
                        .help(deleteHelpText())
                    }
                }
            } else if isStackSelected {
                Text(OmniL10n.tr("clipboard.stack.queueTitle"))
                    .font(.system(size: 11.5, weight: .semibold))
                Spacer()
                Button(action: onStopPasteStack) {
                    Image(systemName: "stop.circle")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.84))
                        .frame(width: 24, height: 24)
                        .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 26)
    }

    @ViewBuilder
    private func contentBody(for entry: OmniClipboardEntry) -> some View {
        if entry.contentKind == .image {
            VStack(alignment: .leading, spacing: 6) {
                imagePreviewBox(for: entry)

                if let qrText = detectedQRCodeText, !qrText.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Label(OmniL10n.tr("clipboard.preview.qrDetected"), systemImage: "qrcode.viewfinder")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            Button {
                                onCopyOCRText(qrText)
                            } label: {
                                Text(OmniL10n.tr("clipboard.preview.copyQR"))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(brandAccent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(brandAccent.opacity(0.12))
                                    .clipShape(Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            if let qrURL = URL(string: qrText.trimmingCharacters(in: .whitespacesAndNewlines)),
                               let scheme = qrURL.scheme?.lowercased(),
                               scheme == "http" || scheme == "https" {
                                Button {
                                    NSWorkspace.shared.open(qrURL)
                                } label: {
                                    Text(OmniL10n.tr("clipboard.preview.openURL"))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(brandAccent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(brandAccent.opacity(0.12))
                                        .clipShape(Capsule())
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text(qrText)
                            .font(.system(size: 11).monospaced())
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .lineLimit(3)
                    }
                    .padding(8)
                    .background(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                let ocr = (entry.ocrText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                HStack(spacing: 6) {
                    Text(OmniL10n.tr("clipboard.preview.ocrSectionTitle"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button {
                        onRerunOCR(entry.id)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9, weight: .semibold))
                            Text(OmniL10n.tr("clipboard.preview.rerunOCR"))
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(Color.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    if !ocr.isEmpty {
                        Button {
                            onCopyOCRText(ocr)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(OmniL10n.tr("clipboard.preview.copyOCR"))
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundStyle(brandAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(brandAccent.opacity(0.12))
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !ocr.isEmpty {
                    OmniClipboardLargeTextView(
                        text: .constant(ocr),
                        isEditable: false,
                        font: .systemFont(ofSize: 11),
                        contentInset: NSSize(width: 4, height: 4)
                    )
                    .frame(minHeight: 56, maxHeight: 110)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
                    )
                    .id("ocr-preview-\(entry.id)")
                } else {
                    Text(OmniL10n.tr("clipboard.preview.ocrEmptyHint"))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
        } else if entry.contentKind == .file && !entry.filePaths.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(entry.filePaths, id: \.self) { path in
                        HStack(spacing: 6) {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(brandAccent)
                            Text(path)
                                .font(.system(size: 11).monospaced())
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .omniSoftScrollEdge(.vertical)
            .id("file-preview-\(entry.id)")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let rgba = entry.hexColor {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.alpha))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.8)
                        )

                    let hexStr = OmniColorFormatConverter.hexString(from: rgba)
                    let rgbStr = OmniColorFormatConverter.rgbString(from: rgba)
                    let hslStr = OmniColorFormatConverter.hslString(from: rgba)
                    HStack(spacing: 5) {
                        colorFormatCopyChip(label: hexStr, value: hexStr)
                        colorFormatCopyChip(label: rgbStr, value: rgbStr)
                        colorFormatCopyChip(label: hslStr, value: hslStr)
                    }
                }

                let cachedText = OmniClipboardPreviewCache.cachedFullText(for: entry.id)
                let resolvedFullText = (fullTextEntryID == entry.id && !fullText.isEmpty) ? fullText : entry.plainTextRepresentation
                let bodyText = cachedText ?? resolvedFullText
                OmniClipboardLargeTextView(
                    text: .constant(bodyText),
                    isEditable: false,
                    font: .systemFont(ofSize: 12)
                )
                .id(bodyText.count >= 1000 ? "large-preview-\(entry.id)" : "text-preview-\(entry.id)")

                if isAppleIntelligenceAvailable {
                    appleIntelligenceTextTools(for: entry)
                }
            }
        }
    }

    @ViewBuilder
    private func appleIntelligenceTextTools(for entry: OmniClipboardEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Label(OmniL10n.tr("clipboard.ai.badge"), systemImage: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(brandAccent)

                Spacer(minLength: 4)

                aiPillButton(titleKey: "clipboard.ai.summarize") {
                    runAITransform(entry: entry, mode: .summarize)
                }
                aiPillButton(titleKey: "clipboard.ai.translate") {
                    runAITransform(entry: entry, mode: .translateBilingual)
                }
                aiPillButton(titleKey: "clipboard.ai.cleanFormat") {
                    runAITransform(entry: entry, mode: .cleanFormat)
                }
            }

            HStack(spacing: 5) {
                Spacer(minLength: 0)
                aiPillButton(titleKey: "clipboard.ai.redact") {
                    runAITransform(entry: entry, mode: .redactSecrets)
                }
                aiPillButton(titleKey: "clipboard.ai.tags") {
                    runAIExtractTags(entry: entry)
                }
                aiPillButton(titleKey: "clipboard.ai.smartSnippet") {
                    runAISmartSnippet(entry: entry)
                }
            }

            if !aiExtractedTags.isEmpty {
                HStack(spacing: 5) {
                    Text(OmniL10n.tr("clipboard.ai.tagsTitle"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(aiExtractedTags, id: \.self) { tag in
                                Button {
                                    onSearchByTag(tag)
                                } label: {
                                    Text("#\(tag)")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(brandAccent)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(brandAccent.opacity(0.11))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            if isRunningAIAction {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(OmniL10n.tr("clipboard.ai.running"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            } else if let aiResultText, !aiResultText.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(OmniL10n.tr("clipboard.ai.resultTitle"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(brandAccent)
                        Spacer()
                        Button(OmniL10n.tr("clipboard.ai.copyResult")) {
                            onCopyOCRText(aiResultText)
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .buttonStyle(.plain)
                        .foregroundStyle(brandAccent)

                        Button {
                            self.aiResultText = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Text(aiResultText)
                        .font(.system(size: 11))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(brandAccent.opacity(colorScheme == .dark ? 0.14 : 0.08))
                )
            } else if let aiErrorText, !aiErrorText.isEmpty {
                Text(aiErrorText)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func aiPillButton(titleKey: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(OmniL10n.tr(titleKey))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(brandAccent)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(brandAccent.opacity(0.12))
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isRunningAIAction)
    }

    private func runAITransform(entry: OmniClipboardEntry, mode: OmniAIClipboardTransformMode) {
        guard !isRunningAIAction else { return }
        isRunningAIAction = true
        aiErrorText = nil
        let targetID = entry.id
        Task { @MainActor in
            let res = await onTransformWithAI(entry, mode)
            guard selectedEntry?.id == targetID else { return }
            isRunningAIAction = false
            switch res {
            case .success(let output):
                aiResultText = output
            case .failure(let error):
                switch error {
                case .generationFailed(let detail):
                    aiErrorText = OmniL10n.trFormat(error.localizedDiagnosticKey, detail)
                case .contextTooLong, .guardrailBlocked, .modelBusy, .timedOut, .unavailable, .emptyInput:
                    aiErrorText = OmniL10n.tr(error.localizedDiagnosticKey)
                }
            }
        }
    }

    private func runAIExtractTags(entry: OmniClipboardEntry) {
        guard !isRunningAIAction else { return }
        isRunningAIAction = true
        aiErrorText = nil
        let targetID = entry.id
        Task { @MainActor in
            let res = await onExtractTagsWithAI(entry)
            guard selectedEntry?.id == targetID else { return }
            isRunningAIAction = false
            switch res {
            case .success(let tags):
                aiExtractedTags = tags
            case .failure(let error):
                switch error {
                case .generationFailed(let detail):
                    aiErrorText = OmniL10n.trFormat(error.localizedDiagnosticKey, detail)
                case .contextTooLong, .guardrailBlocked, .modelBusy, .timedOut, .unavailable, .emptyInput:
                    aiErrorText = OmniL10n.tr(error.localizedDiagnosticKey)
                }
            }
        }
    }

    private func runAISmartSnippet(entry: OmniClipboardEntry) {
        guard !isRunningAIAction else { return }
        isRunningAIAction = true
        aiErrorText = nil
        let targetID = entry.id
        Task { @MainActor in
            let suggestion = await onSmartSaveSnippetWithAI(entry)
            guard selectedEntry?.id == targetID else { return }
            isRunningAIAction = false
            if let suggestion {
                aiResultText = "\(suggestion.title) (\(suggestion.keyword))"
            } else {
                onSaveAsSnippet(entry)
            }
        }
    }

    @ViewBuilder
    private func imagePreviewBox(for entry: OmniClipboardEntry) -> some View {
        let resolvedImage: NSImage? = {
            if let syncHit = OmniClipboardPreviewCache.cachedPreviewImage(for: entry.id) {
                return syncHit
            }
            if case let .loaded(loadedID, img) = imageState, loadedID == entry.id {
                return img
            }
            return nil
        }()

        let isUnavailable: Bool = {
            if case let .unavailable(badID) = imageState, badID == entry.id {
                return true
            }
            return false
        }()

        if let img = resolvedImage {
            if isZoomed {
                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: img)
                        .frame(width: max(img.size.width, 1), height: max(img.size.height, 1))
                }
                .omniSoftScrollEdge(.vertical)
                .frame(maxWidth: .infinity, maxHeight: 320)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(brandAccent.opacity(0.35), lineWidth: 1)
                )
                .onTapGesture(count: 2) {
                    isZoomed = false
                }
            } else {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        isZoomed = true
                    }
            }
        } else if isUnavailable {
            VStack(spacing: 6) {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(.secondary)
                Text(OmniL10n.tr("clipboard.preview.imageUnavailable"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                ProgressView()
                    .controlSize(.small)
            }
            .frame(height: 150)
        }
    }

    private func metadataFooter(for entry: OmniClipboardEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let appName = entry.sourceAppName, !appName.isEmpty {
                HStack(spacing: 5) {
                    Text(OmniL10n.tr("clipboard.preview.metaApp"))
                        .foregroundStyle(.secondary)
                    if let bundleID = entry.sourceAppBundleID,
                       let icon = OmniClipboardAppIconResolver.icon(forBundleID: bundleID) {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 12, height: 12)
                    }
                    Text(appName)
                }
            }

            if entry.contentKind == .image {
                if let w = entry.imagePixelWidth, let h = entry.imagePixelHeight {
                    HStack(spacing: 5) {
                        Text(OmniL10n.tr("clipboard.preview.metaDimensions"))
                            .foregroundStyle(.secondary)
                        Text("\(w) × \(h) px")
                            .monospacedDigit()
                    }
                }
                if entry.payloadByteCount > 0 {
                    HStack(spacing: 5) {
                        Text(OmniL10n.tr("clipboard.preview.metaSize"))
                            .foregroundStyle(.secondary)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(entry.payloadByteCount), countStyle: .file))
                            .monospacedDigit()
                    }
                }
            }

            HStack(spacing: 5) {
                Text(OmniL10n.tr("clipboard.preview.metaFirstCopied"))
                    .foregroundStyle(.secondary)
                Text(Self.dateTimeFormatter.string(from: entry.firstCapturedAt))
                    .monospacedDigit()
            }

            HStack(spacing: 5) {
                Text(OmniL10n.tr("clipboard.preview.metaLastCopied"))
                    .foregroundStyle(.secondary)
                Text(Self.dateTimeFormatter.string(from: entry.capturedAt))
                    .monospacedDigit()
            }

            HStack(spacing: 5) {
                Text(OmniL10n.tr("clipboard.preview.metaCopies"))
                    .foregroundStyle(.secondary)
                Text("\(entry.copyCount)")
                    .monospacedDigit()
            }
        }
        .font(.system(size: 10.5))
    }

    private func pinHelpText(isPinned: Bool) -> String {
        let base = OmniL10n.tr(isPinned ? "console.clipboard.unpin" : "console.clipboard.pin")
        guard let pinShortcutLabel else { return base }
        return "\(base) (\(pinShortcutLabel))"
    }

    private func deleteHelpText() -> String {
        let base = OmniL10n.tr("console.clipboard.delete")
        guard let deleteShortcutLabel else { return base }
        return "\(base) (\(deleteShortcutLabel))"
    }

    private func colorFormatCopyChip(label: String, value: String) -> some View {
        Button {
            onCopyOCRText(value)
        } label: {
            Text(label)
                .font(.system(size: 10, weight: .medium).monospaced())
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(brandAccent)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(brandAccent.opacity(0.11))
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func scheduleQRCodeDetection(for entryID: UUID, image: NSImage) {
        #if canImport(CoreImage)
        guard let tiffData = image.tiffRepresentation, !tiffData.isEmpty else { return }
        qrScanTask?.cancel()
        qrScanTask = Task { @MainActor in
            let detected = await Task.detached(priority: .utility) { () -> String? in
                guard let ciImage = CIImage(data: tiffData) else { return nil }
                let context = CIContext()
                guard let detector = CIDetector(
                    ofType: CIDetectorTypeQRCode,
                    context: context,
                    options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
                ) else {
                    return nil
                }
                let features = detector.features(in: ciImage)
                for case let qr as CIQRCodeFeature in features {
                    if let message = qr.messageString?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !message.isEmpty {
                        return message
                    }
                }
                return nil
            }.value
            guard !Task.isCancelled, selectedEntry?.id == entryID else { return }
            detectedQRCodeText = detected
        }
        #endif
    }

    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .medium
        return f
    }()
}

@MainActor
public enum OmniClipboardAppIconResolver {
    private static var cache: [String: NSImage] = [:]

    public static func icon(forBundleID bundleID: String) -> NSImage? {
        if let hit = cache[bundleID] { return hit }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        if cache.count > 64 { cache.removeAll(keepingCapacity: true) }
        cache[bundleID] = icon
        return icon
    }
}
#endif
