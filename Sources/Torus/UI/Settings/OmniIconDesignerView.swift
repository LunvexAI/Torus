import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// 统一图标设计器：实时双景胶囊+Dock 预览、10 种零 I/O 状态模拟器、槽位回退诊断、以及 11 项自定义 Hex 调色板
@MainActor
public struct OmniIconDesignerView: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel
    @State private var scenario: OmniIconPreviewScenario = .live
    @State private var isDarkStage: Bool = true
    @Environment(\.colorScheme) private var colorScheme

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    private var scene: OmniSceneState { viewModel.scene }
    private var brandAccent: Color { OmniDesign.accent(for: scene.accentTheme, colorScheme: colorScheme) }
    private var previewScene: OmniSceneState { scenario.simulatedScene(base: scene) }

    public var body: some View {
        let simulated = previewScene
        let diagnosis = OmniIconSlotResolutionDiagnosis(scene: simulated)
        VStack(alignment: .leading, spacing: 12) {
            previewStageCard(simulated: simulated)
            scenarioPickerCard
            slotDiagnosisCard(diagnosis: diagnosis)
            customPaletteCard
        }
    }

    private func previewStageCard(simulated: OmniSceneState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(OmniL10n.tr("designer.stage.title"), systemImage: "paintbrush.pointed.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button(isDarkStage ? OmniL10n.tr("btn.lightBackground") : OmniL10n.tr("btn.darkBackground")) {
                    isDarkStage.toggle()
                }
                .omniGlassActionButton(prominent: false)
                .controlSize(.small)
            }

            HStack(spacing: 16) {
                let renderSize = CGSize(width: min(30.0, max(20.0, simulated.iconSizePt + 2.0)), height: min(30.0, max(20.0, simulated.iconSizePt + 2.0)))
                let activeCapsules = simulated.activeMenuBarCapsules
                let recentPreview: String? = simulated.clipboardPreferences.showRecentCopyInMenuBar
                    ? viewModel.clipboardEntries.first(where: { !$0.isPinned })?.displayTitle(showSpecialSymbols: simulated.clipboardPreferences.showSpecialSymbols)
                    : nil
                let trailingWidth = OmniWidgetRenderer.clipboardTrailingTextWidth(for: recentPreview)
                let stripLayout = OmniStatusBarStripLayout.compute(
                    activeCapsules: activeCapsules,
                    iconSizePt: renderSize.width,
                    barHeight: renderSize.height,
                    spacing: simulated.capsuleSpacingPreset,
                    clipboardTrailingTextWidthPt: trailingWidth
                )
                let layers = OmniWidgetRenderer.composeUnifiedMenuBarStrip(
                    layout: stripLayout,
                    iconPt: renderSize.width,
                    scale: 2.0,
                    scene: simulated,
                    isClipboardPaused: viewModel.isClipboardPaused,
                    clipboardIgnoresNextOnly: viewModel.clipboardIgnoresOnlyNextEvent,
                    clipboardRecentCopyText: recentPreview
                )
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isDarkStage ? Color(white: 0.11) : Color(white: 0.93))
                    HStack(spacing: 16) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            ZStack {
                                Image(nsImage: layers.templateImage)
                                    .renderingMode(.template)
                                    .foregroundStyle(isDarkStage ? Color.white : Color.black)
                                if let chrom = layers.chromaticImage {
                                    Image(nsImage: chrom)
                                }
                            }
                            .frame(minHeight: renderSize.height)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        Image(nsImage: OmniWidgetRenderer.renderDockIcon(scene: simulated, pixelSize: 44))
                            .resizable()
                            .frame(width: 40, height: 40)
                            .fixedSize()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, minHeight: 68)
            }

            Text(OmniL10n.tr("designer.stage.subtitle"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 10)
    }

    private var scenarioPickerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(OmniL10n.tr("designer.scenario.title"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], spacing: 6) {
                ForEach(OmniIconPreviewScenario.allCases) { item in
                    let isSelected = (scenario == item)
                    Button {
                        scenario = item
                    } label: {
                        Text(OmniL10n.tr("designer.scenario." + item.rawValue))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 6)
                            .background(isSelected ? brandAccent.opacity(0.18) : Color.primary.opacity(0.05))
                            .foregroundStyle(isSelected ? brandAccent : Color.primary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(isSelected ? brandAccent.opacity(0.45) : Color.clear, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 10)
    }

    private func slotDiagnosisCard(diagnosis: OmniIconSlotResolutionDiagnosis) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(OmniL10n.tr("designer.diagnosis.title"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            Divider()
            diagnosisRow(
                slotName: OmniL10n.tr("settings.subtopic.outerRing"),
                primary: outerTitle(diagnosis.outerPrimaryMetric),
                resolved: outerTitle(diagnosis.outerResolvedMetric),
                usedFallback: diagnosis.outerUsingFallback
            )
            diagnosisRow(
                slotName: OmniL10n.tr("settings.subtopic.centerSlot"),
                primary: centerTitle(diagnosis.centerPrimaryMetric),
                resolved: centerTitle(diagnosis.centerResolvedMetric),
                usedFallback: diagnosis.centerUsingFallback
            )
            diagnosisRow(
                slotName: OmniL10n.tr("settings.subtopic.baseIndicator"),
                primary: baseTitle(diagnosis.basePrimaryMetric),
                resolved: baseTitle(diagnosis.baseResolvedMetric),
                usedFallback: diagnosis.baseUsingFallback
            )
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 10)
    }

    private func diagnosisRow(slotName: String, primary: String, resolved: String, usedFallback: Bool) -> some View {
        HStack(spacing: 6) {
            Text(slotName)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if usedFallback {
                Text("\(primary) -> \(resolved)")
                    .font(.caption.monospacedDigit().weight(.medium))
                Text(OmniL10n.tr("designer.diagnosis.fallbackBadge"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.orange.opacity(0.16))
                    .foregroundStyle(.orange)
                    .clipShape(Capsule())
            } else {
                Text(resolved)
                    .font(.caption.monospacedDigit().weight(.medium))
            }
        }
    }

    private var customPaletteCard: some View {
        let colors = scene.customIconColors
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(OmniL10n.tr("designer.colors.title"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if colors.isCustomized {
                    Button(OmniL10n.tr("designer.colors.resetAll")) {
                        viewModel.onUpdateCustomIconColors(.empty)
                    }
                    .controlSize(.mini)
                }
            }
            Text(OmniL10n.tr("designer.colors.hint"))
                .font(.caption2)
                .foregroundStyle(.secondary)
            Divider()

            colorRow(titleKey: "designer.color.charging", defaultHex: "#30D158", value: colors.chargingHex) { next in
                var updated = colors; updated.chargingHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.lowBattery", defaultHex: "#FF453A", value: colors.lowBatteryHex) { next in
                var updated = colors; updated.lowBatteryHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.lowPower", defaultHex: "#FFD60A", value: colors.lowPowerHex) { next in
                var updated = colors; updated.lowPowerHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.awake", defaultHex: "#FF9F0A", value: colors.awakeHex) { next in
                var updated = colors; updated.awakeHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.discharging", defaultHex: "#FFFFFF", value: colors.dischargingHex) { next in
                var updated = colors; updated.dischargingHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.pluggedIn", defaultHex: "#32ADE6", value: colors.pluggedInHex) { next in
                var updated = colors; updated.pluggedInHex = next; viewModel.onUpdateCustomIconColors(updated)
                if next != nil { scenario = .normal }
            }
            colorRow(titleKey: "designer.color.btGlyph", defaultHex: "#0A84FF", value: colors.bluetoothGlyphHex) { next in
                var updated = colors; updated.bluetoothGlyphHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.btVolume", defaultHex: "#0A84FF", value: colors.bluetoothVolumeHex) { next in
                var updated = colors; updated.bluetoothVolumeHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
            colorRow(titleKey: "designer.color.airPodsLeft", defaultHex: "#0A84FF", value: colors.airPodsLeftHex) { next in
                var updated = colors; updated.airPodsLeftHex = next; viewModel.onUpdateCustomIconColors(updated)
                if next != nil { scenario = .airPodsSplit }
            }
            colorRow(titleKey: "designer.color.airPodsRight", defaultHex: "#FF9F0A", value: colors.airPodsRightHex) { next in
                var updated = colors; updated.airPodsRightHex = next; viewModel.onUpdateCustomIconColors(updated)
                if next != nil { scenario = .airPodsSplit }
            }
            colorRow(titleKey: "designer.color.panelSlider", defaultHex: "#10B981", value: colors.panelSliderHex) { next in
                var updated = colors; updated.panelSliderHex = next; viewModel.onUpdateCustomIconColors(updated)
            }
        }
        .padding(12)
        .omniGlassCard(cornerRadius: 10)
    }

    private func colorRow(
        titleKey: String,
        defaultHex: String,
        value: String?,
        onChange: @escaping @MainActor (String?) -> Void
    ) -> some View {
        let effectiveHex = value ?? defaultHex
        let comps = OmniHexColor.components(from: effectiveHex) ?? (red: 0.2, green: 0.8, blue: 0.4)
        let bindingColor = Binding<Color>(
            get: { Color(.sRGB, red: comps.red, green: comps.green, blue: comps.blue, opacity: 1.0) },
            set: { newColor in
                let ns = NSColor(newColor).usingColorSpace(.sRGB) ?? NSColor.systemGreen
                onChange(OmniHexColor.format(red: ns.redComponent, green: ns.greenComponent, blue: ns.blueComponent))
            }
        )
        return HStack(spacing: 8) {
            Text(OmniL10n.tr(titleKey))
                .font(.system(size: 12))
            Spacer()
            Text(value ?? OmniL10n.tr("designer.color.defaultTag"))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
            ColorPicker("", selection: bindingColor, supportsOpacity: false)
                .labelsHidden()
            if value != nil {
                Button(OmniL10n.tr("designer.color.clear")) {
                    onChange(nil)
                }
                .controlSize(.mini)
            }
        }
    }

    private func outerTitle(_ metric: OmniSlotMapping.OuterRingMetric) -> String {
        switch metric {
        case .batteryOrAwakeCountdown: return OmniL10n.tr("label.outer.batteryOrAwake")
        case .batteryOnly: return OmniL10n.tr("label.outer.battery")
        case .systemLoad: return OmniL10n.tr("label.outer.systemLoad")
        case .cpuLoad: return OmniL10n.tr("label.outer.cpuLoad")
        case .memoryUsage: return OmniL10n.tr("label.outer.memoryUsage")
        case .gpuLoad: return OmniL10n.tr("label.outer.gpuLoad")
        case .thermalLoad: return OmniL10n.tr("label.outer.thermalLoad")
        }
    }

    private func centerTitle(_ metric: OmniSlotMapping.CenterFocalMetric) -> String {
        switch metric {
        case .adaptiveNetworkOrAudioGlyph: return OmniL10n.tr("label.center.adaptive")
        case .inputSource: return OmniL10n.tr("label.center.inputSource")
        case .batteryPercentage: return OmniL10n.tr("label.center.battery")
        case .liveDownloadThroughput: return OmniL10n.tr("label.center.download")
        case .liveSystemWatts: return OmniL10n.tr("label.center.watts")
        }
    }

    private func baseTitle(_ metric: OmniSlotMapping.BaseIndicatorMetric) -> String {
        switch metric {
        case .masterVolume: return OmniL10n.tr("label.base.volume")
        case .externalDisplayBrightness: return OmniL10n.tr("label.base.brightness")
        case .wifiSignal: return OmniL10n.tr("label.base.wifiSignal")
        case .cpuLoad: return OmniL10n.tr("label.base.cpuLoad")
        case .memoryUsage: return OmniL10n.tr("label.base.memoryUsage")
        case .memoryPressure: return OmniL10n.tr("label.base.memoryPressure")
        case .gpuLoad: return OmniL10n.tr("label.base.gpuLoad")
        case .thermalLoad: return OmniL10n.tr("label.base.thermalLoad")
        case .networkDownload: return OmniL10n.tr("label.base.networkDownload")
        case .networkUpload: return OmniL10n.tr("label.base.networkUpload")
        case .hidden: return OmniL10n.tr("label.base.hidden")
        }
    }
}
#endif
