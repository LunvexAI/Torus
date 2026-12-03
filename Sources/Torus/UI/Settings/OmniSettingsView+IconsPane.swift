import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

// MARK: - 左侧分组侧栏设置：图标与胶囊分页
extension OmniSettingsView {
    // MARK: 1. 图标与胶囊（全量顺排渲染 + 左侧二级导航真锚点跳转与滚动同步）
    var iconsAndCapsulesSettingsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            anchorSection(.layoutAndCapsules) {
                iconLayoutAndCapsulesCards
            }
            anchorSection(.outerRing) {
                iconOuterRingCard
            }
            anchorSection(.centerSlot) {
                iconCenterSlotCard
            }
            anchorSection(.baseIndicator) {
                iconBaseIndicatorCard
            }
            anchorSection(.iconDesigner) {
                OmniIconDesignerView(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private func anchorSection<Content: View>(
        _ subtopic: IconSubtopic,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .id(subtopic)
        .background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: OmniSettingsSectionAnchorPreferenceKey.self,
                    value: [subtopic: geo.frame(in: .named("omniSettingsScroll")).minY]
                )
            }
        }
    }

    @ViewBuilder
    private var iconLayoutAndCapsulesCards: some View {
        settingsCard(title: OmniL10n.tr("settings.section.placement"), hintKey: "settings.hint.placement") {
            OmniSegmentedControl(
                selection: Binding(
                    get: { scene.iconPlacement },
                    set: { viewModel.onUpdateIconPlacement($0) }
                ),
                options: OmniIconPlacement.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("placement." + $0.rawValue))
                },
                theme: scene.accentTheme
            )
        }

        settingsCard(title: OmniL10n.tr("settings.section.iconSize"), hintKey: "settings.hint.iconSize") {
            HStack {
                Text(OmniL10n.tr("label.iconSizeRange"))
                    .font(.system(size: 12))
                Spacer()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { min(26.0, scene.iconSizePt) },
                        set: { viewModel.onUpdateIconSize($0.rounded()) }
                    ),
                    in: 16...26,
                    step: 1,
                    accentColor: brandAccent
                )
                .frame(width: 160)
                Text("\(Int(min(26.0, scene.iconSizePt))) pt")
                    .font(.caption.monospacedDigit())
                    .frame(width: 40, alignment: .trailing)
            }
            Divider()
            OmniSegmentedControl(
                selection: Binding(
                    get: { scene.ringStrokeStyle },
                    set: { viewModel.onUpdateRingStrokeStyle($0) }
                ),
                options: OmniRingStrokeStyle.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("ringStroke." + $0.rawValue))
                },
                theme: scene.accentTheme
            )
            settingsHint("settings.hint.ringStroke")
        }

        settingsCard(title: OmniL10n.tr("settings.section.multiCapsule"), hintKey: "settings.hint.multiCapsule") {
            let stripLayout = OmniStatusBarStripLayout.compute(
                activeCapsules: scene.activeMenuBarCapsules,
                iconSizePt: min(26.0, scene.iconSizePt),
                barHeight: min(26.0, scene.iconSizePt),
                spacing: scene.capsuleSpacingPreset
            )
            let widthRisk = OmniStatusBarStripLayout.notchOverlapRisk(totalWidthPt: stripLayout.totalWidth)
            let widthTint: Color = {
                switch widthRisk {
                case .safe: return brandAccent
                case .caution: return .orange
                case .high: return .red
                }
            }()

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(OmniL10n.tr("settings.label.capsulePresets"))
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    ForEach(OmniCapsulePreset.allCases) { preset in
                        Button(OmniL10n.tr("capsulePreset." + preset.rawValue)) {
                            viewModel.onApplyCapsulePreset(preset)
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: false)
                    }
                }
                HStack(spacing: 6) {
                    Image(systemName: widthRisk == .safe ? "checkmark.circle" : "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(widthTint)
                    Text(
                        OmniL10n.trFormat(
                            "settings.multiCapsule.widthStatus." + widthRisk.rawValue,
                            Int(stripLayout.totalWidth.rounded())
                        )
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(widthRisk == .safe ? AnyShapeStyle(.secondary) : AnyShapeStyle(widthTint))
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(widthTint.opacity(colorScheme == .dark ? 0.14 : 0.08))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            Divider()
            let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(OmniMenuBarCapsuleKind.optionalKinds) { kind in
                    multiCapsuleSettingTile(kind)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                Text(OmniL10n.tr("settings.label.capsuleSpacing"))
                    .font(.system(size: 12))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.capsuleSpacingPreset },
                        set: { viewModel.onUpdateCapsuleSpacingPreset($0) }
                    ),
                    options: OmniCapsuleSpacingPreset.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("capsuleSpacing." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                settingsHint("settings.hint.capsuleSpacing")
            }
        }

        settingsCard(title: OmniL10n.tr("settings.section.localPlugin"), hintKey: "settings.hint.localPlugin") {
            HStack(spacing: 8) {
                let diagIcon: String = {
                    switch viewModel.localPluginDiagnostic {
                    case .loaded:
                        return "doc.badge.gearshape.fill"
                    case .invalidJSON, .exceededMaxSize:
                        return "exclamationmark.triangle.fill"
                    case .blockedUnsafePath:
                        return "shield.lefthalf.filled.trianglebadge.exclamationmark"
                    case .directoryEmpty, nil:
                        return scene.localPluginSnapshot != nil ? "doc.badge.gearshape.fill" : "doc.badge.gearshape"
                    }
                }()
                let diagTint: Color = {
                    switch viewModel.localPluginDiagnostic {
                    case .loaded:
                        return brandAccent
                    case .invalidJSON, .exceededMaxSize:
                        return .orange
                    case .blockedUnsafePath:
                        return .red
                    case .directoryEmpty, nil:
                        return scene.localPluginSnapshot != nil ? brandAccent : Color.secondary
                    }
                }()
                Image(systemName: diagIcon)
                    .foregroundStyle(diagTint)
                VStack(alignment: .leading, spacing: 2) {
                    switch viewModel.localPluginDiagnostic {
                    case .loaded(let activeName, let totalDetected):
                        if let snap = scene.localPluginSnapshot {
                            Text(OmniL10n.trFormat("settings.plugin.diag.loadedCount", activeName, snap.topLabel, snap.bottomValue, totalDetected))
                                .font(.system(size: 11.5, weight: .semibold))
                        } else {
                            Text(OmniL10n.trFormat("settings.plugin.loadedFormat", activeName, "--", "--"))
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                    case .invalidJSON(let folder):
                        Text(OmniL10n.trFormat("settings.plugin.diag.invalidJSON", folder))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.orange)
                    case .exceededMaxSize(let folder):
                        Text(OmniL10n.trFormat("settings.plugin.diag.exceededMaxSize", folder))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.orange)
                    case .blockedUnsafePath(let folder):
                        Text(OmniL10n.trFormat("settings.plugin.diag.blockedUnsafePath", folder))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.red)
                    case .directoryEmpty, nil:
                        if let snap = scene.localPluginSnapshot {
                            Text(OmniL10n.trFormat("settings.plugin.loadedFormat", snap.pluginName, snap.topLabel, snap.bottomValue))
                                .font(.system(size: 11.5, weight: .semibold))
                        } else {
                            Text(OmniL10n.tr("settings.plugin.notLoaded"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("~/Library/Application Support/Torus/IconPlugins")
                        .font(.system(size: 10).monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                Button(OmniL10n.tr("settings.plugin.btn.installSample")) {
                    viewModel.onInstallSampleIconPlugin()
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: false)

                Button(OmniL10n.tr("settings.plugin.btn.openFolder")) {
                    viewModel.onOpenLocalPluginFolder()
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: false)

                Button(OmniL10n.tr("settings.plugin.btn.reload")) {
                    viewModel.onReloadLocalIconPlugins()
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: scene.showsPluginCapsule)
                Spacer()
            }
            settingsHint("settings.plugin.securityHint")
        }
    }

    @ViewBuilder
    private func multiCapsuleSettingTile(_ kind: OmniMenuBarCapsuleKind) -> some View {
        let enabled = scene.isCapsuleEnabled(kind)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                capsuleBadgeView(for: kind, highlighted: enabled)
                Text(OmniL10n.tr("capsule.title." + kind.rawValue))
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { scene.isCapsuleEnabled(kind) },
                        set: { viewModel.onUpdateCapsuleEnabled(kind, $0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            }
            Text(OmniL10n.tr("capsule.hint." + kind.rawValue))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(enabled ? brandAccent.opacity(colorScheme == .dark ? 0.14 : 0.08) : Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(enabled ? brandAccent.opacity(0.36) : Color.primary.opacity(0.08), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private func capsuleBadgeView(for kind: OmniMenuBarCapsuleKind, highlighted: Bool) -> some View {
        let fg: Color = highlighted ? brandAccent : .secondary
        let bg: Color = highlighted ? brandAccent.opacity(0.16) : Color.primary.opacity(0.08)
        Group {
            switch kind {
            case .cpu: Text("CPU")
            case .gpu: Text("GPU")
            case .memory: Text("RAM")
            case .network: Text("NET")
            case .temperature: Text("TEMP")
            case .fps: Text("FPS")
            case .disk: Text("SSD")
            case .power: Text("PWR")
            case .plugin: Text("JSON")
            case .clipboard:
                Image(systemName: "doc.on.clipboard")
            case .focusMic:
                Image(systemName: "mic.fill")
            case .vitals:
                Image(systemName: "gauge.with.dots.needle.33percent")
            case .primary:
                Image(systemName: "circle.dotted")
            }
        }
        .font(.system(size: 9, weight: .bold).monospaced())
        .foregroundStyle(fg)
        .padding(.horizontal, 5)
        .frame(height: 18)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    @ViewBuilder
    private var iconOuterRingCard: some View {
        settingsCard(title: OmniL10n.tr("settings.section.ringBattery"), hintKey: "settings.hint.ringBattery") {
            Picker(OmniL10n.tr("settings.icon.outerRing"), selection: Binding(
                get: { scene.outerRingSource },
                set: { viewModel.onUpdateOuterRingSource($0) }
            )) {
                Text(OmniL10n.tr("settings.icon.outerRing.battery")).tag(OmniOuterRingSource.systemBattery)
                Text(OmniL10n.tr("settings.icon.outerRing.airpods")).tag(OmniOuterRingSource.airPods)
            }
            settingsHint("settings.hint.outerRing")
            if scene.outerRingSource == .airPods {
                Divider()
                labeledToggle("settings.icon.toggle.airPodsDualSplit", hintKey: "settings.hint.airPodsDualSplit", isOn: Binding(
                    get: { scene.airPodsOuterRingDualSplit },
                    set: { viewModel.onUpdateAirPodsOuterRingDualSplit($0) }
                ))
            }
            Picker(OmniL10n.tr("settings.icon.outerRingMetric"), selection: Binding(
                get: { scene.slotMapping.outerRing },
                set: { metric in
                    var next = scene.slotMapping
                    next.outerRing = metric
                    viewModel.onSlotMappingChanged(next)
                }
            )) {
                ForEach(OmniSlotMapping.OuterRingMetric.allCases, id: \.self) { metric in
                    Text(outerRingMetricTitle(metric)).tag(metric)
                }
            }
            Picker(OmniL10n.tr("settings.slot.fallback"), selection: Binding(
                get: { scene.slotMapping.fallbackOuterRing },
                set: { value in
                    var next = scene.slotMapping
                    next.fallbackOuterRing = value
                    viewModel.onSlotMappingChanged(next)
                }
            )) {
                Text(OmniL10n.tr("settings.slot.fallback.none")).tag(Optional<OmniSlotMapping.OuterRingMetric>.none)
                ForEach(OmniSlotMapping.OuterRingMetric.allCases, id: \.self) { metric in
                    Text(outerRingMetricTitle(metric)).tag(Optional(metric))
                }
            }
            settingsHint("settings.hint.slotFallback")
            Divider()
            labeledToggle("toggle.statusArcColor", hintKey: "settings.hint.arcColor", isOn: Binding(
                get: { scene.usesStatusBasedArcColor },
                set: { viewModel.onUpdateUsesStatusBasedArcColor($0) }
            ))
            Divider()
            labeledToggle("settings.toggle.chargingAnimation", hintKey: "settings.hint.chargingAnimation", isOn: Binding(
                get: { scene.showsChargingAnimation },
                set: { viewModel.onUpdateShowsChargingAnimation($0) }
            ))
            Divider()
            labeledToggle("toggle.showBatteryPercentage", hintKey: "settings.hint.batteryNumber", isOn: Binding(
                get: { scene.showsBatteryPercentageInTopGap },
                set: { viewModel.onUpdateShowsBatteryPercentage($0) }
            ))
            Divider()
            labeledToggle("toggle.chargingBolt", hintKey: "settings.hint.chargingBolt", isOn: Binding(
                get: { scene.showsChargingBoltInTopGap },
                set: { viewModel.onUpdateShowsChargingBolt($0) }
            ))
            Divider()
            labeledToggle("settings.toggle.splitTopGapArc", hintKey: "settings.hint.splitTopGapArc", isOn: Binding(
                get: { scene.usesSplitArcForTopGap },
                set: { viewModel.onUpdateUsesSplitArcForTopGap($0) }
            ))
        }
    }

    @ViewBuilder
    private var iconCenterSlotCard: some View {
        settingsCard(title: OmniL10n.tr("settings.section.centerSlot"), hintKey: "settings.hint.centerSlot") {
            Picker(OmniL10n.tr("picker.centerSlot"), selection: Binding(
                get: { scene.slotMapping.centerFocal },
                set: { newFocal in
                    var next = scene.slotMapping
                    next.centerFocal = newFocal
                    viewModel.onSlotMappingChanged(next)
                }
            )) {
                Text(OmniL10n.tr("label.center.adaptive")).tag(OmniSlotMapping.CenterFocalMetric.adaptiveNetworkOrAudioGlyph)
                Text(OmniL10n.tr("label.center.inputSource")).tag(OmniSlotMapping.CenterFocalMetric.inputSource)
                Text(OmniL10n.tr("label.center.battery")).tag(OmniSlotMapping.CenterFocalMetric.batteryPercentage)
                Text(OmniL10n.tr("label.center.download")).tag(OmniSlotMapping.CenterFocalMetric.liveDownloadThroughput)
                Text(OmniL10n.tr("label.center.watts")).tag(OmniSlotMapping.CenterFocalMetric.liveSystemWatts)
            }
            Picker(OmniL10n.tr("settings.slot.fallback"), selection: Binding(
                get: { scene.slotMapping.fallbackCenterFocal },
                set: { value in
                    var next = scene.slotMapping
                    next.fallbackCenterFocal = value
                    viewModel.onSlotMappingChanged(next)
                }
            )) {
                Text(OmniL10n.tr("settings.slot.fallback.none")).tag(Optional<OmniSlotMapping.CenterFocalMetric>.none)
                Text(OmniL10n.tr("label.center.adaptive")).tag(Optional(OmniSlotMapping.CenterFocalMetric.adaptiveNetworkOrAudioGlyph))
                Text(OmniL10n.tr("label.center.inputSource")).tag(Optional(OmniSlotMapping.CenterFocalMetric.inputSource))
                Text(OmniL10n.tr("label.center.battery")).tag(Optional(OmniSlotMapping.CenterFocalMetric.batteryPercentage))
                Text(OmniL10n.tr("label.center.download")).tag(Optional(OmniSlotMapping.CenterFocalMetric.liveDownloadThroughput))
                Text(OmniL10n.tr("label.center.watts")).tag(Optional(OmniSlotMapping.CenterFocalMetric.liveSystemWatts))
            }
            Divider()
            HStack {
                Text(OmniL10n.tr("label.wifiIconSize"))
                    .font(.system(size: 12))
                Spacer()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { Double(scene.wifiIconScalePercent) },
                        set: { viewModel.onUpdateWiFiIconScale(Int($0.rounded())) }
                    ),
                    in: 100...180,
                    step: 10,
                    accentColor: brandAccent
                )
                .frame(width: 150)
                Text("\(scene.wifiIconScalePercent)%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 44, alignment: .trailing)
            }
            settingsHint("settings.hint.wifiIconSize")
            Divider()
            HStack {
                Text(OmniL10n.tr("label.btIconSize"))
                    .font(.system(size: 12))
                Spacer()
                OmniPrecisionSlider(
                    value: Binding(
                        get: { Double(scene.bluetoothIconScalePercent) },
                        set: { viewModel.onUpdateBluetoothIconScale(Int($0.rounded())) }
                    ),
                    in: 100...180,
                    step: 10,
                    accentColor: brandAccent
                )
                .frame(width: 150)
                Text("\(scene.bluetoothIconScalePercent)%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 44, alignment: .trailing)
            }
            settingsHint("settings.hint.btIconSize")
        }
    }

    @ViewBuilder
    private var iconBaseIndicatorCard: some View {
        let usesNetworkBase = scene.slotMapping.baseIndicator == .networkDownload
            || scene.slotMapping.baseIndicator == .networkUpload
            || scene.slotMapping.fallbackBaseIndicator == .networkDownload
            || scene.slotMapping.fallbackBaseIndicator == .networkUpload

        settingsCard(title: OmniL10n.tr("settings.section.volumeIndicator"), hintKey: "settings.hint.volumeIndicator") {
            OmniSegmentedControl(
                selection: Binding(
                    get: { scene.volumeIndicatorStyle },
                    set: { viewModel.onUpdateVolumeIndicatorStyle($0) }
                ),
                options: OmniVolumeIndicatorStyle.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("volStyle." + $0.rawValue))
                },
                theme: scene.accentTheme
            )
            Divider()
            Picker(OmniL10n.tr("picker.baseSlot"), selection: Binding(
                get: { scene.slotMapping.baseIndicator },
                set: { value in
                    var next = scene.slotMapping
                    next.baseIndicator = value
                    viewModel.onSlotMappingChanged(next)
                }
            )) {
                ForEach(OmniSlotMapping.BaseIndicatorMetric.allCases, id: \.self) { metric in
                    Text(baseIndicatorMetricTitle(metric)).tag(metric)
                }
            }
            Picker(OmniL10n.tr("settings.slot.fallback"), selection: Binding(
                get: { scene.slotMapping.fallbackBaseIndicator },
                set: { value in
                    var next = scene.slotMapping
                    next.fallbackBaseIndicator = value
                    viewModel.onSlotMappingChanged(next)
                }
            )) {
                Text(OmniL10n.tr("settings.slot.fallback.none")).tag(Optional<OmniSlotMapping.BaseIndicatorMetric>.none)
                ForEach(OmniSlotMapping.BaseIndicatorMetric.allCases, id: \.self) { metric in
                    Text(baseIndicatorMetricTitle(metric)).tag(Optional(metric))
                }
            }
            if usesNetworkBase {
                Divider()
                HStack {
                    Text(OmniL10n.tr("settings.base.label.networkCap"))
                        .font(.system(size: 12))
                    Spacer()
                    OmniPrecisionSlider(
                        value: Binding(
                            get: { scene.networkIndicatorCapMbps },
                            set: { viewModel.onUpdateNetworkIndicatorCapMbps($0.rounded()) }
                        ),
                        in: 10...1000,
                        step: 10,
                        accentColor: brandAccent
                    )
                    .frame(width: 150)
                    Text("\(Int(scene.networkIndicatorCapMbps)) Mbps")
                        .font(.caption.monospacedDigit())
                        .frame(width: 68, alignment: .trailing)
                }
                settingsHint("settings.hint.networkCap")
            }
            Divider()
            OmniSegmentedControl(
                selection: Binding(
                    get: { scene.dockBackgroundStyle },
                    set: { viewModel.onUpdateDockBackgroundStyle($0) }
                ),
                options: OmniDockBackgroundStyle.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("dockBg." + $0.rawValue))
                },
                theme: scene.accentTheme
            )
        }
    }

}
#endif
