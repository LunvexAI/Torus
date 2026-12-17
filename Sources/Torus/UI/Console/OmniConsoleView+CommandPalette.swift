import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI

extension OmniConsoleView {
    // MARK: - 顶部智能情境快捷切换芯片条
    var smartSceneQuickSwitchBar: some View {
        let dark = (colorScheme == .dark)
        let inactiveInk = OmniDesign.readableGlassInk(colorScheme: colorScheme)
        return OmniGlassControlGroup(spacing: 5) {
            HStack(spacing: 5) {
                ForEach(OmniSceneProfile.allCases) { profile in
                    let isActive = (scene.activeSceneProfile == profile)
                    let activeInk = OmniDesign.readableGlassInk(colorScheme: colorScheme, accentTint: brandAccent)
                    Button {
                        viewModel.onApplySceneProfile(profile)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: sceneProfileSymbol(profile))
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(OmniL10n.tr("profile." + profile.rawValue))
                                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .foregroundStyle(isActive ? activeInk : inactiveInk)
                        .omniGlassCapsule(
                            tint: isActive ? brandAccent.opacity(dark ? 0.28 : 0.16) : (dark ? Color.white.opacity(0.05) : Color.black.opacity(0.045)),
                            interactive: true,
                            fallbackFillOpacity: isActive ? 0.14 : 0.06
                        )
                        .omniHoverInteractive(isCapsule: true)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 4)

                Button {
                    viewModel.navigateToSettings(
                        channel: .automationAndAI,
                        segmentID: OmniSettingsAutomationAISegment.scenesAndRules.rawValue
                    )
                    viewModel.onOpenSettingsWindow(.automationAndAI)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "bolt.badge.a")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(OmniL10n.tr("console.sceneBar.automation"))
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .foregroundStyle(inactiveInk.opacity(0.84))
                    .omniGlassCapsule(
                        tint: dark ? Color.white.opacity(0.05) : Color.black.opacity(0.045),
                        interactive: true,
                        fallbackFillOpacity: 0.06
                    )
                    .omniHoverInteractive(isCapsule: true)
                }
                .buttonStyle(.plain)
                .help(OmniL10n.tr("settings.automation.sectionTitle"))
            }
        }
        .padding(.horizontal, 2)
    }

    private func sceneProfileSymbol(_ profile: OmniSceneProfile) -> String {
        switch profile {
        case .desk: return "desktopcomputer"
        case .batterySaver: return "leaf.fill"
        case .presentation: return "person.2.wave.2.fill"
        }
    }

    // MARK: - 控制台内 ⌘K 快捷命令抽屉
    var commandPaletteDrawer: some View {
        let catalog = OmniCommandPaletteEngine.buildCatalog(
            scene: scene,
            snippets: viewModel.clipboardSnippets,
            aiAvailable: viewModel.appleIntelligenceStatus.isAvailable,
            windows: viewModel.commandPaletteWindows
        )
        let matches = OmniCommandPaletteEngine.search(query: commandQuery, in: catalog, limit: 6)
        let clampedHighlight = matches.isEmpty ? 0 : min(highlightedCommandIndex, matches.count - 1)
        let trimmedQuery = commandQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: viewModel.appleIntelligenceStatus.isAvailable ? "sparkles" : "magnifyingglass")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(brandAccent)

                TextField(OmniL10n.tr("console.cmd.placeholder"), text: $commandQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($isCommandInputFocused)
                    .onSubmit {
                        if let first = matches[safe: clampedHighlight] {
                            executeAndCloseCommandPalette(first.action)
                        } else if !trimmedQuery.isEmpty {
                            triggerAICommandParsing(query: trimmedQuery)
                        }
                    }
                    .onKeyPress(.upArrow) {
                        highlightedCommandIndex = max(0, clampedHighlight - 1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        if !matches.isEmpty {
                            highlightedCommandIndex = min(matches.count - 1, clampedHighlight + 1)
                        }
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        closeCommandPalette()
                        return .handled
                    }

                if !commandQuery.isEmpty {
                    Button {
                        commandQuery = ""
                        highlightedCommandIndex = 0
                        aiCommandPreviewActions = []
                        aiCommandPreviewSummary = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    closeCommandPalette()
                } label: {
                    Text("Esc")
                        .font(.system(size: 9.5, weight: .semibold).monospaced())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.09) : Color.white.opacity(0.86))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(brandAccent.opacity(0.45), lineWidth: 1.0)
            )

            if !matches.isEmpty {
                VStack(spacing: 3) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { idx, item in
                        let isHighlighted = (idx == clampedHighlight)
                        Button {
                            executeAndCloseCommandPalette(item.action)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.symbolName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(isHighlighted ? brandAccent : .secondary)
                                    .frame(width: 18)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 11.5, weight: isHighlighted ? .semibold : .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if !item.subtitle.isEmpty {
                                        Text(item.subtitle)
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 4)
                                Text(OmniL10n.tr("cmd.category." + item.category.rawValue))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(isHighlighted ? brandAccent.opacity(0.16) : Color.primary.opacity(0.07))
                                    .foregroundStyle(isHighlighted ? brandAccent : .secondary)
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isHighlighted ? brandAccent.opacity(colorScheme == .dark ? 0.16 : 0.10) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !trimmedQuery.isEmpty && (matches.isEmpty || trimmedQuery.count >= 4) {
                HStack(spacing: 8) {
                    Button {
                        triggerAICommandParsing(query: trimmedQuery)
                    } label: {
                        HStack(spacing: 5) {
                            if isParsingAICommand {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: viewModel.appleIntelligenceStatus.isAvailable ? "sparkles" : "wand.and.stars")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(OmniL10n.tr(
                                viewModel.appleIntelligenceStatus.isAvailable
                                    ? "console.cmd.parseWithAppleIntelligence"
                                    : "console.cmd.parseNaturalLanguage"
                            ))
                            .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(brandAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(brandAccent.opacity(0.12))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isParsingAICommand)

                    if let summary = aiCommandPreviewSummary, !aiCommandPreviewActions.isEmpty {
                        Text(summary)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if !aiCommandPreviewActions.isEmpty {
                        Button(OmniL10n.tr("console.cmd.executePlan")) {
                            let pending = aiCommandPreviewActions
                            closeCommandPalette()
                            for act in pending {
                                viewModel.onExecuteCommandAction(act)
                            }
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        .controlSize(.mini)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.03))
        .onAppear {
            #if canImport(AppKit)
            viewModel.commandPaletteWindows = OmniWindowManagerController.listSwitchableWindows()
            #endif
        }
        .onChange(of: commandQuery) { _, _ in
            highlightedCommandIndex = 0
            aiCommandPreviewActions = []
            aiCommandPreviewSummary = nil
        }
    }

    func closeCommandPalette() {
        isCommandPalettePresented = false
        isCommandInputFocused = false
        commandQuery = ""
        highlightedCommandIndex = 0
        aiCommandPreviewActions = []
        aiCommandPreviewSummary = nil
    }

    private func executeAndCloseCommandPalette(_ action: OmniCommandAction) {
        closeCommandPalette()
        viewModel.onExecuteCommandAction(action)
    }

    private func triggerAICommandParsing(query: String) {
        guard !isParsingAICommand else { return }
        isParsingAICommand = true
        Task { @MainActor in
            let result = await viewModel.onParseAICommandQuery(query)
            isParsingAICommand = false
            if result.actions.count == 1, let single = result.actions.first {
                executeAndCloseCommandPalette(single)
            } else if !result.actions.isEmpty {
                aiCommandPreviewActions = result.actions
                aiCommandPreviewSummary = result.summary ?? OmniL10n.trFormat("console.cmd.parsedActionsCount", result.actions.count)
            } else {
                viewModel.showToast(OmniL10n.tr("console.cmd.noMatchedIntent"))
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
#endif
