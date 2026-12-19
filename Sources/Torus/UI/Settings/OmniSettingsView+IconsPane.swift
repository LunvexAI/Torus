import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

// MARK: - 左侧分组侧栏设置：频道 1 菜单栏与图标
extension OmniSettingsView {
    // MARK: 1. 菜单栏与图标（3 段式分段：主图标 / 多胶囊管理 / 色板与图鉴）
    var menuBarAndIconsSettingsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            OmniSegmentedControl(
                selection: $viewModel.selectedMenuBarSegment,
                options: OmniSettingsMenuBarSegment.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr($0.l10nKey))
                },
                theme: scene.accentTheme
            )

            switch viewModel.selectedMenuBarSegment {
            case .primaryIcon:
                LazyVStack(alignment: .leading, spacing: 12) {
                    primaryIconBasicCards
                    iconOuterRingCard
                    iconCenterSlotCard
                    iconBaseIndicatorCard
                }
            case .capsules:
                multiCapsuleSettingsCard
            case .paletteAndGuide:
                LazyVStack(alignment: .leading, spacing: 14) {
                    OmniIconDesignerView(viewModel: viewModel)
                    OmniIconGuideView(viewModel: viewModel)
                }
            }
        }
    }

    @ViewBuilder
    private var primaryIconBasicCards: some View {
        settingsCard(title: OmniL10n.tr("settings.section.primaryIconStyle"), hintKey: "settings.hint.primaryIconStyle") {
            HStack(alignment: .top, spacing: 10) {
                ForEach(OmniPrimaryIconStyle.allCases) { style in
                    primaryIconStyleCard(style)
                }
            }
        }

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
            if scene.iconPlacement != .dock {
                Divider()
                HStack(alignment: .center, spacing: 10) {
                    Text(OmniL10n.tr("settings.menuBarPosition.hint"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(OmniL10n.tr("settings.menuBarPosition.resetButton")) {
                        viewModel.onResetMenuBarPositionToRightmost()
                    }
                    .omniGlassActionButton(prominent: false)
                    .controlSize(.small)
                    .fixedSize()
                }
            }
        }

        settingsCard(title: OmniL10n.tr("settings.section.iconSize"), hintKey: "settings.hint.iconSize") {
            HStack {
                Text(OmniL10n.tr("label.iconSizeRange"))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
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
                .frame(minWidth: 96, idealWidth: 150, maxWidth: 160)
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
    }

    @ViewBuilder
    private var multiCapsuleSettingsCard: some View {
        settingsCard(title: OmniL10n.tr("settings.section.multiCapsule"), hintKey: "settings.hint.multiCapsule") {
            let stripLayout = OmniStatusBarStripLayout.compute(
                activeCapsules: scene.activeMenuBarCapsules,
                iconSizePt: min(26.0, scene.iconSizePt),
                barHeight: min(26.0, scene.iconSizePt),
                spacing: scene.capsuleSpacingPreset,
                primaryIconStyle: scene.primaryIconStyle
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
                OmniGlassControlGroup(spacing: 6) {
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
                }
                OmniGlassControlGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        Text(OmniL10n.tr("settings.panel.hover.perIconTitle"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(OmniL10n.tr("settings.multiCapsule.hoverEnableAll")) {
                            viewModel.onSetAllCapsulesHoverEnabled(true)
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: false)
                        Button(OmniL10n.tr("settings.multiCapsule.hoverDisableAll")) {
                            viewModel.onSetAllCapsulesHoverEnabled(false)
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

            menuBarCapsuleOrderSection
            Divider()

            primaryIconInteractionTile

            let columns = [GridItem(.adaptive(minimum: 225), spacing: 8)]
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(OmniMenuBarCapsuleKind.optionalKinds) { kind in
                    multiCapsuleSettingTile(kind)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text(OmniL10n.tr("settings.multiCapsule.hoverDelay.label"))
                    .font(.system(size: 12))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { OmniHoverPreviewPolicy.clampedOpenDelayMilliseconds(scene.hoverOpenDelayMs) },
                        set: { viewModel.onUpdateHoverOpenDelayMs($0) }
                    ),
                    options: OmniHoverPreviewPolicy.openDelayPresetMilliseconds.map { ms in
                        OmniSegmentedControl.Option(
                            value: ms,
                            title: OmniL10n.tr("settings.multiCapsule.hoverDelay.option\(ms)")
                        )
                    },
                    theme: scene.accentTheme
                )
            }
            labeledToggle(
                "settings.multiCapsule.hoverAutoDismiss.toggle",
                hintKey: "settings.multiCapsule.hoverAutoDismiss.hint",
                isOn: Binding(
                    get: { scene.hoverAutoDismissesOnMouseLeave },
                    set: { viewModel.onUpdateHoverAutoDismissesOnMouseLeave($0) }
                )
            )
            settingsHint("settings.hint.hoverExpand")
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
    }

    @ViewBuilder
    private var menuBarCapsuleOrderSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            OmniMenuBarCapsuleOrderEditor(viewModel: viewModel)

            labeledToggle(
                "settings.multiCapsule.toggle.notchAutoCollapse",
                hintKey: "settings.multiCapsule.hint.notchAutoCollapse",
                isOn: Binding(
                    get: { scene.autoCollapseCapsulesForNotch },
                    set: { viewModel.onUpdateAutoCollapseCapsulesForNotch($0) }
                )
            )
            if viewModel.notchCollapsedCapsuleCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "rectangle.compress.vertical")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                    Text(OmniL10n.trFormat("settings.multiCapsule.notchCollapsedNotice", viewModel.notchCollapsedCapsuleCount))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var primaryIconInteractionTile: some View {
        let hoverEnabled = scene.isHoverPreviewEnabled(for: .primary)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                capsuleBadgeView(for: .primary, highlighted: true)
                Text(OmniL10n.tr("capsule.title.primary"))
                    .font(.system(size: 12, weight: .semibold))
                Text(OmniL10n.tr("settings.multiCapsule.primaryAlwaysOnBadge"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(brandAccent.opacity(0.14))
                    .foregroundStyle(brandAccent)
                    .clipShape(Capsule())
                Spacer(minLength: 4)
                Text(OmniL10n.tr("settings.multiCapsule.hoverToggleLabel"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { hoverEnabled },
                        set: { viewModel.onUpdateCapsuleHoverEnabled(.primary, $0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            }
            Divider()
            HStack(spacing: 8) {
                Picker(OmniL10n.tr("picker.rightClickAction"), selection: Binding(
                    get: { scene.rightClickAction },
                    set: { viewModel.onUpdateRightClickAction($0) }
                )) {
                    ForEach(OmniRightClickAction.allCases) { action in
                        Text(OmniL10n.tr("rightClick." + action.rawValue)).tag(action)
                    }
                }
                .frame(maxWidth: 440, alignment: .leading)
                Spacer(minLength: 0)
            }
            Text(OmniL10n.tr("settings.hint.rightClickAction"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(brandAccent.opacity(colorScheme == .dark ? 0.13 : 0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(brandAccent.opacity(0.34), lineWidth: 0.85)
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private func multiCapsuleSettingTile(_ kind: OmniMenuBarCapsuleKind) -> some View {
        let enabled = scene.isCapsuleEnabled(kind)
        let hoverEnabled = scene.isHoverPreviewEnabled(for: kind)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                capsuleBadgeView(for: kind, highlighted: enabled)
                Text(OmniL10n.tr("capsule.title." + kind.rawValue))
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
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
            Divider()
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(OmniL10n.tr("settings.multiCapsule.hoverToggleLabel"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(enabled ? .primary : .secondary)
                    if !enabled {
                        Text(OmniL10n.tr("settings.multiCapsule.hoverInactiveHint"))
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                }
                Spacer(minLength: 4)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { hoverEnabled },
                        set: { viewModel.onUpdateCapsuleHoverEnabled(kind, $0) }
                    )
                )
                .labelsHidden()
                .controlSize(.mini)
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            }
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
    private func primaryIconStyleCard(_ style: OmniPrimaryIconStyle) -> some View {
        let selected = (scene.primaryIconStyle == style)
        let previewSize = CGSize(
            width: OmniStatusBarStripLayout.slotWidth(for: .primary, iconSizePt: 26, primaryIconStyle: style),
            height: 26
        )
        let previewScene: OmniSceneState = {
            var copy = scene
            copy.primaryIconStyle = style
            return copy
        }()
        let layers = OmniWidgetRenderer.renderAppKitLayers(size: previewSize, scale: 2.0, scene: previewScene)

        Button {
            viewModel.onUpdatePrimaryIconStyle(style)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(OmniL10n.tr("primaryIconStyle.\(style.rawValue).badge"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(selected ? brandAccent.opacity(0.16) : Color.primary.opacity(0.07))
                        .foregroundStyle(selected ? brandAccent : .secondary)
                        .clipShape(Capsule())
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13))
                        .foregroundStyle(selected ? brandAccent : .secondary.opacity(0.45))
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.045))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 0.75)
                        )
                    ZStack {
                        Image(nsImage: layers.templateImage)
                            .renderingMode(.template)
                            .foregroundStyle(colorScheme == .dark ? Color.white : Color(white: 0.12))
                        if let chrom = layers.chromaticImage {
                            Image(nsImage: chrom)
                        }
                    }
                    .frame(width: previewSize.width, height: previewSize.height)
                }
                .frame(height: 46)
                .frame(maxWidth: .infinity)

                Text(OmniL10n.tr("primaryIconStyle.\(style.rawValue).title"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(OmniL10n.tr("primaryIconStyle.\(style.rawValue).desc"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? brandAccent.opacity(colorScheme == .dark ? 0.14 : 0.08) : Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected ? brandAccent : Color.primary.opacity(0.10), lineWidth: selected ? 1.4 : 0.8)
                    .allowsHitTesting(false)
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    func capsuleBadgeView(for kind: OmniMenuBarCapsuleKind, highlighted: Bool) -> some View {
        OmniMenuBarCapsuleBadgeView(kind: kind, highlighted: highlighted, brandAccent: brandAccent)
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
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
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
                .frame(minWidth: 96, idealWidth: 145, maxWidth: 156)
                Text("\(scene.wifiIconScalePercent)%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 44, alignment: .trailing)
            }
            settingsHint("settings.hint.wifiIconSize")
            Divider()
            HStack {
                Text(OmniL10n.tr("label.btIconSize"))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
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
                .frame(minWidth: 96, idealWidth: 145, maxWidth: 156)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                    .frame(minWidth: 96, idealWidth: 145, maxWidth: 156)
                    Text("\(Int(scene.networkIndicatorCapMbps)) Mbps")
                        .font(.caption.monospacedDigit())
                        .frame(width: 68, alignment: .trailing)
                }
                settingsHint("settings.hint.networkCap")
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text(OmniL10n.tr("picker.dockBackground"))
                    .font(.system(size: 12, weight: .medium))

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(minimum: 84), spacing: 8), count: 4),
                    spacing: 8
                ) {
                    ForEach(OmniDockBackgroundStyle.allCases, id: \.self) { style in
                        let isSelected = (scene.dockBackgroundStyle == style)
                        Button {
                            viewModel.onUpdateDockBackgroundStyle(style)
                        } label: {
                            HStack(spacing: 6) {
                                dockBackgroundSwatch(style)
                                Text(OmniL10n.tr("dockBg." + style.rawValue))
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? brandAccent : Color.primary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.78)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6.5)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(
                                        isSelected
                                            ? brandAccent.opacity(colorScheme == .dark ? 0.18 : 0.12)
                                            : Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.04)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        isSelected
                                            ? brandAccent.opacity(0.85)
                                            : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08),
                                        lineWidth: isSelected ? 1.2 : 0.7
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                settingsHint("settings.hint.dockBackground")
            }
        }
    }

    /// 紧凑色块微缩标，零离屏渲染开销，清晰区分四种程序坞底座风格
    @ViewBuilder
    private func dockBackgroundSwatch(_ style: OmniDockBackgroundStyle) -> some View {
        let cornerRadius: CGFloat = 4
        switch style {
        case .brand:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.0, green: 0.663, blue: 1.0),
                            Color(red: 0.149, green: 0.447, blue: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7)
                )
        case .system:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white, Color(white: 0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.7)
                )
        case .dark:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color(red: 0.09, green: 0.09, blue: 0.11))
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7)
                )
        case .light:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.white)
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.20), lineWidth: 0.7)
                )
        }
    }

}

