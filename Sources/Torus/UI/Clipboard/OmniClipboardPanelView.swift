import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 独立可缩放多栏剪贴板浮窗主视图：支持实时搜索高亮、侧滑预览、条目编辑、顺序粘贴栈与全键盘工作流
@MainActor
public struct OmniClipboardPanelView: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var isSearchFocused: Bool
    @Namespace private var categoryGlassNamespace

    @State private var hostWindow: NSWindow? = nil
    @State private var eventMonitor: Any? = nil
    @State private var searchQuery: String = ""
    @State private var debouncedQuery: String = ""
    @State private var searchDebounceTask: Task<Void, Never>? = nil
    @State private var selectedCategory: OmniClipboardCategoryFilter = .all
    @State private var activeModifiers: OmniClipboardModifierMask = []
    @State private var isKeyboardNavigating: Bool = false
    @State private var lastKeyboardNavMouseLocation: CGPoint? = nil
    @State private var hoveredEntryID: UUID? = nil
    @State private var isHoveringPasteStack: Bool = false
    @State private var pasteStackSelected: Bool = false
    @State private var copiedFeedbackEntryID: UUID? = nil
    @State private var copiedFeedbackTask: Task<Void, Never>? = nil

    @State private var autoPreviewTask: Task<Void, Never>? = nil
    @State private var autoCollapseTask: Task<Void, Never>? = nil
    @State private var autoPreviewSuppressed: Bool = false
    @State private var isPreviewManuallyPinned: Bool = false

    private struct SnippetSheetTarget: Identifiable {
        let id = UUID()
        let existing: OmniClipboardSnippet?
    }

    @State private var pendingClearKind: PendingClearKind? = nil
    @State private var dontAskClearAgain: Bool = false
    @State private var snippetSheetTarget: SnippetSheetTarget? = nil
    @State private var dragStartPreviewWidth: CGFloat? = nil
    @State private var activeWorkspaceMode: ClipboardWorkspaceMode = .history
    @State private var isShelfDropTargeted: Bool = false

    private enum ClipboardWorkspaceMode: String, CaseIterable, Identifiable {
        case history
        case shelf
        var id: String { rawValue }
    }

    private enum PendingClearKind: Identifiable {
        case unpinned
        case all
        var id: Int { self == .unpinned ? 0 : 1 }
    }

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    private var scene: OmniSceneState { viewModel.scene }
    private var prefs: OmniClipboardPreferences { scene.clipboardPreferences }
    private var brandAccent: Color {
        OmniDesign.accent(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }
    private var brandContrast: Color {
        OmniDesign.accentContrast(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }

    private var searchHits: [OmniClipboardSearchHit] {
        OmniClipboardSearchEngine.search(
            viewModel.clipboardEntries,
            query: debouncedQuery,
            mode: prefs.searchMode,
            category: selectedCategory,
            showSpecialSymbols: prefs.showSpecialSymbols
        )
    }

    private var entriesByID: [UUID: OmniClipboardEntry] {
        Dictionary(uniqueKeysWithValues: viewModel.clipboardEntries.map { ($0.id, $0) })
    }

    private var selectedEntry: OmniClipboardEntry? {
        guard !pasteStackSelected else { return nil }
        if let selID = viewModel.clipboardSelectedID,
           let matched = searchHits.first(where: { $0.entry.id == selID })?.entry {
            return matched
        }
        return searchHits.first?.entry
    }

    private var shouldShowSearchBar: Bool {
        guard prefs.showSearchField else { return false }
        switch prefs.searchVisibility {
        case .always: return true
        case .duringSearch: return !searchQuery.isEmpty
        case .hidden: return false
        }
    }

    private var showsClearAllAction: Bool {
        !activeModifiers.isEmpty && (activeModifiers.contains(.shift) || activeModifiers == .option)
            && !(prefs.pasteByDefault && activeModifiers == .option)
    }

    public var body: some View {
        let hits = searchHits
        let pinnedHits = hits.filter { $0.entry.isPinned }
        let unpinnedHits = hits.filter { !$0.entry.isPinned }
        let orderedVisibleHits = prefs.pinsPosition == .top ? (pinnedHits + unpinnedHits) : (unpinnedHits + pinnedHits)
        let selectedItem = selectedEntry
        let slideoutLeftToRight = (viewModel.clipboardSlideoutPlacement == .right)
        let usesSmokedDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: scene.panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )

        HStack(spacing: 0) {
            if viewModel.clipboardSlideoutExpanded && !slideoutLeftToRight {
                slideoutPreviewColumn(orderedVisibleHits: orderedVisibleHits, selectedItem: selectedItem)
                slideoutResizeDivider(leftToRight: false)
            }

            mainListColumn(
                pinnedHits: pinnedHits,
                unpinnedHits: unpinnedHits,
                orderedVisibleHits: orderedVisibleHits,
                selectedItem: selectedItem
            )
            .frame(width: viewModel.clipboardSlideoutExpanded ? viewModel.clipboardMainColumnWidth : nil)
            .frame(maxWidth: viewModel.clipboardSlideoutExpanded ? nil : .infinity, maxHeight: .infinity)

            if viewModel.clipboardSlideoutExpanded && slideoutLeftToRight {
                slideoutResizeDivider(leftToRight: true)
                slideoutPreviewColumn(orderedVisibleHits: orderedVisibleHits, selectedItem: selectedItem)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(OmniWindowGlass(cornerRadius: OmniDesign.panelCornerRadius))
        .background {
            ZStack {
                OmniClipboardPanelWindowAccessor(window: $hostWindow)
                    .frame(width: 0, height: 0)
                OmniPanelBackdrop(
                    cornerRadius: OmniDesign.panelCornerRadius,
                    theme: scene.accentTheme,
                    visualTheme: scene.visualTheme,
                    backdropStyle: scene.panelBackdropStyle,
                    glassIntensity: scene.liquidGlassIntensity
                )
            }
        }
        .omniSolidBackdropClip(
            cornerRadius: OmniDesign.panelCornerRadius,
            enabled: scene.panelBackdropStyle == .solid || reduceTransparency
        )
        .omniPanelRim(cornerRadius: OmniDesign.panelCornerRadius, backdropStyle: scene.panelBackdropStyle)
        .environment(\.omniVisualTheme, scene.visualTheme)
        .environment(\.omniLiquidGlassIntensity, scene.liquidGlassIntensity)
        .environment(\.omniPanelBackdropStyle, scene.panelBackdropStyle)
        .preferredColorScheme(usesSmokedDarkGlass ? .dark : nil)
        .tint(brandAccent)
        .onAppear {
            installEventMonitorIfNeeded()
            viewModel.onClipboardPointerMoved = { windowPoint, screenPoint in
                handlePanelPointerMoved(windowPoint: windowPoint, screenPoint: screenPoint)
            }
            isKeyboardNavigating = false
            lastKeyboardNavMouseLocation = nil
            hoveredEntryID = nil
            isHoveringPasteStack = false
            autoPreviewSuppressed = false
            isPreviewManuallyPinned = false
            cancelAutoPreview()
            cancelAutoCollapse()
            resetSelectionToDefault(in: orderedVisibleHits)
            focusSearchInputSoon()
        }
        .onDisappear {
            removeEventMonitor()
            cancelAutoPreview()
            cancelAutoCollapse()
            searchDebounceTask?.cancel()
        }
        .onChange(of: viewModel.isClipboardPanelVisible) { _, isVisible in
            if isVisible {
                viewModel.onClipboardPointerMoved = { windowPoint, screenPoint in
                    handlePanelPointerMoved(windowPoint: windowPoint, screenPoint: screenPoint)
                }
                isKeyboardNavigating = false
                lastKeyboardNavMouseLocation = nil
                hoveredEntryID = nil
                isHoveringPasteStack = false
                autoPreviewSuppressed = false
                isPreviewManuallyPinned = false
                pasteStackSelected = false
                cancelAutoPreview()
                cancelAutoCollapse()
                resetSelectionToDefault(in: orderedVisibleHits)
                focusSearchInputSoon()
            } else {
                hoveredEntryID = nil
                isHoveringPasteStack = false
                isPreviewManuallyPinned = false
                autoPreviewSuppressed = false
                activeModifiers = []
                cancelAutoPreview()
                cancelAutoCollapse()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            guard let win = note.object as? NSWindow, win === hostWindow else { return }
            isKeyboardNavigating = false
            lastKeyboardNavMouseLocation = nil
            hoveredEntryID = nil
            isHoveringPasteStack = false
            if viewModel.clipboardSelectedID == nil {
                pasteStackSelected = false
                resetSelectionToDefault(in: orderedVisibleHits)
            }
            focusSearchInputSoon()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            guard let win = note.object as? NSWindow, win === hostWindow else { return }
            activeModifiers = []
            cancelAutoPreview()
            cancelAutoCollapse()
        }
        .onChange(of: searchQuery) { _, newValue in
            searchDebounceTask?.cancel()
            if newValue.isEmpty {
                debouncedQuery = ""
                let nextHits = OmniClipboardSearchEngine.search(
                    viewModel.clipboardEntries,
                    query: "",
                    mode: prefs.searchMode,
                    category: selectedCategory,
                    showSpecialSymbols: prefs.showSpecialSymbols
                )
                resetSelectionToDefault(in: nextHits, preferFirstUnpinned: false)
                return
            }
            searchDebounceTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 140_000_000)
                guard !Task.isCancelled else { return }
                debouncedQuery = newValue
                let nextHits = searchHits
                if let first = nextHits.first {
                    setSingleSelection(first.entry.id)
                } else {
                    setSingleSelection(nil)
                }
            }
        }
        .onChange(of: selectedCategory) { _, _ in
            if let first = searchHits.first {
                setSingleSelection(first.entry.id)
            } else {
                setSingleSelection(nil)
            }
        }
        .onChange(of: viewModel.clipboardEditingEntry) { _, editing in
            viewModel.onSetClipboardPanelSuppressAutoClose(editing != nil || snippetSheetTarget != nil || pendingClearKind != nil)
            if editing == nil {
                focusSearchInputSoon()
            }
        }
        .onChange(of: snippetSheetTarget?.id) { _, targetID in
            viewModel.onSetClipboardPanelSuppressAutoClose(targetID != nil || viewModel.clipboardEditingEntry != nil || pendingClearKind != nil)
            if targetID == nil {
                focusSearchInputSoon()
            }
        }
        .sheet(item: $snippetSheetTarget) { target in
            OmniClipboardSnippetEditorView(
                existing: target.existing,
                brandAccent: brandAccent,
                onSave: { title, keyword, content in
                    viewModel.onSaveClipboardSnippet(target.existing?.id, title, keyword, content)
                    snippetSheetTarget = nil
                },
                onCancel: {
                    snippetSheetTarget = nil
                }
            )
        }
        .sheet(item: $viewModel.clipboardEditingEntry) { entry in
            OmniClipboardItemEditorView(
                entry: entry,
                initialBodyText: viewModel.onLoadClipboardFullText(entry),
                availablePinKeys: availablePinKeysForEditor(),
                brandAccent: brandAccent,
                onSave: { customTitle, pinKey, updatedPlain in
                    viewModel.onEditClipboardEntry(entry.id, customTitle, pinKey, updatedPlain)
                    viewModel.clipboardEditingEntry = nil
                },
                onCancel: {
                    viewModel.clipboardEditingEntry = nil
                }
            )
        }
        .alert(
            pendingClearKind == .all
                ? OmniL10n.tr("clipboard.panel.clearAllConfirm.title")
                : OmniL10n.tr("clipboard.panel.clearUnpinnedConfirm.title"),
            isPresented: Binding(
                get: { pendingClearKind != nil },
                set: { shown in
                    if !shown {
                        pendingClearKind = nil
                        viewModel.onSetClipboardPanelSuppressAutoClose(viewModel.clipboardEditingEntry != nil)
                    }
                }
            )
        ) {
            Button(OmniL10n.tr("clipboard.panel.clearAllConfirm.cancel"), role: .cancel) {
                pendingClearKind = nil
            }
            Button(
                pendingClearKind == .all
                    ? OmniL10n.tr("clipboard.panel.clearAllConfirm.confirm")
                    : OmniL10n.tr("clipboard.panel.clearUnpinnedConfirm.confirm"),
                role: .destructive
            ) {
                let isAll = (pendingClearKind == .all)
                pendingClearKind = nil
                searchQuery = ""
                debouncedQuery = ""
                viewModel.onClearClipboardEntries(!isAll)
            }
            Button(OmniL10n.tr("clipboard.panel.clearConfirmDontAsk")) {
                var next = prefs
                next.suppressClearAlert = true
                viewModel.onUpdateClipboardPreferences(next)
                let isAll = (pendingClearKind == .all)
                pendingClearKind = nil
                searchQuery = ""
                debouncedQuery = ""
                viewModel.onClearClipboardEntries(!isAll)
            }
        } message: {
            Text(
                pendingClearKind == .all
                    ? OmniL10n.tr("clipboard.panel.clearAllConfirm.message")
                    : OmniL10n.tr("clipboard.panel.clearUnpinnedConfirm.message")
            )
        }
    }

    // MARK: - 主列表列

    private func mainListColumn(
        pinnedHits: [OmniClipboardSearchHit],
        unpinnedHits: [OmniClipboardSearchHit],
        orderedVisibleHits: [OmniClipboardSearchHit],
        selectedItem: OmniClipboardEntry?
    ) -> some View {
        VStack(spacing: 0) {
            headerSection(selectedItem: selectedItem)

            workspaceModeSwitcherBar
                .padding(.horizontal, 10)
                .padding(.bottom, 6)

            if activeWorkspaceMode == .shelf {
                OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)
                fileShelfWorkspaceView
            } else {
                if viewModel.isClipboardPaused {
                    pausedStatusBanner
                }

                categoryFilterBar
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)

                OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)

                if let stack = viewModel.clipboardPasteStack, !stack.entryIDs.isEmpty {
                    OmniClipboardPasteStackView(
                        snapshot: stack,
                        entriesByID: entriesByID,
                        isSelected: pasteStackSelected,
                        brandAccent: brandAccent,
                        onSelectStack: {
                            pasteStackSelected = true
                            viewModel.clipboardSelectedIDs = []
                            viewModel.clipboardSelectedID = nil
                        },
                        onStopStack: {
                            pasteStackSelected = false
                            viewModel.onStopClipboardPasteStack()
                        }
                    )
                    .background {
                        ZStack {
                            Color.white.opacity(0.001)
                            OmniClipboardRowBoundsAnchor(
                                target: .pasteStack,
                                registry: viewModel.clipboardRowHoverRegistry
                            )
                        }
                    }
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering && !isKeyboardNavigating {
                            cancelAutoCollapse()
                            hoveredEntryID = nil
                            isHoveringPasteStack = true
                            pasteStackSelected = true
                            viewModel.clipboardSelectedIDs = []
                            viewModel.clipboardSelectedID = nil
                            scheduleHoverPreviewIfNeeded()
                        } else if !hovering && isHoveringPasteStack {
                            isHoveringPasteStack = false
                            scheduleAutoCollapseIfNeeded()
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                }

                if selectedCategory == .snippets {
                    snippetsScrollSection
                } else {
                    if prefs.pinsPosition == .top && !pinnedHits.isEmpty {
                        pinnedSection(pinnedHits: pinnedHits, unpinnedEmpty: unpinnedHits.isEmpty, atTop: true)
                    }

                    historyScrollList(
                        unpinnedHits: unpinnedHits,
                        orderedVisibleHits: orderedVisibleHits,
                        emptyAll: viewModel.clipboardEntries.isEmpty
                    )

                    if prefs.pinsPosition == .bottom && !pinnedHits.isEmpty {
                        pinnedSection(pinnedHits: pinnedHits, unpinnedEmpty: unpinnedHits.isEmpty, atTop: false)
                    }
                }

                if prefs.showFooterBar {
                    OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)
                    footerActionBar
                }
            }
        }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isShelfDropTargeted) { providers in
            var matched = false
            for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                matched = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    guard let data = item as? Data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else {
                        return
                    }
                    Task { @MainActor in
                        viewModel.onAddFilesToShelf([url])
                        activeWorkspaceMode = .shelf
                    }
                }
            }
            return matched
        }
    }

    @ViewBuilder
    private var workspaceModeSwitcherBar: some View {
        HStack(spacing: 6) {
            ForEach(ClipboardWorkspaceMode.allCases) { mode in
                let isSelected = (activeWorkspaceMode == mode)
                let countBadge = mode == .shelf ? viewModel.fileShelfItems.count : viewModel.clipboardEntries.count
                Button {
                    activeWorkspaceMode = mode
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode == .history ? "doc.on.clipboard" : "tray.and.arrow.down.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(OmniL10n.tr(mode == .history ? "clipboard.workspace.history" : "clipboard.workspace.shelf"))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        if countBadge > 0 {
                            Text("\(countBadge)")
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(isSelected ? brandAccent : .secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(isSelected ? brandAccent.opacity(0.14) : Color.primary.opacity(0.05), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(isSelected ? brandAccent.opacity(0.35) : Color.clear, lineWidth: 0.7)
                    )
                    .foregroundStyle(isSelected ? brandAccent : .secondary)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var fileShelfWorkspaceView: some View {
        let shelfItems = viewModel.fileShelfItems
        VStack(spacing: 8) {
            if shelfItems.isEmpty {
                Spacer(minLength: 16)
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(isShelfDropTargeted ? brandAccent : .secondary)
                    Text(OmniL10n.tr("clipboard.shelf.emptyTitle"))
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(OmniL10n.tr("clipboard.shelf.emptyHint"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 260)
                    Button {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = true
                        panel.allowsMultipleSelection = true
                        if panel.runModal() == .OK {
                            viewModel.onAddFilesToShelf(panel.urls)
                        }
                    } label: {
                        Label(OmniL10n.tr("clipboard.shelf.addFiles"), systemImage: "plus")
                            .font(.caption.weight(.semibold))
                    }
                    .controlSize(.small)
                    .omniGlassActionButton(prominent: true, tint: brandAccent)
                }
                Spacer(minLength: 16)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 6) {
                        ForEach(shelfItems) { item in
                            shelfItemRow(item)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.001))
                    .contentShape(Rectangle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            OmniChromeDivider(backdropStyle: scene.panelBackdropStyle)
            HStack(spacing: 8) {
                Button {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = true
                    panel.allowsMultipleSelection = true
                    if panel.runModal() == .OK {
                        viewModel.onAddFilesToShelf(panel.urls)
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .controlSize(.small)
                .help(OmniL10n.tr("clipboard.shelf.addFiles"))

                Button {
                    viewModel.onZipShelfItems()
                } label: {
                    Label("ZIP", systemImage: "doc.zipper")
                        .font(.caption2.weight(.semibold))
                }
                .controlSize(.small)
                .disabled(!shelfItems.contains(where: { $0.kind == .file }))

                Button {
                    viewModel.onShareShelfViaAirDrop()
                } label: {
                    Label("AirDrop", systemImage: "paperplane.fill")
                        .font(.caption2.weight(.semibold))
                }
                .controlSize(.small)
                .disabled(shelfItems.isEmpty)

                Spacer()

                if !shelfItems.isEmpty {
                    Button(OmniL10n.tr("clipboard.shelf.clearAll"), role: .destructive) {
                        viewModel.onClearShelf()
                    }
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func shelfItemRow(_ item: OmniFileShelfItem) -> some View {
        let rowContent = HStack(spacing: 8) {
            if let url = item.fileURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 22, height: 22)
            } else {
                Image(systemName: item.kind == .link ? "link" : "doc.text")
                    .font(.system(size: 13))
                    .foregroundStyle(brandAccent)
                    .frame(width: 22, height: 22)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                if let path = item.filePath {
                    Text(path)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 4)
            if item.isImageFile {
                Menu {
                    ForEach(OmniShelfImageConvertFormat.allCases) { fmt in
                        Button(fmt.rawValue.uppercased()) {
                            viewModel.onConvertShelfImage(item, fmt)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11))
                        .foregroundStyle(brandAccent)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(OmniL10n.tr("clipboard.shelf.convertImage"))
            }
            Button {
                viewModel.onRemoveShelfItem(item.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .omniHoverInteractive(cornerRadius: 8)

        if let fileURL = item.fileURL {
            rowContent.draggable(fileURL)
        } else {
            rowContent.draggable(item.textContent ?? item.title)
        }
    }

    // MARK: - 顶部标题与搜索

    @ViewBuilder
    private func headerSection(selectedItem: OmniClipboardEntry?) -> some View {
        VStack(spacing: 6) {
            if prefs.showTitleHeader || shouldShowSearchBar {
                HStack(spacing: 6) {
                    if prefs.showTitleHeader {
                        Text(OmniL10n.tr("clipboard.panel.headerBrandTitle"))
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if shouldShowSearchBar {
                        searchInputBox
                    } else {
                        Spacer(minLength: 4)
                    }

                    OmniGlassControlGroup(spacing: 5) {
                        HStack(spacing: 5) {
                            screenshotQuickButtons
                            searchModeMenuButton
                            pauseToggleButton
                            slideoutToggleButton
                        }
                    }
                }
            } else {
                // 搜索框隐藏时仍保留隐形聚焦域以承接键盘打字，并仅展示极简控制钮
                HStack(spacing: 6) {
                    TextField("", text: $searchQuery)
                        .focused($isSearchFocused)
                        .frame(width: 1, height: 1)
                        .opacity(0.001)
                    Spacer(minLength: 4)
                    OmniGlassControlGroup(spacing: 5) {
                        HStack(spacing: 5) {
                            screenshotQuickButtons
                            searchModeMenuButton
                            pauseToggleButton
                            slideoutToggleButton
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 7)
    }

    private var searchInputBox: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(OmniL10n.tr("clipboard.panel.searchPlaceholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($isSearchFocused)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.055))
        .overlay(
            Capsule()
                .strokeBorder(
                    isSearchFocused ? brandAccent.opacity(0.60) : Color.primary.opacity(0.08),
                    lineWidth: 0.9
                )
        )
        .clipShape(Capsule())
    }

    private var searchModeMenuButton: some View {
        Menu {
            ForEach(OmniClipboardSearchMode.allCases) { mode in
                Button {
                    var next = prefs
                    next.searchMode = mode
                    viewModel.onUpdateClipboardPreferences(next)
                } label: {
                    HStack {
                        Text(OmniL10n.tr("clipboard.searchMode." + mode.rawValue))
                        if prefs.searchMode == mode {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(brandAccent)
                Text(OmniL10n.tr("clipboard.searchMode.short." + prefs.searchMode.rawValue))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .omniGlassCapsule(
                tint: brandAccent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                interactive: true,
                fallbackFillOpacity: 0.10
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(OmniL10n.tr("clipboard.panel.searchModeTooltip"))
    }

    private var screenshotQuickButtons: some View {
        HStack(spacing: 4) {
            Button {
                viewModel.onCaptureRegionToPin()
            } label: {
                Image(systemName: "viewfinder.rectangular")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .frame(width: 26, height: 28)
                    .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
            }
            .buttonStyle(.plain)
            .help(OmniL10n.tr("clipboard.panel.captureToPin"))

            Button {
                viewModel.onCaptureRegionToOCR()
            } label: {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .frame(width: 26, height: 28)
                    .omniGlassCapsule(interactive: true, fallbackFillOpacity: 0.08)
            }
            .buttonStyle(.plain)
            .help(OmniL10n.tr("clipboard.panel.captureToOCR"))
        }
    }

    private var pauseToggleButton: some View {
        Button {
            let flags = OmniClipboardModifierMask(nsFlags: NSEvent.modifierFlags)
            if flags.contains(.option) && flags.contains(.shift) {
                viewModel.onToggleClipboardIgnoreNextOnly()
            } else {
                viewModel.onToggleClipboardPaused()
            }
        } label: {
            Image(systemName: viewModel.isClipboardPaused ? "play.circle.fill" : "pause.circle")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(viewModel.isClipboardPaused ? Color.orange : Color.primary.opacity(0.84))
                .frame(width: 28, height: 28)
                .omniGlassCapsule(
                    tint: viewModel.isClipboardPaused ? Color.orange.opacity(0.22) : nil,
                    interactive: true,
                    fallbackFillOpacity: 0.08
                )
        }
        .buttonStyle(.plain)
        .help(OmniL10n.tr(viewModel.isClipboardPaused ? "clipboard.panel.resumeCapture" : "clipboard.panel.pauseCapture"))
    }

    private var slideoutToggleButton: some View {
        let iconName = viewModel.clipboardSlideoutPlacement == .right ? "sidebar.right" : "sidebar.left"
        return Button {
            toggleSlideoutManually()
        } label: {
            Image(systemName: iconName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(viewModel.clipboardSlideoutExpanded ? brandAccent : Color.primary.opacity(0.84))
                .frame(width: 28, height: 28)
                .omniGlassCapsule(
                    tint: viewModel.clipboardSlideoutExpanded ? brandAccent.opacity(0.18) : nil,
                    interactive: true,
                    fallbackFillOpacity: 0.08
                )
        }
        .buttonStyle(.plain)
        .help(
            OmniL10n.tr(viewModel.clipboardSlideoutExpanded ? "clipboard.preview.closeHelp" : "clipboard.preview.openHelp")
                + (prefs.togglePreviewShortcut.map { " (\($0.displayString))" } ?? "")
        )
    }

    private var pausedStatusBanner: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.orange)
                .frame(width: 6, height: 6)
            Text(
                OmniL10n.tr(
                    viewModel.clipboardIgnoresOnlyNextEvent
                        ? "clipboard.panel.ignoreNextBanner"
                        : "clipboard.panel.pausedBanner"
                )
            )
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Color.orange)
            Spacer(minLength: 4)
            Button {
                viewModel.onToggleClipboardPaused()
            } label: {
                Text(OmniL10n.tr("clipboard.panel.resumeNow"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(brandAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.orange.opacity(0.11))
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(OmniClipboardCategoryFilter.allCases) { category in
                    let isSelected = (selectedCategory == category)
                    Button {
                        selectedCategory = category
                    } label: {
                        Text(OmniL10n.tr("clipboard.category." + category.rawValue))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(brandAccent)
                                        .matchedGeometryEffect(id: "clipboardCategoryActive", in: categoryGlassNamespace)
                                } else {
                                    Capsule()
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                }
                            }
                            .foregroundStyle(isSelected ? brandContrast : Color.primary.opacity(0.78))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(.smooth(duration: 0.22), value: selectedCategory)
            .padding(.vertical, 2)
        }
    }

    // MARK: - 置顶与常规列表区

    @ViewBuilder
    private func pinnedSection(pinnedHits: [OmniClipboardSearchHit], unpinnedEmpty: Bool, atTop: Bool) -> some View {
        VStack(spacing: 2) {
            if !atTop && !unpinnedEmpty {
                Divider()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
            }

            ForEach(Array(pinnedHits.enumerated()), id: \.element.entry.id) { idx, hit in
                rowView(
                    hit: hit,
                    shortcutKeyLabel: hit.entry.pinKey,
                    orderedVisibleHits: pinnedHits
                )
                .overlay(alignment: .trailing) {
                    EmptyView()
                }
                .contextMenu {
                    if searchQuery.isEmpty && pinnedHits.count > 1 {
                        if idx > 0 {
                            Button(OmniL10n.tr("clipboard.pin.moveUp")) {
                                viewModel.onReorderClipboardPins(IndexSet(integer: idx), idx - 1)
                            }
                        }
                        if idx + 1 < pinnedHits.count {
                            Button(OmniL10n.tr("clipboard.pin.moveDown")) {
                                viewModel.onReorderClipboardPins(IndexSet(integer: idx), idx + 2)
                            }
                        }
                        Divider()
                    }
                    Button(OmniL10n.tr("clipboard.preview.editItem")) {
                        openEditor(for: hit.entry)
                    }
                    if hit.entry.contentKind == .text || hit.entry.contentKind == .link || !(hit.entry.ocrText ?? "").isEmpty {
                        Button(OmniL10n.tr("clipboard.preview.saveAsSnippet")) {
                            viewModel.onSaveEntryAsClipboardSnippet(hit.entry)
                        }
                    }
                    Button(OmniL10n.tr("console.clipboard.unpin")) {
                        viewModel.onPinClipboardEntry(hit.entry.id)
                    }
                    Button(OmniL10n.tr("console.clipboard.delete"), role: .destructive) {
                        viewModel.onRemoveClipboardEntry(hit.entry.id)
                    }
                }
            }
            .padding(.horizontal, 8)

            if atTop && !unpinnedEmpty {
                Divider()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
            }
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private var snippetsScrollSection: some View {
        let filteredSnippets = OmniClipboardSearchEngine.filterSnippets(
            viewModel.clipboardSnippets,
            query: debouncedQuery
        )
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(OmniL10n.trFormat("clipboard.snippets.count", viewModel.clipboardSnippets.count))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button {
                    snippetSheetTarget = SnippetSheetTarget(existing: nil)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text(OmniL10n.tr("clipboard.snippets.newButton"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(brandContrast)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(brandAccent, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)

            Divider()
                .padding(.horizontal, 10)

            if filteredSnippets.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(.secondary)
                    Text(OmniL10n.tr(viewModel.clipboardSnippets.isEmpty ? "clipboard.snippets.empty" : "clipboard.panel.noResults"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if viewModel.clipboardSnippets.isEmpty {
                        Button(OmniL10n.tr("clipboard.snippets.newButton")) {
                            snippetSheetTarget = SnippetSheetTarget(existing: nil)
                        }
                        .controlSize(.small)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 18)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredSnippets) { snippet in
                            snippetRowCard(snippet)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .omniSoftScrollEdge(.vertical)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func snippetRowCard(_ snippet: OmniClipboardSnippet) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "text.quote")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(brandAccent)
                .frame(width: 20, height: 20)
                .background(brandAccent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(snippet.displayTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    if !snippet.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(snippet.keyword)
                            .font(.system(size: 9.5, weight: .semibold).monospaced())
                            .foregroundStyle(brandAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(brandAccent.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    Spacer(minLength: 4)
                    if snippet.useCount > 0 {
                        Text("x\(snippet.useCount)")
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(snippet.content.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            HStack(spacing: 3) {
                Button {
                    snippetSheetTarget = SnippetSheetTarget(existing: snippet)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.onDeleteClipboardSnippet(snippet.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture {
            let flags = OmniClipboardModifierMask(nsFlags: NSEvent.modifierFlags)
            viewModel.onActivateClipboardSnippet(snippet, flags)
        }
        .contextMenu {
            Button(OmniL10n.tr("clipboard.snippets.pasteNow")) {
                viewModel.onActivateClipboardSnippet(snippet, OmniClipboardModifierMask(nsFlags: NSEvent.modifierFlags))
            }
            Button(OmniL10n.tr("clipboard.preview.editItem")) {
                snippetSheetTarget = SnippetSheetTarget(existing: snippet)
            }
            Divider()
            Button(OmniL10n.tr("console.clipboard.delete"), role: .destructive) {
                viewModel.onDeleteClipboardSnippet(snippet.id)
            }
        }
    }

    @ViewBuilder
    private func historyScrollList(
        unpinnedHits: [OmniClipboardSearchHit],
        orderedVisibleHits: [OmniClipboardSearchHit],
        emptyAll: Bool
    ) -> some View {
        if orderedVisibleHits.isEmpty {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: emptyAll ? "doc.on.clipboard" : "magnifyingglass")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.secondary)
                Text(OmniL10n.tr(emptyAll ? "clipboard.panel.empty" : "clipboard.panel.noResults"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if !searchQuery.isEmpty || selectedCategory != .all {
                    Button(OmniL10n.tr("clipboard.panel.resetFilters")) {
                        searchQuery = ""
                        selectedCategory = .all
                    }
                    .controlSize(.small)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 18)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(unpinnedHits.enumerated()), id: \.element.entry.id) { idx, hit in
                            let keyLabel = idx < 9 ? "\(idx + 1)" : nil
                            rowView(
                                hit: hit,
                                shortcutKeyLabel: keyLabel,
                                orderedVisibleHits: orderedVisibleHits
                            )
                            .id(hit.entry.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                }
                .omniSoftScrollEdge(.vertical)
                .onChange(of: viewModel.clipboardSelectedID) { _, newID in
                    guard isKeyboardNavigating, let newID else { return }
                    withAnimation(.easeOut(duration: 0.08)) {
                        proxy.scrollTo(newID)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func rowView(
        hit: OmniClipboardSearchHit,
        shortcutKeyLabel: String?,
        orderedVisibleHits: [OmniClipboardSearchHit]
    ) -> some View {
        let entry = hit.entry
        let multiSelIdx = (viewModel.clipboardSelectedIDs.count > 1)
            ? viewModel.clipboardSelectedIDs.firstIndex(of: entry.id)
            : nil
        let isSel = !pasteStackSelected && (
            viewModel.clipboardSelectedID == entry.id || viewModel.clipboardSelectedIDs.contains(entry.id)
        )

        return OmniClipboardListRowView(
            hit: hit,
            shortcutKeyLabel: shortcutKeyLabel,
            activeModifiers: activeModifiers,
            selectionIndex: multiSelIdx,
            isSelected: isSel,
            isHovered: hoveredEntryID == entry.id,
            justCopied: copiedFeedbackEntryID == entry.id,
            preferences: prefs,
            brandAccent: brandAccent,
            isKeyboardNavigating: isKeyboardNavigating,
            hoverRegistry: viewModel.clipboardRowHoverRegistry,
            imageDataLoader: { id in viewModel.onLoadClipboardImageData(id) },
            onHoverSelect: {
                handleRowHover(entryID: entry.id)
            },
            onTapSelect: { tapModifiers in
                pasteStackSelected = false
                if prefs.enablePasteStack && tapModifiers.contains(.command) {
                    toggleMultiSelection(id: entry.id)
                } else if prefs.enablePasteStack && tapModifiers.contains(.shift) {
                    extendRangeSelection(to: entry.id, in: searchHits)
                } else {
                    setSingleSelection(entry.id)
                    triggerAction(for: [entry.id], modifiers: tapModifiers)
                }
            },
            onTogglePin: {
                viewModel.onPinClipboardEntry(entry.id)
            },
            onEdit: {
                openEditor(for: entry)
            },
            onDelete: {
                deleteSelectionAndAdvance(explicitIDs: [entry.id], in: orderedVisibleHits)
            }
        )
        .contextMenu {
            if entry.contentKind == .text || entry.contentKind == .link || !(entry.ocrText ?? "").isEmpty {
                Button(OmniL10n.tr("clipboard.preview.saveAsSnippet")) {
                    viewModel.onSaveEntryAsClipboardSnippet(entry)
                }
                Divider()
            }
            if entry.contentKind == .text || entry.contentKind == .link {
                Button(OmniL10n.tr("clipboard.preview.editItem")) {
                    openEditor(for: entry)
                }
            }
            Button(OmniL10n.tr(entry.isPinned ? "console.clipboard.unpin" : "console.clipboard.pin")) {
                viewModel.onPinClipboardEntry(entry.id)
            }
            Button(OmniL10n.tr("console.clipboard.delete"), role: .destructive) {
                deleteSelectionAndAdvance(explicitIDs: [entry.id], in: orderedVisibleHits)
            }
        }
    }

    // MARK: - 侧滑详情列、拖拽分隔条与底部玻璃操作栏

    private func slideoutPreviewColumn(
        orderedVisibleHits: [OmniClipboardSearchHit],
        selectedItem: OmniClipboardEntry?
    ) -> some View {
        OmniClipboardSlideoutPreviewView(
            selectedEntry: selectedItem,
            pasteStackSnapshot: viewModel.clipboardPasteStack,
            entriesByID: entriesByID,
            isStackSelected: pasteStackSelected,
            fullTextLoader: { entry in viewModel.onLoadClipboardFullText(entry) },
            imageDataLoader: { id in viewModel.onLoadClipboardImageData(id) },
            pinShortcutLabel: prefs.pinShortcut?.displayString,
            deleteShortcutLabel: prefs.deleteShortcut?.displayString,
            brandAccent: brandAccent,
            isAppleIntelligenceAvailable: viewModel.appleIntelligenceStatus.isAvailable,
            onCopyOCRText: { text in
                viewModel.onCopyRawClipboardText(text)
            },
            onRequestOCR: { id in
                viewModel.onRequestClipboardOCR(id)
            },
            onRerunOCR: { id in
                viewModel.onForceRerunClipboardOCR(id)
            },
            onSaveAsSnippet: { entry in
                viewModel.onSaveEntryAsClipboardSnippet(entry)
            },
            onTransformWithAI: { entry, mode in
                await viewModel.onTransformClipboardEntryWithAI(entry, mode)
            },
            onExtractTagsWithAI: { entry in
                await viewModel.onExtractClipboardTagsWithAI(entry)
            },
            onSearchByTag: { tag in
                searchQuery = tag
                debouncedQuery = tag
            },
            onSmartSaveSnippetWithAI: { entry in
                guard let suggestion = await viewModel.onSmartSaveEntryAsSnippetWithAI(entry) else {
                    return nil
                }
                let rawText = viewModel.onLoadClipboardFullText(entry)
                viewModel.onSaveClipboardSnippet(nil, suggestion.title, suggestion.keyword, rawText)
                return suggestion
            },
            onPinToScreen: { entry in
                viewModel.onPinClipboardEntryToScreen(entry)
            },
            onShareViaAirDrop: { entry in
                viewModel.onShareClipboardEntryViaAirDrop(entry)
            },
            onTogglePin: { entry in
                viewModel.onPinClipboardEntry(entry.id)
            },
            onEditEntry: { entry in
                openEditor(for: entry)
            },
            onDeleteEntry: { entry in
                deleteSelectionAndAdvance(explicitIDs: [entry.id], in: orderedVisibleHits)
            },
            onStopPasteStack: {
                pasteStackSelected = false
                viewModel.onStopClipboardPasteStack()
            }
        )
        .frame(width: max(200, viewModel.clipboardPreviewWidth - 1))
        .frame(maxHeight: .infinity)
        .background {
            OmniClipboardRowBoundsAnchor(
                target: .previewArea,
                registry: viewModel.clipboardRowHoverRegistry
            )
        }
    }

    private func slideoutResizeDivider(leftToRight: Bool) -> some View {
        Divider()
            .frame(width: 1)
            .padding(.vertical, 10)
            .overlay {
                ZStack {
                    Color.white.opacity(0.001)
                    OmniClipboardRowBoundsAnchor(
                        target: .previewArea,
                        registry: viewModel.clipboardRowHoverRegistry
                    )
                }
                .frame(width: 9)
                .contentShape(Rectangle())
                    .onHover { inside in
                        if inside {
                            if #available(macOS 15.0, *) {
                                NSCursor.columnResize.push()
                            } else {
                                NSCursor.resizeLeftRight.push()
                            }
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 2, coordinateSpace: .global)
                            .onChanged { value in
                                if dragStartPreviewWidth == nil {
                                    dragStartPreviewWidth = viewModel.clipboardPreviewWidth
                                }
                                let base = dragStartPreviewWidth ?? viewModel.clipboardPreviewWidth
                                let delta = (leftToRight ? -1.0 : 1.0) * value.translation.width
                                let candidate = max(240, min(580, base + delta))
                                viewModel.onAdjustClipboardSlideoutWidth(candidate)
                            }
                            .onEnded { _ in
                                dragStartPreviewWidth = nil
                            }
                    )
            }
    }

    private var footerActionBar: some View {
        let totalCount = viewModel.clipboardEntries.count
        let showClearAll = showsClearAllAction
        return HStack(spacing: 8) {
            Text(OmniL10n.trFormat("clipboard.panel.itemCount", totalCount))
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)

            if let toast = viewModel.toastMessage {
                Text(toast)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(brandAccent)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            OmniGlassControlGroup(spacing: 6) {
                HStack(spacing: 6) {
                    if totalCount > 0 {
                        Button {
                            requestClear(clearAll: showClearAll)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: showClearAll ? "trash.fill" : "trash")
                                    .font(.system(size: 10))
                                Text(OmniL10n.tr(showClearAll ? "clipboard.panel.clearAllShort" : "console.clipboard.clearUnpinned"))
                                    .font(.system(size: 10.5, weight: .medium))
                                Text(showClearAll ? "⌘⌥⇧⌫" : "⌘⌥⌫")
                                    .font(.system(size: 9.5).monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            .foregroundStyle(showClearAll ? Color.red : Color.primary.opacity(0.84))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .omniGlassCapsule(
                                tint: showClearAll ? Color.red.opacity(0.18) : nil,
                                interactive: true,
                                fallbackFillOpacity: 0.08
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        viewModel.onDismissClipboardPanel()
                        viewModel.navigateToSettings(
                            channel: .clipboard,
                            segmentID: OmniSettingsClipboardSegment.generalAndUI.rawValue
                        )
                        viewModel.onOpenSettingsWindow(.clipboard)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(brandAccent)
                            Text(OmniL10n.tr("clipboard.panel.preferences"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color.primary)
                            Text("⌘,")
                                .font(.system(size: 9.5).monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .omniGlassCapsule(
                            tint: brandAccent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                            interactive: true,
                            fallbackFillOpacity: 0.10
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(brandAccent.opacity(0.28), lineWidth: 0.75)
                                .allowsHitTesting(false)
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 全局局部事件与全键盘工作流

    private func installEventMonitorIfNeeded() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            let eventType = event.type
            let keyCode = event.keyCode
            let modMask = OmniClipboardModifierMask(nsFlags: event.modifierFlags)
            let keyChar = event.charactersIgnoringModifiers?.lowercased() ?? ""
            let plainChars = event.characters ?? ""
            let handled = MainActor.assumeIsolated {
                handleLocalEvent(
                    type: eventType,
                    keyCode: keyCode,
                    modifiers: modMask,
                    keyChar: keyChar,
                    characters: plainChars
                )
            }
            return handled ? nil : event
        }
    }

    private func removeEventMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private func handleLocalEvent(
        type: NSEvent.EventType,
        keyCode: UInt16,
        modifiers: OmniClipboardModifierMask,
        keyChar: String,
        characters: String
    ) -> Bool {
        if type == .flagsChanged {
            if activeModifiers != modifiers {
                activeModifiers = modifiers
            }
            return false
        }

        guard let targetWindow = hostWindow,
              targetWindow.isVisible,
              NSApp.keyWindow === targetWindow,
              viewModel.clipboardEditingEntry == nil,
              pendingClearKind == nil else {
            return false
        }

        if let textView = targetWindow.firstResponder as? NSTextView, textView.hasMarkedText() {
            return false
        }

        let hits = searchHits
        let pinnedHits = hits.filter { $0.entry.isPinned }
        let unpinnedHits = hits.filter { !$0.entry.isPinned }
        let orderedHits = prefs.pinsPosition == .top ? (pinnedHits + unpinnedHits) : (unpinnedHits + pinnedHits)

        // 1. 用户自定义浮窗功能快捷键（置顶 / 删除 / 预览）
        if matchesCombo(prefs.pinShortcut, keyCode: keyCode, modifiers: modifiers) {
            if let item = selectedEntry {
                viewModel.onPinClipboardEntry(item.id)
            } else if !viewModel.clipboardSelectedIDs.isEmpty {
                for id in viewModel.clipboardSelectedIDs {
                    viewModel.onPinClipboardEntry(id)
                }
            }
            return true
        }
        if matchesCombo(prefs.deleteShortcut, keyCode: keyCode, modifiers: modifiers) {
            if pasteStackSelected {
                pasteStackSelected = false
                viewModel.onStopClipboardPasteStack()
            } else {
                let targetIDs = viewModel.clipboardSelectedIDs.isEmpty
                    ? (selectedEntry.map { [$0.id] } ?? [])
                    : viewModel.clipboardSelectedIDs
                deleteSelectionAndAdvance(explicitIDs: targetIDs, in: orderedHits)
            }
            return true
        }
        if matchesCombo(prefs.togglePreviewShortcut, keyCode: keyCode, modifiers: modifiers) {
            toggleSlideoutManually()
            return true
        }

        // 2. 清空快捷键、设置、Search 删词与关闭
        if keyCode == 51 && modifiers == [.command, .option] {
            requestClear(clearAll: false)
            return true
        }
        if keyCode == 51 && modifiers == [.command, .option, .shift] {
            requestClear(clearAll: true)
            return true
        }
        if keyChar == "," && modifiers == [.command] {
            viewModel.onDismissClipboardPanel()
            viewModel.navigateToSettings(
                channel: .clipboard,
                segmentID: OmniSettingsClipboardSegment.generalAndUI.rawValue
            )
            viewModel.onOpenSettingsWindow(.clipboard)
            return true
        }
        if modifiers == [.command] && keyChar == "c" {
            if let tv = targetWindow.firstResponder as? NSTextView {
                let range = tv.selectedRange()
                let nsString = tv.string as NSString
                if range.length > 0, range.location != NSNotFound, range.location + range.length <= nsString.length {
                    let selected = nsString.substring(with: range)
                    viewModel.onCopyRawClipboardText(selected)
                    return true
                }
            }
            let before = NSPasteboard.general.changeCount
            NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
            if NSPasteboard.general.changeCount != before {
                return true
            }
        }
        if modifiers == [.command] && keyChar == "a", targetWindow.firstResponder is NSTextView {
            return false
        }
        if modifiers == [.control] && keyChar == "u" {
            searchQuery = ""
            return true
        }
        if modifiers == [.control] && keyChar == "h" {
            if !searchQuery.isEmpty { _ = searchQuery.popLast() }
            return true
        }
        if modifiers == [.control] && keyChar == "w" {
            let parts = searchQuery.split(separator: " ").dropLast()
            searchQuery = parts.isEmpty ? "" : (parts.joined(separator: " ") + " ")
            return true
        }

        // 3. 方向与 Emacs / Page 导航及多选扩展
        if keyCode == 125 && modifiers == [.shift] && prefs.enablePasteStack {
            isKeyboardNavigating = true
            lastKeyboardNavMouseLocation = NSEvent.mouseLocation
            extendKeyboardSelection(delta: 1, in: orderedHits)
            return true
        }
        if keyCode == 126 && modifiers == [.shift] && prefs.enablePasteStack {
            isKeyboardNavigating = true
            lastKeyboardNavMouseLocation = NSEvent.mouseLocation
            extendKeyboardSelection(delta: -1, in: orderedHits)
            return true
        }
        if keyCode == 125 && modifiers.isEmpty
            || (modifiers == [.control] && (keyChar == "n" || keyChar == "j")) {
            isKeyboardNavigating = true
            lastKeyboardNavMouseLocation = NSEvent.mouseLocation
            moveSelection(delta: 1, in: orderedHits)
            return true
        }
        if keyCode == 126 && modifiers.isEmpty
            || (modifiers == [.control] && (keyChar == "p" || keyChar == "k")) {
            isKeyboardNavigating = true
            lastKeyboardNavMouseLocation = NSEvent.mouseLocation
            moveSelection(delta: -1, in: orderedHits)
            return true
        }
        if keyCode == 121 // PageDown
            || (keyCode == 125 && (modifiers.contains(.command) || modifiers.contains(.option))) {
            isKeyboardNavigating = true
            lastKeyboardNavMouseLocation = NSEvent.mouseLocation
            if let last = orderedHits.last {
                pasteStackSelected = false
                setSingleSelection(last.entry.id)
            }
            return true
        }
        if keyCode == 116 // PageUp
            || (keyCode == 126 && (modifiers.contains(.command) || modifiers.contains(.option))) {
            isKeyboardNavigating = true
            lastKeyboardNavMouseLocation = NSEvent.mouseLocation
            if let first = orderedHits.first {
                pasteStackSelected = false
                setSingleSelection(first.entry.id)
            }
            return true
        }

        // 4. Return 执行选定 / 启动顺序粘贴栈 / 搜索无结果回写搜词
        if keyCode == 36 || keyCode == 76 {
            if viewModel.clipboardSelectedIDs.count > 1 && prefs.enablePasteStack {
                triggerAction(for: viewModel.clipboardSelectedIDs, modifiers: modifiers)
            } else if let current = selectedEntry {
                triggerAction(for: [current.id], modifiers: modifiers)
            } else if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                viewModel.onCopyRawClipboardText(searchQuery)
                searchQuery = ""
                viewModel.onDismissClipboardPanel()
            }
            return true
        }

        // 5. Esc：优先清空搜索词，否则关闭浮窗
        if keyCode == 53 {
            if !searchQuery.isEmpty {
                searchQuery = ""
            } else {
                viewModel.onDismissClipboardPanel()
            }
            return true
        }

        // 6. 置顶单字符快捷键 & 前 9 项数字快捷键（跟随修饰键动作矩阵）
        let resolvedAction = OmniClipboardActionResolver.resolveAction(
            modifiers: modifiers,
            pasteByDefault: prefs.pasteByDefault,
            removeFormattingByDefault: prefs.removeFormattingByDefault
        )
        if resolvedAction != .unknown && !modifiers.isEmpty && !keyChar.isEmpty {
            if let pinHit = pinnedHits.first(where: { $0.entry.pinKey?.lowercased() == keyChar }) {
                setSingleSelection(pinHit.entry.id)
                triggerAction(for: [pinHit.entry.id], modifiers: modifiers)
                return true
            }
            if let digit = Int(keyChar), (1...9).contains(digit) {
                let targetIdx = digit - 1
                if targetIdx < unpinnedHits.count {
                    let targetEntry = unpinnedHits[targetIdx].entry
                    setSingleSelection(targetEntry.id)
                    triggerAction(for: [targetEntry.id], modifiers: modifiers)
                    return true
                }
            }
        }

        // 7. 当搜索框不可见但用户直接敲字时，注入搜索词（自动显现 duringSearch 搜索框）
        if !shouldShowSearchBar && modifiers.subtracting(.shift).isEmpty,
           !characters.isEmpty,
           characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) {
            searchQuery.append(characters)
            focusSearchInputSoon()
            return true
        }

        return false
    }

    private func matchesCombo(_ combo: OmniHotKeyCombo?, keyCode: UInt16, modifiers: OmniClipboardModifierMask) -> Bool {
        guard let combo else { return false }
        guard UInt32(keyCode) == combo.keyCode else { return false }
        var expected: OmniClipboardModifierMask = []
        if (combo.modifiers & OmniHotKeyCombo.commandMask) != 0 { expected.insert(.command) }
        if (combo.modifiers & OmniHotKeyCombo.optionMask) != 0 { expected.insert(.option) }
        if (combo.modifiers & OmniHotKeyCombo.shiftMask) != 0 { expected.insert(.shift) }
        if (combo.modifiers & OmniHotKeyCombo.controlMask) != 0 { expected.insert(.control) }
        return modifiers == expected
    }

    // MARK: - 选区、预览与编辑辅助

    private func resetSelectionToDefault(in hits: [OmniClipboardSearchHit], preferFirstUnpinned: Bool = true) {
        pasteStackSelected = false
        if preferFirstUnpinned, let firstUnpinned = hits.first(where: { !$0.entry.isPinned }) {
            setSingleSelection(firstUnpinned.entry.id)
        } else if let first = hits.first {
            setSingleSelection(first.entry.id)
        } else {
            setSingleSelection(nil)
        }
    }

    private func setSingleSelection(_ id: UUID?) {
        let nextIDs = id.map { [$0] } ?? []
        if viewModel.clipboardSelectedID != id {
            viewModel.clipboardSelectedID = id
        }
        if viewModel.clipboardSelectedIDs != nextIDs {
            viewModel.clipboardSelectedIDs = nextIDs
        }
    }

    private func handleRowHover(entryID: UUID) {
        guard !isKeyboardNavigating else { return }
        cancelAutoCollapse()
        isHoveringPasteStack = false
        if hoveredEntryID != entryID {
            hoveredEntryID = entryID
        }
        scheduleHoverPreviewIfNeeded()
        let liveModifiers = activeModifiers.union(OmniClipboardModifierMask(nsFlags: NSEvent.modifierFlags))
        guard viewModel.clipboardSelectedIDs.count <= 1,
              !liveModifiers.contains(.command),
              !liveModifiers.contains(.shift) else {
            return
        }
        pasteStackSelected = false
        setSingleSelection(entryID)
    }

    private func handlePanelPointerMoved(windowPoint: NSPoint, screenPoint: NSPoint) {
        guard viewModel.isClipboardPanelVisible,
              let window = hostWindow else {
            return
        }
        if isKeyboardNavigating {
            if let origin = lastKeyboardNavMouseLocation {
                let dx = screenPoint.x - origin.x
                let dy = screenPoint.y - origin.y
                guard (dx * dx + dy * dy) >= 9.0 else {
                    return
                }
            }
            isKeyboardNavigating = false
            lastKeyboardNavMouseLocation = nil
        }

        let liveModifiers = activeModifiers.union(OmniClipboardModifierMask(nsFlags: NSEvent.modifierFlags))
        let target = viewModel.clipboardRowHoverRegistry.hitTarget(atWindowPoint: windowPoint, in: window)
        switch target {
        case let .entry(entryID):
            cancelAutoCollapse()
            isHoveringPasteStack = false
            if hoveredEntryID != entryID {
                hoveredEntryID = entryID
            }
            if viewModel.clipboardSelectedIDs.count <= 1,
               !liveModifiers.contains(.command),
               !liveModifiers.contains(.shift) {
                pasteStackSelected = false
                setSingleSelection(entryID)
            }
            scheduleHoverPreviewIfNeeded()
        case .pasteStack:
            cancelAutoCollapse()
            if hoveredEntryID != nil {
                hoveredEntryID = nil
            }
            isHoveringPasteStack = true
            if viewModel.clipboardSelectedIDs.count <= 1,
               !liveModifiers.contains(.command),
               !liveModifiers.contains(.shift) {
                pasteStackSelected = true
                if !viewModel.clipboardSelectedIDs.isEmpty {
                    viewModel.clipboardSelectedIDs = []
                }
                if viewModel.clipboardSelectedID != nil {
                    viewModel.clipboardSelectedID = nil
                }
            }
            scheduleHoverPreviewIfNeeded()
        case .previewArea:
            cancelAutoCollapse()
            cancelAutoPreview()
            if hoveredEntryID != nil {
                hoveredEntryID = nil
            }
            isHoveringPasteStack = false
        case nil:
            cancelAutoPreview()
            if hoveredEntryID != nil {
                hoveredEntryID = nil
            }
            isHoveringPasteStack = false
            scheduleAutoCollapseIfNeeded()
        }
    }

    private func toggleMultiSelection(id: UUID) {
        var list = viewModel.clipboardSelectedIDs
        if let existingIdx = list.firstIndex(of: id) {
            if list.count > 1 {
                list.remove(at: existingIdx)
                viewModel.clipboardSelectedIDs = list
                if viewModel.clipboardSelectedID == id {
                    viewModel.clipboardSelectedID = list.last
                }
            }
        } else {
            list.append(id)
            viewModel.clipboardSelectedIDs = list
            viewModel.clipboardSelectedID = id
        }
    }

    private func extendRangeSelection(to targetID: UUID, in hits: [OmniClipboardSearchHit]) {
        guard let anchorID = viewModel.clipboardSelectedID ?? hits.first?.entry.id,
              let fromIdx = hits.firstIndex(where: { $0.entry.id == anchorID }),
              let toIdx = hits.firstIndex(where: { $0.entry.id == targetID }) else {
            setSingleSelection(targetID)
            return
        }
        let low = min(fromIdx, toIdx)
        let high = max(fromIdx, toIdx)
        let rangeIDs = hits[low...high].map(\.entry.id)
        viewModel.clipboardSelectedIDs = rangeIDs
        viewModel.clipboardSelectedID = targetID
    }

    private func extendKeyboardSelection(delta: Int, in hits: [OmniClipboardSearchHit]) {
        guard !hits.isEmpty else { return }
        guard let leadID = viewModel.clipboardSelectedID,
              let leadIdx = hits.firstIndex(where: { $0.entry.id == leadID }) else {
            if let first = hits.first { setSingleSelection(first.entry.id) }
            return
        }
        let nextIdx = max(0, min(hits.count - 1, leadIdx + delta))
        let targetID = hits[nextIdx].entry.id
        var list = viewModel.clipboardSelectedIDs
        if list.isEmpty { list = [leadID] }
        if !list.contains(targetID) {
            list.append(targetID)
        }
        viewModel.clipboardSelectedIDs = list
        viewModel.clipboardSelectedID = targetID
    }

    private func moveSelection(delta: Int, in hits: [OmniClipboardSearchHit]) {
        guard !hits.isEmpty else {
            setSingleSelection(nil)
            return
        }
        if delta < 0 && viewModel.clipboardPasteStack != nil && !pasteStackSelected,
           let first = hits.first, viewModel.clipboardSelectedID == first.entry.id {
            pasteStackSelected = true
            viewModel.clipboardSelectedID = nil
            viewModel.clipboardSelectedIDs = []
            return
        }
        if pasteStackSelected && delta > 0 {
            pasteStackSelected = false
            if let first = hits.first { setSingleSelection(first.entry.id) }
            return
        }
        guard let currentID = viewModel.clipboardSelectedID,
              let idx = hits.firstIndex(where: { $0.entry.id == currentID }) else {
            pasteStackSelected = false
            setSingleSelection(hits.first?.entry.id)
            return
        }
        let nextIdx = max(0, min(hits.count - 1, idx + delta))
        setSingleSelection(hits[nextIdx].entry.id)
    }

    private func deleteSelectionAndAdvance(explicitIDs: [UUID], in hits: [OmniClipboardSearchHit]) {
        guard !explicitIDs.isEmpty else { return }
        let removeSet = Set(explicitIDs)
        var nextID: UUID? = nil
        if let firstIdx = hits.firstIndex(where: { removeSet.contains($0.entry.id) }) {
            let after = hits[(firstIdx + 1)...].first { !removeSet.contains($0.entry.id) }
            let before = hits[..<firstIdx].last { !removeSet.contains($0.entry.id) }
            nextID = (after ?? before)?.entry.id
        }
        viewModel.onDeleteClipboardEntries(explicitIDs)
        setSingleSelection(nextID)
    }

    private func triggerAction(for ids: [UUID], modifiers: OmniClipboardModifierMask) {
        viewModel.onSelectClipboardEntriesWithModifiers(ids, modifiers)
        if let firstID = ids.first {
            copiedFeedbackEntryID = firstID
            copiedFeedbackTask?.cancel()
            copiedFeedbackTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                if copiedFeedbackEntryID == firstID {
                    copiedFeedbackEntryID = nil
                }
            }
        }
    }

    private func requestClear(clearAll: Bool) {
        if prefs.suppressClearAlert {
            searchQuery = ""
            debouncedQuery = ""
            viewModel.onClearClipboardEntries(!clearAll)
            return
        }
        viewModel.onSetClipboardPanelSuppressAutoClose(true)
        pendingClearKind = clearAll ? .all : .unpinned
    }

    private func openEditor(for entry: OmniClipboardEntry) {
        viewModel.onSetClipboardPanelSuppressAutoClose(true)
        viewModel.clipboardEditingEntry = entry
    }

    private func availablePinKeysForEditor() -> [String] {
        let assigned = Set(viewModel.clipboardEntries.compactMap(\.pinKey))
        return OmniClipboardPinPool.availablePins(assignedPins: assigned)
    }

    private func toggleSlideoutManually() {
        cancelAutoPreview()
        cancelAutoCollapse()
        if viewModel.clipboardSlideoutExpanded {
            isPreviewManuallyPinned = false
            autoPreviewSuppressed = true
            viewModel.onSetClipboardSlideoutExpanded(false)
        } else {
            isPreviewManuallyPinned = true
            autoPreviewSuppressed = false
            viewModel.onSetClipboardSlideoutExpanded(true)
        }
    }

    private func cancelAutoPreview() {
        autoPreviewTask?.cancel()
        autoPreviewTask = nil
    }

    private func cancelAutoCollapse() {
        autoCollapseTask?.cancel()
        autoCollapseTask = nil
    }

    private func scheduleHoverPreviewIfNeeded() {
        guard prefs.openPreviewAutomatically,
              !autoPreviewSuppressed,
              !viewModel.clipboardSlideoutExpanded,
              viewModel.isClipboardPanelVisible,
              (hoveredEntryID != nil || isHoveringPasteStack) else {
            return
        }
        let delayMs = max(0, min(10_000, prefs.previewDelayMilliseconds))
        if delayMs == 0 {
            cancelAutoPreview()
            viewModel.onSetClipboardSlideoutExpanded(true)
            return
        }
        // 已在倒计时中则保留原计时器，避免跨行连续滑过时不断重置延迟
        guard autoPreviewTask == nil else { return }
        let delayNs = UInt64(delayMs) * 1_000_000
        autoPreviewTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: delayNs)
            defer { autoPreviewTask = nil }
            guard !Task.isCancelled,
                  prefs.openPreviewAutomatically,
                  !autoPreviewSuppressed,
                  !viewModel.clipboardSlideoutExpanded,
                  viewModel.isClipboardPanelVisible,
                  (hoveredEntryID != nil || isHoveringPasteStack) else {
                return
            }
            viewModel.onSetClipboardSlideoutExpanded(true)
        }
    }

    private func scheduleAutoCollapseIfNeeded() {
        guard viewModel.clipboardSlideoutExpanded,
              !isPreviewManuallyPinned,
              dragStartPreviewWidth == nil,
              viewModel.clipboardEditingEntry == nil,
              pendingClearKind == nil,
              viewModel.isClipboardPanelVisible else {
            return
        }
        guard autoCollapseTask == nil else { return }
        // 180ms 宽容窗口：允许鼠标从列表斜向跨过空隙进入预览区域
        autoCollapseTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 180_000_000)
            defer { autoCollapseTask = nil }
            guard !Task.isCancelled,
                  viewModel.clipboardSlideoutExpanded,
                  !isPreviewManuallyPinned,
                  dragStartPreviewWidth == nil,
                  viewModel.clipboardEditingEntry == nil,
                  pendingClearKind == nil,
                  viewModel.isClipboardPanelVisible,
                  hoveredEntryID == nil,
                  !isHoveringPasteStack else {
                return
            }
            viewModel.onSetClipboardSlideoutExpanded(false)
        }
    }

    private func focusSearchInputSoon() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 30_000_000)
            isSearchFocused = true
        }
    }
}

private struct OmniClipboardPanelWindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> OmniPassthroughWindowAccessorView {
        let view = OmniPassthroughWindowAccessorView(frame: .zero)
        Task { @MainActor in
            if let win = view.window, window !== win {
                window = win
            }
        }
        return view
    }

    func updateNSView(_ nsView: OmniPassthroughWindowAccessorView, context: Context) {
        if let win = nsView.window, window !== win {
            Task { @MainActor in
                window = win
            }
        }
    }
}

@MainActor
private final class OmniPassthroughWindowAccessorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
#endif
