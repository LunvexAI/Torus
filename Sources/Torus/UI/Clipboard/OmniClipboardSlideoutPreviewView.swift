import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import ImageIO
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

    public let onCopyOCRText: @MainActor (String) -> Void
    public let onRequestOCR: @MainActor (UUID) -> Void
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

    @State private var imageState: ImagePreviewState = .idle
    @State private var fullText: String = ""
    @State private var fullTextEntryID: UUID? = nil
    @State private var isZoomed: Bool = false
    @State private var loadTask: Task<Void, Never>? = nil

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
        onCopyOCRText: @escaping @MainActor (String) -> Void,
        onRequestOCR: @escaping @MainActor (UUID) -> Void = { _ in },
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
        self.onCopyOCRText = onCopyOCRText
        self.onRequestOCR = onRequestOCR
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
        }
        .onChange(of: selectedEntry?.id) { _, _ in
            syncAndLoadContent(for: selectedEntry)
        }
    }

    private func syncAndLoadContent(for entry: OmniClipboardEntry?) {
        loadTask?.cancel()
        loadTask = nil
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

                if let ocr = entry.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
                    Text(OmniL10n.tr("clipboard.preview.ocrSectionTitle"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ScrollView {
                        Text(ocr)
                            .font(.system(size: 11))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .id("ocr-preview-\(entry.id)")
                    .frame(maxHeight: 90)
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
                        .frame(height: 56)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.8)
                        )
                }

                let cachedText = OmniClipboardPreviewCache.cachedFullText(for: entry.id)
                let resolvedFullText = (fullTextEntryID == entry.id && !fullText.isEmpty) ? fullText : entry.plainTextRepresentation
                let bodyText = cachedText ?? resolvedFullText
                if bodyText.count >= 1000 {
                    OmniClipboardLargeTextView(
                        text: .constant(bodyText),
                        isEditable: false,
                        font: .systemFont(ofSize: 12)
                    )
                    .id("large-preview-\(entry.id)")
                } else {
                    ScrollView {
                        Text(bodyText)
                            .font(.system(size: 12))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .omniSoftScrollEdge(.vertical)
                    .id("text-preview-\(entry.id)")
                }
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