/// 菜单栏胶囊微缩识别徽章
struct OmniMenuBarCapsuleBadgeView: View {
    let kind: OmniMenuBarCapsuleKind
    let highlighted: Bool
    let brandAccent: Color

    var body: some View {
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
            case .nowPlaying:
                Image(systemName: "music.note")
            case .workBreak:
                Image(systemName: "cup.and.saucer.fill")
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
}

/// 菜单栏激活胶囊丝滑排序编辑器（顶部实时横向菜单栏预览条 + 下方纵向纯手势实时拖拽列表）
@MainActor
private struct OmniMenuBarCapsuleOrderEditor: View {
    @ObservedObject var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var liveOrder: [OmniMenuBarCapsuleKind] = []
    @State private var draggingKind: OmniMenuBarCapsuleKind? = nil
    @State private var draggingOffsetY: CGFloat = 0
    @State private var lastDragTranslationY: CGFloat = 0

    private let rowHeight: CGFloat = 32
    private let rowSpacing: CGFloat = 4
    private var rowStride: CGFloat { rowHeight + rowSpacing }

    private var activeSceneOrder: [OmniMenuBarCapsuleKind] {
        viewModel.scene.activeMenuBarCapsules
    }

    private var brandAccent: Color {
        OmniDesign.accent(
            for: viewModel.scene.accentTheme,
            visualTheme: viewModel.scene.visualTheme,
            colorScheme: colorScheme
        )
    }

