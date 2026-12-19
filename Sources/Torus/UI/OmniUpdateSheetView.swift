import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

/// 应用内三阶段检查更新弹窗：
/// 1. 发现新版本（真实应用图标 + 更新日志 + 跳过 / 稍后 / 安装更新）
/// 2. 下载与校验中（紧凑进度条窗口 + 取消）
/// 3. 准备就绪（"可以开始安装了" + 「安装并重启应用」主按钮）
@MainActor
public struct OmniUpdateSheetView: View {
    @ObservedObject var viewModel: OmniConsoleViewModel
    var onClose: () -> Void
    @ObservedObject private var updater = OmniUpdaterController.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(viewModel: OmniConsoleViewModel, onClose: @escaping () -> Void = {}) {
        self.viewModel = viewModel
        self.onClose = onClose
    }

    private var brandAccent: Color {
        OmniDesign.accent(
            for: viewModel.scene.accentTheme,
            visualTheme: viewModel.scene.visualTheme,
            colorScheme: colorScheme
        )
    }

    private var isCompactProgressOrReadyStage: Bool {
        guard updater.availableUpdate != nil else { return false }
        switch updater.downloadState {
        case .downloading, .verifying, .readyToInstall, .installing:
            return true
        case .idle, .failed:
            return false
        }
    }

