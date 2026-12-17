import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 独立 5 分区剪贴板工作台设置视图（常规快捷键 / 存储与排序 / 外观与侧滑 / 三维忽略规则 / 高级清理）
@MainActor
public struct OmniClipboardSettingsPane: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel

    @Environment(\.colorScheme) private var colorScheme
    @State private var screens: [NSScreen] = NSScreen.screens
    @State private var ignoreSubTab: IgnoreSubTab = .apps
    @State private var newPasteboardTypeInput: String = ""
    @State private var newRegexInput: String = ""
    @State private var regexValidationError: Bool = false

    private enum IgnoreSubTab: String, CaseIterable, Identifiable {
        case apps
        case types
        case regexps
        var id: String { rawValue }
    }

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    private var scene: OmniSceneState { viewModel.scene }
    private var prefs: OmniClipboardPreferences { scene.clipboardPreferences }
    private var brandAccent: Color {
        OmniDesign.accent(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }

    private func updatePrefs(_ mutate: (inout OmniClipboardPreferences) -> Void) {
        var next = prefs
        mutate(&next)
        viewModel.onUpdateClipboardPreferences(next)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            OmniSegmentedControl(
                selection: $viewModel.selectedClipboardSegment,
                options: OmniSettingsClipboardSegment.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr($0.l10nKey))
                },
                theme: scene.accentTheme
            )

            switch viewModel.selectedClipboardSegment {
            case .generalAndUI:
                VStack(alignment: .leading, spacing: 12) {
                    storageAndSortCard
                    appearanceAndPreviewCard
                    advancedAndClearCard
                }
            case .shortcutsAndPrivacy:
                VStack(alignment: .leading, spacing: 12) {
                    generalAndShortcutsCard
                    ignoreRulesCard
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = NSScreen.screens
        }
    }

    // MARK: 1. 常规、快捷键与行为矩阵

    private var generalAndShortcutsCard: some View {
        card(title: OmniL10n.tr("settings.clipboard.card.general"), hintKey: "settings.clipboard.hint.general") {
            HStack {
                Text(OmniL10n.tr("settings.hotKey.toggleClipboard"))
                    .font(.system(size: 12))
                Spacer()
                OmniHotKeyRecorderButton(
                    combo: viewModel.hotKeys[.toggleClipboard],
                    onChanged: { newCombo in
                        viewModel.onUpdateHotKey(.toggleClipboard, newCombo)
                    }
                )
            }
            Divider()
            localShortcutRow(
                titleKey: "settings.clipboard.shortcut.pin",
                combo: prefs.pinShortcut,
                onChange: { combo in updatePrefs { $0.pinShortcut = combo } }
            )
            Divider()
            localShortcutRow(
                titleKey: "settings.clipboard.shortcut.delete",
                combo: prefs.deleteShortcut,
                onChange: { combo in updatePrefs { $0.deleteShortcut = combo } }
            )
            Divider()
            localShortcutRow(
                titleKey: "settings.clipboard.shortcut.preview",
                combo: prefs.togglePreviewShortcut,
                onChange: { combo in updatePrefs { $0.togglePreviewShortcut = combo } }
            )
            Divider()

            Picker(OmniL10n.tr("settings.clipboard.label.searchMode"), selection: Binding(
                get: { prefs.searchMode },
                set: { mode in updatePrefs { $0.searchMode = mode } }
            )) {
                ForEach(OmniClipboardSearchMode.allCases) { mode in
                    Text(OmniL10n.tr("clipboard.searchMode." + mode.rawValue)).tag(mode)
                }
            }
            .frame(maxWidth: 340, alignment: .leading)

            Divider()

            toggleRow("settings.clipboard.toggle.autoPaste", hintKey: "settings.clipboard.hint.autoPaste", isOn: Binding(
                get: { prefs.pasteByDefault },
                set: { val in updatePrefs { $0.pasteByDefault = val } }
            ))
            Divider()
            toggleRow("settings.clipboard.toggle.plainByDefault", hintKey: "settings.clipboard.hint.plainByDefault", isOn: Binding(
                get: { prefs.removeFormattingByDefault },
                set: { val in updatePrefs { $0.removeFormattingByDefault = val } }
            ))

            let copyMod = OmniClipboardActionResolver.modifierMask(for: .copy, pasteByDefault: prefs.pasteByDefault, removeFormattingByDefault: prefs.removeFormattingByDefault).displaySymbols
            let pasteMod = OmniClipboardActionResolver.modifierMask(for: .paste, pasteByDefault: prefs.pasteByDefault, removeFormattingByDefault: prefs.removeFormattingByDefault).displaySymbols
            let plainMod = OmniClipboardActionResolver.modifierMask(for: .pasteWithoutFormatting, pasteByDefault: prefs.pasteByDefault, removeFormattingByDefault: prefs.removeFormattingByDefault).displaySymbols
            Text(OmniL10n.trFormat("settings.clipboard.modifiersSummary", copyMod, pasteMod, plainMod))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Image(systemName: viewModel.isAccessibilityTrusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(viewModel.isAccessibilityTrusted ? Color.green : Color.orange)
                Text(OmniL10n.tr(viewModel.isAccessibilityTrusted ? "settings.clipboard.axStatus.granted" : "settings.clipboard.axStatus.missing"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !viewModel.isAccessibilityTrusted {
                    Button(OmniL10n.tr("settings.clipboard.btn.grantAX")) {
                        viewModel.onRequestAccessibilityPermission()
                    }
                    .controlSize(.mini)
                }
                Button(OmniL10n.tr("clipboard.panel.openStandalone")) {
                    viewModel.onOpenClipboardPanel()
                }
                .controlSize(.mini)
            }

            Divider()
            toggleRow("settings.clipboard.toggle.pasteStack", hintKey: "settings.clipboard.hint.pasteStack", isOn: Binding(
                get: { prefs.enablePasteStack },
                set: { val in updatePrefs { $0.enablePasteStack = val } }
            ))
            Divider()
            toggleRow("settings.clipboard.toggle.playSound", hintKey: "settings.clipboard.hint.playSound", isOn: Binding(
                get: { prefs.playSoundOnCopy },
                set: { val in updatePrefs { $0.playSoundOnCopy = val } }
            ))
            Divider()
            toggleRow("settings.clipboard.toggle.autoCollectScreenshots", hintKey: "settings.clipboard.hint.autoCollectScreenshots", isOn: Binding(
                get: { prefs.autoCollectScreenshots },
                set: { val in updatePrefs { $0.autoCollectScreenshots = val } }
            ))
            if prefs.autoCollectScreenshots {
                toggleRow("settings.clipboard.toggle.trashScreenshots", hintKey: "settings.clipboard.hint.trashScreenshots", isOn: Binding(
                    get: { prefs.movesCollectedScreenshotsToTrash },
                    set: { val in updatePrefs { $0.movesCollectedScreenshotsToTrash = val } }
                ))
            }
        }
    }

    // MARK: 2. 存储格式、容量、排序与间隔

    private var storageAndSortCard: some View {
        card(title: OmniL10n.tr("settings.clipboard.card.storage"), hintKey: "settings.clipboard.hint.storage") {
            HStack(spacing: 18) {
                Toggle(OmniL10n.tr("settings.clipboard.storage.files"), isOn: Binding(
                    get: { prefs.saveFiles },
                    set: { val in updatePrefs { $0.saveFiles = val } }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))

                Toggle(OmniL10n.tr("settings.clipboard.storage.images"), isOn: Binding(
                    get: { prefs.saveImages },
                    set: { val in updatePrefs { $0.saveImages = val } }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))

                Toggle(OmniL10n.tr("settings.clipboard.storage.text"), isOn: Binding(
                    get: { prefs.saveText },
                    set: { val in updatePrefs { $0.saveText = val } }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            }

            Divider()

            HStack(spacing: 10) {
                Text(OmniL10n.tr("settings.clipboard.label.historyLimit"))
                    .font(.system(size: 12))
                Spacer()
                Stepper(
                    OmniL10n.trFormat("settings.clipboard.historyLimit.value", prefs.historyLimit),
                    value: Binding(
                        get: { prefs.historyLimit },
                        set: { val in updatePrefs { $0.historyLimit = max(1, min(999, val)) } }
                    ),
                    in: 1...999,
                    step: 10
                )
                .monospacedDigit()
                Text(ByteCountFormatter.string(fromByteCount: viewModel.clipboardStorageByteSize, countStyle: .file))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            Divider()

            Picker(OmniL10n.tr("settings.clipboard.label.sortOrder"), selection: Binding(
                get: { prefs.sortOrder },
                set: { order in updatePrefs { $0.sortOrder = order } }
            )) {
                ForEach(OmniClipboardSortOrder.allCases) { order in
                    Text(OmniL10n.tr("clipboard.sort." + order.rawValue)).tag(order)
                }
            }
            .frame(maxWidth: 320, alignment: .leading)

            Divider()

            Picker(OmniL10n.tr("settings.clipboard.label.checkInterval"), selection: Binding(
                get: { Int((prefs.checkIntervalSeconds * 1000).rounded()) },
                set: { ms in updatePrefs { $0.checkIntervalSeconds = Double(ms) / 1000.0 } }
            )) {
                Text("200 ms").tag(200)
                Text("500 ms").tag(500)
                Text("1000 ms").tag(1000)
                Text("2000 ms").tag(2000)
            }
            .frame(maxWidth: 260, alignment: .leading)

            Divider()
            toggleRow("settings.clipboard.toggle.moveReusedToTop", hintKey: "settings.clipboard.hint.moveReusedToTop", isOn: Binding(
                get: { prefs.moveReusedToTop },
                set: { val in updatePrefs { $0.moveReusedToTop = val } }
            ))
            Divider()
            toggleRow("settings.clipboard.toggle.encryptLocalStorage", hintKey: "settings.clipboard.hint.encryptLocalStorage", isOn: Binding(
                get: { prefs.encryptLocalStorage },
                set: { val in updatePrefs { $0.encryptLocalStorage = val } }
            ))
        }
    }

    // MARK: 3. 外观、定位、高亮与侧滑预览

    private var appearanceAndPreviewCard: some View {
        card(title: OmniL10n.tr("settings.clipboard.card.appearance"), hintKey: "settings.clipboard.hint.appearance") {
            HStack(spacing: 10) {
                Picker(OmniL10n.tr("settings.clipboard.label.popupPosition"), selection: Binding(
                    get: { prefs.popupPosition },
                    set: { pos in updatePrefs { $0.popupPosition = pos } }
                )) {
                    ForEach(OmniClipboardPopupPosition.allCases) { pos in
                        Text(OmniL10n.tr("clipboard.popupPos." + pos.rawValue)).tag(pos)
                    }
                }
                .frame(maxWidth: 300, alignment: .leading)

                if (prefs.popupPosition == .center || prefs.popupPosition == .lastPosition) && screens.count > 1 {
                    Picker("", selection: Binding(
                        get: { prefs.popupScreenIndex },
                        set: { idx in updatePrefs { $0.popupScreenIndex = idx } }
                    )) {
                        Text(OmniL10n.tr("clipboard.screen.active")).tag(0)
                        ForEach(Array(screens.enumerated()), id: \.offset) { idx, screen in
                            Text(screen.localizedName).tag(idx + 1)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 120, maxWidth: 170)
                }

                if prefs.popupPosition == .lastPosition {
                    Button(OmniL10n.tr("settings.clipboard.btn.resetPosition")) {
                        updatePrefs {
                            $0.savedRelativeWindowX = 0.5
                            $0.savedRelativeWindowY = 0.8
                            $0.windowWidth = OmniClipboardPreferences.defaultWindowWidth
                            $0.windowHeight = OmniClipboardPreferences.defaultWindowHeight
                        }
                    }
                    .controlSize(.small)
                }
            }

            Divider()

            HStack(spacing: 8) {
                Text(OmniL10n.tr("settings.clipboard.label.pinsPosition"))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                OmniSegmentedControl(
                    selection: Binding(
                        get: { prefs.pinsPosition },
                        set: { pos in updatePrefs { $0.pinsPosition = pos } }
                    ),
                    options: OmniClipboardPinsPosition.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("clipboard.pinsPos." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                .frame(minWidth: 150, idealWidth: 210, maxWidth: 240)
            }

            Divider()

            HStack(spacing: 8) {
                Text(OmniL10n.tr("settings.clipboard.label.menuIconStyle"))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                OmniSegmentedControl(
                    selection: Binding(
                        get: { prefs.menuIconStyle },
                        set: { style in updatePrefs { $0.menuIconStyle = style } }
                    ),
                    options: OmniClipboardMenuIconStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("clipboard.menuIcon." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                .frame(minWidth: 170, idealWidth: 230, maxWidth: 260)
            }

            Divider()

            HStack {
                Text(OmniL10n.tr("settings.clipboard.label.imageHeight"))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { prefs.imageMaxHeightPt },
                        set: { val in updatePrefs { $0.imageMaxHeightPt = val.rounded() } }
                    ),
                    in: 20...160,
                    step: 4,
                    accentColor: brandAccent
                )
                .frame(minWidth: 96, idealWidth: 145, maxWidth: 156)
                Text("\(Int(prefs.imageMaxHeightPt)) pt")
                    .font(.caption.monospacedDigit())
                    .frame(width: 44, alignment: .trailing)
            }

            Divider()

            HStack {
                Text(OmniL10n.tr("settings.clipboard.label.windowHeight"))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { prefs.windowHeight },
                        set: { val in updatePrefs { $0.windowHeight = val.rounded() } }
                    ),
                    in: 360...960,
                    step: 20,
                    accentColor: brandAccent
                )
                .frame(minWidth: 96, idealWidth: 145, maxWidth: 156)
                Text("\(Int(prefs.windowHeight)) pt")
                    .font(.caption.monospacedDigit())
                    .frame(width: 44, alignment: .trailing)
            }

            Divider()

            toggleRow("settings.clipboard.toggle.autoPreview", hintKey: "settings.clipboard.hint.autoPreview", isOn: Binding(
                get: { prefs.openPreviewAutomatically },
                set: { val in updatePrefs { $0.openPreviewAutomatically = val } }
            ))
            HStack {
                Text(OmniL10n.tr("settings.clipboard.label.previewDelay"))
                    .font(.system(size: 12))
                Spacer()
                Stepper(
                    "\(prefs.previewDelayMilliseconds) ms",
                    value: Binding(
                        get: { prefs.previewDelayMilliseconds },
                        set: { ms in updatePrefs { $0.previewDelayMilliseconds = max(0, min(10_000, ms)) } }
                    ),
                    in: 0...5000,
                    step: 50
                )
                .monospacedDigit()
            }
            .disabled(!prefs.openPreviewAutomatically)

            Divider()

            Picker(OmniL10n.tr("settings.clipboard.label.highlightStyle"), selection: Binding(
                get: { prefs.highlightStyle },
                set: { style in updatePrefs { $0.highlightStyle = style } }
            )) {
                ForEach(OmniClipboardHighlightStyle.allCases) { style in
                    Text(OmniL10n.tr("clipboard.highlight." + style.rawValue)).tag(style)
                }
            }
            .frame(maxWidth: 300, alignment: .leading)

            Picker(OmniL10n.tr("settings.clipboard.label.searchVisibility"), selection: Binding(
                get: { prefs.searchVisibility },
                set: { vis in updatePrefs { $0.searchVisibility = vis; $0.showSearchField = (vis != .hidden) } }
            )) {
                ForEach(OmniClipboardSearchVisibility.allCases) { vis in
                    Text(OmniL10n.tr("clipboard.searchVis." + vis.rawValue)).tag(vis)
                }
            }
            .frame(maxWidth: 300, alignment: .leading)

            Divider()

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 8)], alignment: .leading, spacing: 8) {
                simpleToggle("settings.clipboard.toggle.specialSymbols", binding: Binding(
                    get: { prefs.showSpecialSymbols },
                    set: { v in updatePrefs { $0.showSpecialSymbols = v } }
                ))
                simpleToggle("settings.clipboard.toggle.appIcons", binding: Binding(
                    get: { prefs.showApplicationIcons },
                    set: { v in updatePrefs { $0.showApplicationIcons = v } }
                ))
                simpleToggle("settings.clipboard.toggle.hexSwatch", binding: Binding(
                    get: { prefs.showHexColorSwatch },
                    set: { v in updatePrefs { $0.showHexColorSwatch = v } }
                ))
                simpleToggle("settings.clipboard.toggle.showTitle", binding: Binding(
                    get: { prefs.showTitleHeader },
                    set: { v in updatePrefs { $0.showTitleHeader = v } }
                ))
                simpleToggle("settings.clipboard.toggle.showFooter", binding: Binding(
                    get: { prefs.showFooterBar },
                    set: { v in updatePrefs { $0.showFooterBar = v } }
                ))
                simpleToggle("settings.clipboard.toggle.recentInMenuBar", binding: Binding(
                    get: { prefs.showRecentCopyInMenuBar },
                    set: { v in updatePrefs { $0.showRecentCopyInMenuBar = v } }
                ))
            }
        }
    }

    // MARK: 4. 三维忽略规则（应用 / 粘贴板类型 / 正则表达式）

    private var ignoreRulesCard: some View {
        card(title: OmniL10n.tr("settings.clipboard.card.ignore"), hintKey: "settings.clipboard.hint.ignore") {
            OmniSegmentedControl(
                selection: $ignoreSubTab,
                options: IgnoreSubTab.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("clipboard.ignoreTab." + $0.rawValue))
                },
                theme: scene.accentTheme
            )

            switch ignoreSubTab {
            case .apps:
                ignoreAppsSection
            case .types:
                ignorePasteboardTypesSection
            case .regexps:
                ignoreRegexpsSection
            }
        }
    }

    private var ignoreAppsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggleRow("settings.clipboard.toggle.whitelistMode", hintKey: "settings.clipboard.hint.whitelistMode", isOn: Binding(
                get: { prefs.ignoreAllAppsExceptListed },
                set: { val in updatePrefs { $0.ignoreAllAppsExceptListed = val } }
            ))

            if prefs.ignoredAppBundleIDs.isEmpty {
                Text(OmniL10n.tr("settings.clipboard.ignore.appsEmpty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 4) {
                    ForEach(prefs.ignoredAppBundleIDs, id: \.self) { bundleID in
                        HStack(spacing: 8) {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .frame(width: 16, height: 16)
                                Text(url.deletingPathExtension().lastPathComponent)
                                    .font(.system(size: 11.5, weight: .medium))
                                Text(bundleID)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            } else {
                                Image(systemName: "app.dashed")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Text(bundleID)
                                    .font(.system(size: 11.5).monospaced())
                            }
                            Spacer()
                            Button {
                                updatePrefs { $0.ignoredAppBundleIDs.removeAll { $0 == bundleID } }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 22)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }

            HStack(spacing: 8) {
                Button(OmniL10n.tr("settings.clipboard.btn.addApp")) {
                    pickApplicationForIgnoreList()
                }
                .controlSize(.small)

                Button(OmniL10n.tr("settings.clipboard.btn.resetDefaultApps")) {
                    updatePrefs { $0.ignoredAppBundleIDs = OmniClipboardPreferences.defaultIgnoredAppBundleIDs }
                }
                .controlSize(.small)
            }
        }
    }

    private var ignorePasteboardTypesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            toggleRow("settings.clipboard.toggle.ignoresRemote", hintKey: "settings.clipboard.hint.ignoresRemote", isOn: Binding(
                get: { prefs.ignoresRemoteClipboard },
                set: { val in updatePrefs { $0.ignoresRemoteClipboard = val } }
            ))

            VStack(spacing: 4) {
                ForEach(prefs.ignoredPasteboardTypes, id: \.self) { typeName in
                    HStack {
                        Text(typeName)
                            .font(.system(size: 11).monospaced())
                        Spacer()
                        Button {
                            updatePrefs { $0.ignoredPasteboardTypes.removeAll { $0 == typeName } }
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }

            HStack(spacing: 6) {
                TextField(OmniL10n.tr("settings.clipboard.placeholder.pasteboardType"), text: $newPasteboardTypeInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                Button(OmniL10n.tr("settings.clipboard.btn.addRule")) {
                    let trimmed = newPasteboardTypeInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    updatePrefs {
                        if !$0.ignoredPasteboardTypes.contains(trimmed) {
                            $0.ignoredPasteboardTypes.append(trimmed)
                        }
                    }
                    newPasteboardTypeInput = ""
                }
                .controlSize(.small)

                Button(OmniL10n.tr("settings.clipboard.btn.resetDefaultTypes")) {
                    updatePrefs { $0.ignoredPasteboardTypes = OmniClipboardPreferences.defaultIgnoredPasteboardTypes }
                }
                .controlSize(.small)
            }
        }
    }

    private var ignoreRegexpsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if prefs.ignoredRegexPatterns.isEmpty {
                Text(OmniL10n.tr("settings.clipboard.ignore.regexEmpty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 4) {
                    ForEach(prefs.ignoredRegexPatterns, id: \.self) { pattern in
                        HStack {
                            Text(pattern)
                                .font(.system(size: 11).monospaced())
                            Spacer()
                            Button {
                                updatePrefs { $0.ignoredRegexPatterns.removeAll { $0 == pattern } }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 22)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }

            HStack(spacing: 6) {
                TextField(OmniL10n.tr("settings.clipboard.placeholder.regex"), text: $newRegexInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                Button(OmniL10n.tr("settings.clipboard.btn.addRule")) {
                    let trimmed = newRegexInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    guard (try? NSRegularExpression(pattern: trimmed)) != nil else {
                        regexValidationError = true
                        return
                    }
                    regexValidationError = false
                    updatePrefs {
                        if !$0.ignoredRegexPatterns.contains(trimmed) {
                            $0.ignoredRegexPatterns.append(trimmed)
                        }
                    }
                    newRegexInput = ""
                }
                .controlSize(.small)
            }
            if regexValidationError {
                Text(OmniL10n.tr("settings.clipboard.ignore.regexInvalid"))
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: 5. 高级监听与清空策略

    private var advancedAndClearCard: some View {
        card(title: OmniL10n.tr("settings.clipboard.card.advanced"), hintKey: "settings.clipboard.hint.advanced") {
            HStack(spacing: 12) {
                Toggle(OmniL10n.tr("settings.clipboard.toggle.pauseRecording"), isOn: Binding(
                    get: { viewModel.isClipboardPaused },
                    set: { _ in viewModel.onToggleClipboardPaused() }
                ))
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))

                Spacer()

                Button(OmniL10n.tr("settings.clipboard.btn.ignoreNextOnly")) {
                    viewModel.onToggleClipboardIgnoreNextOnly()
                }
                .controlSize(.small)
            }
            Divider()
            toggleRow("settings.clipboard.toggle.clearOnQuit", hintKey: "settings.clipboard.hint.clearOnQuit", isOn: Binding(
                get: { prefs.clearOnQuit },
                set: { val in updatePrefs { $0.clearOnQuit = val } }
            ))
            Divider()
            toggleRow("settings.clipboard.toggle.clearSystemClipboard", hintKey: "settings.clipboard.hint.clearSystemClipboard", isOn: Binding(
                get: { prefs.clearSystemClipboardOnClear },
                set: { val in updatePrefs { $0.clearSystemClipboardOnClear = val } }
            ))
            Divider()
            toggleRow("settings.clipboard.toggle.suppressClearAlert", hintKey: "settings.clipboard.hint.suppressClearAlert", isOn: Binding(
                get: { prefs.suppressClearAlert },
                set: { val in updatePrefs { $0.suppressClearAlert = val } }
            ))
            Divider()
            HStack(spacing: 8) {
                Button(OmniL10n.tr("console.clipboard.clearUnpinned")) {
                    viewModel.onClearClipboardEntries(true)
                }
                .controlSize(.small)
                Button(OmniL10n.tr("clipboard.panel.clearAll"), role: .destructive) {
                    viewModel.onClearClipboardEntries(false)
                }
                .controlSize(.small)
                Spacer()
            }
        }
    }

    // MARK: - 辅助组件

    private func pickApplicationForIgnoreList() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let appURL = panel.url,
              let bundle = Bundle(path: appURL.path),
              let bundleID = bundle.bundleIdentifier else {
            return
        }
        updatePrefs {
            if !$0.ignoredAppBundleIDs.contains(bundleID) {
                $0.ignoredAppBundleIDs.append(bundleID)
            }
        }
    }

    private func localShortcutRow(
        titleKey: String,
        combo: OmniHotKeyCombo?,
        onChange: @escaping @MainActor (OmniHotKeyCombo?) -> Void
    ) -> some View {
        HStack {
            Text(OmniL10n.tr(titleKey))
                .font(.system(size: 12))
            Spacer()
            OmniHotKeyRecorderButton(combo: combo, onChanged: onChange)
        }
    }

    private func toggleRow(_ titleKey: String, hintKey: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(OmniL10n.tr(titleKey), isOn: isOn)
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            Text(OmniL10n.tr(hintKey))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func simpleToggle(_ titleKey: String, binding: Binding<Bool>) -> some View {
        Toggle(OmniL10n.tr(titleKey), isOn: binding)
            .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            .font(.system(size: 12))
    }

    private func card<Content: View>(
        title: String,
        hintKey: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                if let hintKey {
                    Text(OmniL10n.tr(hintKey))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: 12)
    }
}
#endif