    private var displayOrder: [OmniMenuBarCapsuleKind] {
        guard !liveOrder.isEmpty else { return activeSceneOrder }
        let activeSet = Set(activeSceneOrder)
        let filteredLive = liveOrder.filter { activeSet.contains($0) }
        if filteredLive.count == activeSceneOrder.count {
            return filteredLive
        }
        return activeSceneOrder
    }

    var body: some View {
        let currentOrder = displayOrder
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(OmniL10n.tr("settings.multiCapsule.order.title"))
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(OmniL10n.tr("settings.multiCapsule.order.hint"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                Button(OmniL10n.tr("settings.multiCapsule.order.reset")) {
                    draggingKind = nil
                    draggingOffsetY = 0
                    lastDragTranslationY = 0
                    viewModel.onResetMenuBarCapsuleOrder()
                }
                .controlSize(.mini)
                .omniGlassActionButton(prominent: false)
                .disabled(viewModel.scene.menuBarCapsuleOrder == OmniMenuBarCapsuleKind.defaultDisplayOrder)
            }

            // 上方：仿菜单栏实时横向顺序预览条（随下方拖拽实时弹簧换位）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(currentOrder, id: \.self) { kind in
                        let isDragged = (draggingKind == kind)
                        let isPrimary = (kind == .primary)
                        HStack(spacing: 4) {
                            OmniMenuBarCapsuleBadgeView(
                                kind: kind,
                                highlighted: isPrimary || isDragged,
                                brandAccent: brandAccent
                            )
                            Text(OmniL10n.tr("capsule.title." + kind.rawValue))
                                .font(.system(size: 10, weight: (isPrimary || isDragged) ? .semibold : .medium))
                                .foregroundStyle(isDragged ? brandAccent : Color.primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule()
                                .fill(
                                    isDragged
                                        ? brandAccent.opacity(colorScheme == .dark ? 0.24 : 0.16)
                                        : (isPrimary ? brandAccent.opacity(colorScheme == .dark ? 0.14 : 0.10) : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                )
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isDragged ? brandAccent.opacity(0.85) : (isPrimary ? brandAccent.opacity(0.35) : Color.primary.opacity(0.08)),
                                    lineWidth: isDragged ? 1.1 : 0.65
                                )
                        )
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
            }
            .background(
                Capsule()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07), lineWidth: 0.75)
                    .allowsHitTesting(false)
            )
            .animation(.spring(response: 0.24, dampingFraction: 0.82), value: currentOrder)