    public var body: some View {
        let usesCrystalDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: viewModel.scene.panelBackdropStyle,
            reduceTransparency: reduceTransparency
        )
        return Group {
            if let update = updater.availableUpdate {
                if isCompactProgressOrReadyStage {
                    compactProgressOrReadyView(update: update)
                } else {
                    promptDetailsView(update: update)
                }
            } else {
                emptyUpToDateSection
            }
        }
        .background {
            OmniSettingsWindowCanvas(
                theme: viewModel.scene.accentTheme,
                visualTheme: viewModel.scene.visualTheme,
                backdropStyle: viewModel.scene.panelBackdropStyle,
                glassIntensity: viewModel.scene.liquidGlassIntensity
            )
            .ignoresSafeArea()
        }
        .environment(\.omniVisualTheme, viewModel.scene.visualTheme)
        .environment(\.omniLiquidGlassIntensity, viewModel.scene.liquidGlassIntensity)
        .environment(\.omniPanelBackdropStyle, viewModel.scene.panelBackdropStyle)
        .preferredColorScheme(usesCrystalDarkGlass ? .dark : nil)
        .tint(brandAccent)
    }

    // MARK: - 阶段一：新版本发布详情提示窗

    private func promptDetailsView(update: OmniAvailableUpdateInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                appIconBadge(size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(OmniL10n.tr("updater.sheet.newVersionHeadline"))
                        .font(.system(size: 16, weight: .bold))
                    Text(
                        OmniL10n.trFormat(
                            "updater.sheet.versionSummaryFormat",
                            update.latestVersion,
                            updater.currentVersion
                        )
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            releaseNotesBox(notes: update.releaseNotes)
            mirrorRow
            failedBannerIfNeeded(update: update)

            Toggle(
                OmniL10n.tr("updater.sheet.autoCheckToggle"),
                isOn: Binding(
                    get: { viewModel.scene.autoCheckUpdatesEnabled },
                    set: { viewModel.onUpdateAutoCheckUpdates($0) }
                )
            )
            .toggleStyle(.checkbox)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)

            OmniGlassControlGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Button(OmniL10n.tr("updater.sheet.skipVersion")) {
                        viewModel.onSkipUpdateVersion()
                        onClose()
                    }
                    .controlSize(.regular)
                    .omniGlassActionButton(prominent: false)

                    Spacer()

                    Button(OmniL10n.tr("updater.sheet.later")) {
                        onClose()
                    }
                    .controlSize(.regular)
                    .omniGlassActionButton(prominent: false)

                    Button(OmniL10n.tr(update.dmgDownloadURL != nil ? "updater.sheet.installNow" : "settings.updater.btn.viewRelease")) {
                        if update.dmgDownloadURL != nil {
                            viewModel.onStartInAppUpdateInstall()
                        } else {
                            updater.openDownload(url: update.releaseURL, mirror: .direct)
                        }
                    }
                    .omniGlassActionButton(prominent: true, tint: brandAccent)
                    .controlSize(.regular)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, 18)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 阶段二 & 三：紧凑进度下载 -> 校验 -> 可以开始安装并重启应用

    private func compactProgressOrReadyView(update: OmniAvailableUpdateInfo) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Text(OmniL10n.tr("updater.sheet.updatingTitle"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.top, 9)
            .padding(.bottom, 9)

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    appIconBadge(size: 56)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(compactHeadlineText)
                            .font(.system(size: 14.5, weight: .bold))
                            .lineLimit(1)

                        compactProgressBarSection
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                OmniGlassControlGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        Spacer()
                        switch updater.downloadState {
                        case .downloading, .verifying:
                            Button(OmniL10n.tr("console.drill.wifi.btn.cancel")) {
                                updater.cancelInAppDownload()
                            }
                            .controlSize(.regular)
                            .omniGlassActionButton(prominent: false)
                        case .readyToInstall:
                            Button(OmniL10n.tr("updater.sheet.later")) {
                                onClose()
                            }
                            .controlSize(.regular)
                            .omniGlassActionButton(prominent: false)

                            Button(OmniL10n.tr("updater.sheet.installAndRelaunch")) {
                                updater.installPreparedUpdateAndRelaunch()
                            }
                            .omniGlassActionButton(prominent: true, tint: brandAccent)
                            .controlSize(.regular)
                        case .installing:
                            Button(OmniL10n.tr("updater.sheet.installAndRelaunch")) {}
                                .omniGlassActionButton(prominent: true, tint: brandAccent)
                                .controlSize(.regular)
                                .disabled(true)
                        case .idle, .failed:
                            EmptyView()
                        }
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var compactHeadlineText: String {
        switch updater.downloadState {
        case .downloading:
            return OmniL10n.tr("updater.sheet.downloading")
        case .verifying:
            return OmniL10n.tr("updater.sheet.verifying")
        case .readyToInstall:
            return OmniL10n.tr("updater.sheet.readyToInstallTitle")
        case .installing:
            return OmniL10n.tr("updater.sheet.installing")
        case .idle, .failed:
            return ""
        }
    }

    @ViewBuilder
    private var compactProgressBarSection: some View {
        switch updater.downloadState {
        case .downloading(let progress, let received, let total):
            VStack(alignment: .leading, spacing: 4) {
                if total > 0 {
                    ProgressView(value: min(1.0, max(0.0, progress)), total: 1.0)
                        .progressViewStyle(.linear)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                }
                HStack {
                    if total > 0 {
                        Text("\(formatBytes(received)) / \(formatBytes(total))")
                            .monospacedDigit()
                        Spacer()
                        Text("\(Int((min(1.0, max(0.0, progress)) * 100).rounded()))%")
                            .monospacedDigit()
                    } else if received > 0 {
                        Text(formatBytes(received))
                            .monospacedDigit()
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        case .verifying:
            ProgressView()
                .progressViewStyle(.linear)
        case .readyToInstall, .installing:
            ProgressView(value: 1.0, total: 1.0)
                .progressViewStyle(.linear)
        case .idle, .failed:
            EmptyView()
        }
    }

    // MARK: - 公共组件

    @ViewBuilder
    private func appIconBadge(size: CGFloat) -> some View {
        #if canImport(AppKit)
        if let appIcon = NSApp.applicationIconImage {
            Image(nsImage: appIcon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        } else {
            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                .font(.system(size: size * 0.72, weight: .semibold))
                .foregroundStyle(brandAccent)
                .frame(width: size, height: size)
        }
        #else
        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
            .font(.system(size: size * 0.72, weight: .semibold))
            .foregroundStyle(brandAccent)
            .frame(width: size, height: size)
        #endif
    }

    private func releaseNotesBox(notes: String?) -> some View {
        let raw = notes ?? OmniL10n.tr("updater.sheet.noNotes")
        return VStack(alignment: .leading, spacing: 6) {
            Text(OmniL10n.tr("updater.sheet.releaseNotesTitle"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView {
                formattedReleaseNotesText(raw)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.90))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(height: 150)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
            )
        }
    }

    private func formattedReleaseNotesText(_ raw: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            return Text(attributed)
        }
        return Text(raw)
    }

    private var mirrorRow: some View {
        HStack {
            Text(OmniL10n.tr("settings.updater.mirrorPicker"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            Picker("", selection: Binding(
                get: { viewModel.scene.preferredReleaseMirror },
                set: { viewModel.onUpdatePreferredReleaseMirror($0) }
            )) {
                ForEach(OmniReleaseMirror.allCases) { mirror in
                    Text(OmniL10n.tr("mirror." + mirror.rawValue)).tag(mirror)
                }
            }
            .labelsHidden()
            .frame(width: 220)
        }
    }

    @ViewBuilder
    private func failedBannerIfNeeded(update: OmniAvailableUpdateInfo) -> some View {
        if case .failed(let message) = updater.downloadState {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if let dmgURL = update.dmgDownloadURL {
                        Button(OmniL10n.tr("settings.updater.btn.downloadDMG")) {
                            updater.openDownload(url: dmgURL, mirror: viewModel.scene.preferredReleaseMirror)
                        }
                        .controlSize(.mini)
                    }
                    Button(OmniL10n.tr("settings.updater.btn.viewRelease")) {
                        updater.openDownload(url: update.releaseURL, mirror: .direct)
                    }
                    .controlSize(.mini)
                }
            }
            .padding(8)
            .background(Color.orange.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var emptyUpToDateSection: some View {
        HStack(spacing: 12) {
            appIconBadge(size: 36)
            Text(OmniL10n.trFormat("settings.updater.status.upToDate", updater.currentVersion))
                .font(.system(size: 13))
            Spacer()
            Button(OmniL10n.tr("updater.sheet.later")) {
                onClose()
            }
        }
        .padding(18)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
#endif