            // 下方：纵向纯手势流畅排序列表（零幽灵快照、不与横滑冲突）
            VStack(spacing: rowSpacing) {
                ForEach(Array(currentOrder.enumerated()), id: \.element) { idx, kind in
                    capsuleRow(kind, index: idx, total: currentOrder.count, currentOrder: currentOrder)
                }
            }
            .coordinateSpace(name: "omniCapsuleOrderList")
            .animation(.spring(response: 0.22, dampingFraction: 0.86), value: liveOrder)
        }
        .onAppear {
            if liveOrder != activeSceneOrder {
                liveOrder = activeSceneOrder
            }
        }
        .onChange(of: activeSceneOrder) { _, next in
            if draggingKind == nil {
                liveOrder = next
            }
        }
    }

    @ViewBuilder
    private func capsuleRow(
        _ kind: OmniMenuBarCapsuleKind,
        index: Int,
        total: Int,
        currentOrder: [OmniMenuBarCapsuleKind]
    ) -> some View {
        let isDragging = (draggingKind == kind)
        let isPrimary = (kind == .primary)
        let isFirst = (index == 0)
        let isLast = (index >= total - 1)

        HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                .foregroundStyle(isDragging || isPrimary ? brandAccent : .secondary)
                .frame(width: 18, height: 18)
                .background(
                    Circle()
                        .fill(isDragging || isPrimary ? brandAccent.opacity(0.16) : Color.primary.opacity(0.06))
                )

            HStack(spacing: 7) {
                OmniMenuBarCapsuleBadgeView(
                    kind: kind,
                    highlighted: isPrimary || isDragging,
                    brandAccent: brandAccent
                )

                Text(OmniL10n.tr("capsule.title." + kind.rawValue))
                    .font(.system(size: 11.5, weight: (isPrimary || isDragging) ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                if total > 1 {
                    HStack(spacing: 2) {
                        Button {
                            stepMove(kind, index: index, delta: -1, base: currentOrder)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 18, height: 18)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isFirst)
                        .opacity(isFirst ? 0.28 : 0.80)

                        Button {
                            stepMove(kind, index: index, delta: 1, base: currentOrder)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .frame(width: 18, height: 18)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isLast)
                        .opacity(isLast ? 0.28 : 0.80)
                    }
                }

                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isDragging ? brandAccent : Color.secondary.opacity(0.72))
                    .frame(width: 20, height: rowHeight)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named("omniCapsuleOrderList"))
                    .onChanged { value in
                        handleDragChanged(for: kind, translationY: value.translation.height)
                    }
                    .onEnded { _ in
                        handleDragEnded()
                    }
            )
        }
        .padding(.horizontal, 8)
        .frame(height: rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isDragging
                        ? (colorScheme == .dark ? Color(white: 0.19) : Color.white)
                        : (isPrimary ? brandAccent.opacity(colorScheme == .dark ? 0.10 : 0.06) : Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isDragging ? brandAccent.opacity(0.80) : (isPrimary ? brandAccent.opacity(0.32) : Color.primary.opacity(0.06)),
                    lineWidth: isDragging ? 1.25 : 0.65
                )
        )
        .shadow(color: Color.black.opacity(isDragging ? 0.18 : 0.0), radius: isDragging ? 8 : 0, y: isDragging ? 3 : 0)
        .scaleEffect(isDragging ? 1.018 : 1.0)
        .offset(y: isDragging ? draggingOffsetY : 0)
        .zIndex(isDragging ? 10 : 0)
    }

    private func stepMove(_ kind: OmniMenuBarCapsuleKind, index: Int, delta: Int, base: [OmniMenuBarCapsuleKind]) {
        let target = max(0, min(base.count - 1, index + delta))
        guard target != index else { return }
        var next = base
        let moved = next.remove(at: index)
        next.insert(moved, at: target)
        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
            liveOrder = next
        }
        viewModel.onUpdateMenuBarCapsuleOrder(next)
    }

    private func handleDragChanged(for kind: OmniMenuBarCapsuleKind, translationY: CGFloat) {
        if draggingKind != kind {
            liveOrder = activeSceneOrder
            draggingKind = kind
            draggingOffsetY = 0
            lastDragTranslationY = 0
        }
        let deltaY = translationY - lastDragTranslationY
        lastDragTranslationY = translationY
        draggingOffsetY += deltaY

        let threshold = rowStride * 0.55
        while draggingOffsetY > threshold,
              let idx = liveOrder.firstIndex(of: kind),
              idx < liveOrder.count - 1 {
            var next = liveOrder
            let moved = next.remove(at: idx)
            next.insert(moved, at: idx + 1)
            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                liveOrder = next
            }
            draggingOffsetY -= rowStride
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        while draggingOffsetY < -threshold,
              let idx = liveOrder.firstIndex(of: kind),
              idx > 0 {
            var next = liveOrder
            let moved = next.remove(at: idx)
            next.insert(moved, at: idx - 1)
            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                liveOrder = next
            }
            draggingOffsetY += rowStride
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func handleDragEnded() {
        let committed = displayOrder
        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
            draggingKind = nil
            draggingOffsetY = 0
            lastDragTranslationY = 0
        }
        if committed != activeSceneOrder {
            viewModel.onUpdateMenuBarCapsuleOrder(committed)
        }
    }
}
#endif
