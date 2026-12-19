import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#if canImport(ServiceManagement)
import ServiceManagement
#endif

// MARK: - 左侧分组侧栏设置：频道 2 主题控制台 / 频道 5 性能传感器 / 频道 7 场景自动化与 AI / 频道 8 通用关于
extension OmniSettingsView {
    // MARK: 2. 主题与控制台（2 段式分段：外观主题 / 弹窗与面板）
    var themeAndConsoleSettingsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            OmniSegmentedControl(
                selection: $viewModel.selectedThemeConsoleSegment,
                options: OmniSettingsThemeConsoleSegment.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr($0.l10nKey))
                },
                theme: scene.accentTheme
            )

            switch viewModel.selectedThemeConsoleSegment {
            case .theme:
                visualThemeAndBackdropCards
            case .console:
                consoleLayoutAndScrollCards
            }
        }
    }

    @ViewBuilder
    private var visualThemeAndBackdropCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.general.section.visualTheme"), hintKey: "settings.hint.visualTheme") {
                OmniVisualThemePickerView(
                    selectedTheme: scene.visualTheme,
                    accentTheme: scene.accentTheme,
                    compact: false
                ) { nextTheme in
                    viewModel.onUpdateVisualTheme(nextTheme)
                }

                if scene.visualTheme == .classic {
                    Divider()
                    Text(OmniL10n.tr("settings.general.section.accentTheme"))
                        .font(.system(size: 12, weight: .semibold))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], alignment: .leading, spacing: 6) {
                        ForEach(OmniAccentTheme.allCases) { theme in
                            let selected = (scene.accentTheme == theme)
                            let swatch = OmniDesign.accent(for: theme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
                            Button {
                                viewModel.onUpdateAccentTheme(theme)
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(swatch)
                                        .frame(width: 9, height: 9)
                                    Text(OmniL10n.tr("accentTheme." + theme.rawValue))
                                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(selected ? swatch.opacity(0.18) : Color.primary.opacity(0.05))
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(selected ? swatch.opacity(0.55) : Color.clear, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .omniHoverInteractive(cornerRadius: 8)
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    Divider()
                    Text(OmniL10n.tr("settings.general.classicAccentNote"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            settingsCard(title: OmniL10n.tr("settings.panel.backdropStyle")) {
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.panelBackdropStyle },
                        set: { viewModel.onUpdatePanelBackdropStyle($0) }
                    ),
                    options: OmniPanelBackdropStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("backdrop." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                settingsHint("settings.hint.backdropStyle")
                Divider()
                liquidGlassSliderSection
            }
        }
    }

    @ViewBuilder
    private var consoleLayoutAndScrollCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            OmniPopupSectionOrderEditor(viewModel: viewModel)
            settingsHint("settings.hint.sectionOrder")

            settingsCard(title: OmniL10n.tr("settings.panel.section.sizePreset"), hintKey: "settings.hint.panelSizePreset") {
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.panelSizePreset },
                        set: { viewModel.onUpdatePanelSizePreset($0) }
                    ),
                    options: OmniPanelSizePreset.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("panelSize." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                Divider()
                Text(OmniL10n.tr("settings.panel.openAnimation"))
                    .font(.system(size: 12))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.panelOpenAnimation },
                        set: { viewModel.onUpdatePanelOpenAnimation($0) }
                    ),
                    options: OmniPanelOpenAnimation.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("openAnim." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
                settingsHint("settings.hint.panelOpenAnimation")
                Divider()
                labeledToggle("settings.panel.toggle.rememberRoute", hintKey: "settings.hint.rememberRoute", isOn: Binding(
                    get: { scene.remembersLastPanelRoute },
                    set: { viewModel.onUpdateRemembersLastPanelRoute($0) }
                ))
                Divider()
                labeledToggle("settings.panel.toggle.liveHUDFeedback", hintKey: "settings.hint.liveHUDFeedback", isOn: Binding(
                    get: { scene.showsLiveHUDFeedback },
                    set: { viewModel.onUpdateShowsLiveHUDFeedback($0) }
                ))
                Divider()
                labeledToggle("settings.panel.toggle.upcomingMeetings", hintKey: "settings.hint.upcomingMeetings", isOn: Binding(
                    get: { scene.showsUpcomingMeetings },
                    set: { viewModel.onUpdateShowsUpcomingMeetings($0) }
                ))
                if scene.showsUpcomingMeetings && viewModel.calendarAuthState != .authorized {
                    HStack {
                        Text(OmniL10n.tr("settings.calendar.authRequired"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(OmniL10n.tr("settings.calendar.grantButton")) {
                            viewModel.onRequestCalendarPermission()
                        }
                        .controlSize(.mini)
                    }
                }
            }

            settingsCard(title: OmniL10n.tr("settings.panel.section.scroll")) {
                labeledToggle("settings.audio.toggle.scrollVolume", hintKey: "settings.hint.panelScroll", isOn: Binding(
                    get: { scene.enablesScrollWheelVolumeControl },
                    set: { viewModel.onUpdateScrollWheelVolumeControl($0) }
                ))
                Divider()
                labeledToggle("settings.audio.toggle.scrollFeedbackSound", hintKey: "settings.hint.panelFeedback", isOn: Binding(
                    get: { scene.playsScrollWheelFeedbackSound },
                    set: { viewModel.onUpdateScrollWheelFeedbackSound($0) }
                ))
                .disabled(!scene.enablesScrollWheelVolumeControl)
                Divider()
                labeledToggle("settings.audio.toggle.invertScroll", hintKey: "settings.hint.invertScroll", isOn: Binding(
                    get: { scene.invertsScrollWheelVolumeDirection },
                    set: { viewModel.onUpdateInvertsScrollWheelDirection($0) }
                ))
                .disabled(!scene.enablesScrollWheelVolumeControl)
                Divider()
                HStack {
                    Text(OmniL10n.tr("settings.audio.label.scrollStep"))
                    Spacer()
                    Stepper(
                        OmniL10n.trFormat("settings.audio.scrollStep.value", scene.scrollWheelStepPercent),
                        value: Binding(
                            get: { scene.scrollWheelStepPercent },
                            set: { viewModel.onUpdateScrollWheelStepPercent($0) }
                        ),
                        in: 1...20
                    )
                    .monospacedDigit()
                }
                .disabled(!scene.enablesScrollWheelVolumeControl)
                settingsHint("settings.hint.scrollStep")
            }
        }
    }

    // MARK: 5. 性能与传感器（单页高内聚：实时性能条 + 唯一系统遥测调优卡 + 输入法与网速单位）
    var performanceAndSensorsSettingsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            if scene.systemVitals.isSupported {
                let flags = OmniVitalsCollectorController.shared.flags
                HStack(spacing: 8) {
                    if flags.cpu {
                        Text("CPU \(Int(scene.systemVitals.cpuUsagePercent.rounded()))%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(brandAccent.opacity(0.12), in: Capsule())
                    }

                    if flags.gpu, let gpu = scene.systemVitals.gpuUsagePercent {
                        Text("GPU \(Int(gpu.rounded()))%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    if flags.memory, scene.systemVitals.memoryTotalBytes > 0 {
                        let memFrac = scene.systemVitals.effectiveMemoryUsedFraction(includingPurgeable: scene.includesPurgeableInUsedMemory)
                        Text("RAM \(Int((memFrac * 100.0).rounded()))%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    if flags.thermalAndFans, let temp = scene.systemVitals.primaryTemperatureCelsius {
                        Text(String(format: "%.0f°C", temp))
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((temp >= 80 ? Color.orange : Color.primary).opacity(temp >= 80 ? 0.16 : 0.06), in: Capsule())
                    }
                    Spacer()
                }
            }

            // 7 项逐项设备采集开关与一键预设矩阵
            OmniVitalsCollectorMatrixCard(
                accentTheme: scene.accentTheme,
                visualTheme: scene.visualTheme,
                fastIntervalSeconds: scene.hardwareRefreshSchedule.fastMetricsIntervalSeconds,
                slowIntervalSeconds: scene.hardwareRefreshSchedule.slowMetricsIntervalSeconds,
                onLinkedCapsuleDisabled: { capsule in
                    viewModel.onUpdateCapsuleEnabled(capsule, false)
                }
            )

            // 统一合并后的唯一系统性能遥测卡片
            systemVitalsTuningCard

            settingsCard(title: OmniL10n.tr("settings.input.section.label"), hintKey: "settings.hint.pinyinLabel") {
                labeledToggle("settings.input.toggle.zhong", hintKey: "settings.hint.pinyinZhong", isOn: Binding(
                    get: { scene.usesZhongForPinyinLabel },
                    set: { viewModel.onUpdateUsesZhongForPinyinLabel($0) }
                ))
                Divider()
                Text(OmniL10n.tr("settings.panel.speedUnitStyle"))
                    .font(.system(size: 12))
                OmniSegmentedControl(
                    selection: Binding(
                        get: { scene.speedUnitStyle },
                        set: { viewModel.onUpdateSpeedUnitStyle($0) }
                    ),
                    options: OmniSpeedUnitStyle.allCases.map {
                        OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr("speedUnit." + $0.rawValue))
                    },
                    theme: scene.accentTheme
                )
            }
        }
    }

    // MARK: 7. 场景、自动化与 AI（2 段式分段：场景与自动化 / Apple 智能与插件）
    var automationAndAISettingsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            OmniSegmentedControl(
                selection: $viewModel.selectedAutomationAISegment,
                options: OmniSettingsAutomationAISegment.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr($0.l10nKey))
                },
                theme: scene.accentTheme
            )

            switch viewModel.selectedAutomationAISegment {
            case .scenesAndRules:
                scenesAndRulesCards
            case .workBreak:
                OmniWorkBreakSettingsPane(accentTheme: scene.accentTheme, visualTheme: scene.visualTheme)
            case .aiAndPlugins:
                aiAndLocalPluginsCards
            }
        }
    }

    @ViewBuilder
    private var scenesAndRulesCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.profile.sectionTitle"), hintKey: "settings.profile.hint") {
                HStack(spacing: 6) {
                    ForEach(OmniSceneProfile.allCases) { profile in
                        let isActive = scene.activeSceneProfile == profile
                        Button {
                            viewModel.onApplySceneProfile(profile)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 10.5))
                                Text(OmniL10n.tr("profile." + profile.rawValue))
                                    .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isActive ? brandAccent.opacity(0.18) : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(isActive ? brandAccent.opacity(0.45) : Color.primary.opacity(0.1), lineWidth: 0.75)
                            )
                            .foregroundStyle(isActive ? brandAccent : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                Divider()
                labeledToggle("settings.profile.toggle.autoSwitch", hintKey: "settings.profile.hint.autoSwitch", isOn: Binding(
                    get: { scene.autoSwitchSceneProfileEnabled },
                    set: { viewModel.onUpdateAutoSwitchSceneProfile($0) }
                ))
                Divider()
                HStack(spacing: 8) {
                    Text(OmniL10n.tr("settings.profile.deskAudioOutput"))
                        .font(.system(size: 12))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { scene.deskPreferredAudioOutputUID },
                        set: { viewModel.onUpdateDeskPreferredAudioOutputUID($0) }
                    )) {
                        Text(OmniL10n.tr("settings.profile.deskAudioOutput.none")).tag(Optional<String>.none)
                        ForEach(scene.outputDevices) { dev in
                            Text(dev.name).tag(Optional(dev.uid))
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 220)
                }
                settingsHint("settings.profile.deskAudioOutput.hint")
            }

            settingsCard(title: OmniL10n.tr("settings.deskProfile.sectionTitle"), hintKey: "settings.deskProfile.hint") {
                OmniDeskProfilesCardBody(scene: scene, viewModel: viewModel, brandAccent: brandAccent)
            }

            settingsCard(title: OmniL10n.tr("settings.automation.sectionTitle"), hintKey: "settings.automation.hint") {
                OmniAutomationRulesCardBody(scene: scene, viewModel: viewModel, brandAccent: brandAccent)
            }
        }
    }

    @ViewBuilder
    private var aiAndLocalPluginsCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.ai.sectionTitle"), hintKey: "settings.ai.hint") {
                OmniAppleIntelligenceCardBody(
                    status: viewModel.appleIntelligenceStatus,
                    isRunningSelfTest: viewModel.isRunningAISelfTest,
                    selfTestMessage: viewModel.aiSelfTestMessage,
                    brandAccent: brandAccent,
                    onRefresh: { viewModel.onRefreshAppleIntelligenceStatus() },
                    onRunSelfTest: { viewModel.onRunAppleIntelligenceSelfTest() },
                    onAppearRefresh: { viewModel.onAppearAppleIntelligenceSection() },
                    onOpenSystemSettings: {
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Siri-Settings.extension")
                    }
                )
            }

            localJSONPluginSettingsCard
        }
    }

    // MARK: 8. 通用、快捷键与关于（3 段式分段：系统偏好 / 快捷键中心 / 备份与关于）
    var generalAndAboutSettingsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            OmniSegmentedControl(
                selection: $viewModel.selectedGeneralAboutSegment,
                options: OmniSettingsGeneralAboutSegment.allCases.map {
                    OmniSegmentedControl.Option(value: $0, title: OmniL10n.tr($0.l10nKey))
                },
                theme: scene.accentTheme
            )

            switch viewModel.selectedGeneralAboutSegment {
            case .preferences:
                systemPreferencesCards
            case .hotKeys:
                hotKeysCenterCard
            case .backupAndAbout:
                backupAndAboutCards
            }
        }
    }

    @ViewBuilder
    private var systemPreferencesCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.general.section.startup"), hintKey: "settings.hint.launchAtLogin") {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Toggle(OmniL10n.tr("settings.general.toggle.launchAtLogin"), isOn: Binding(
                            get: { launchAtLoginEnabled },
                            set: { newValue in
                                #if canImport(ServiceManagement)
                                if #available(macOS 13.0, *) {
                                    do {
                                        if newValue {
                                            try SMAppService.mainApp.register()
                                        } else {
                                            try SMAppService.mainApp.unregister()
                                        }
                                        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
                                    } catch {
                                        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
                                    }
                                }
                                #endif
                            }
                        ))
                        .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                        Text(OmniL10n.tr("settings.general.launchAtLogin.hint"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Button(OmniL10n.tr("settings.general.btn.reopenOnboarding")) {
                        viewModel.showsOnboarding = true
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.language"), hintKey: "settings.hint.language") {
                HStack {
                    Text(OmniL10n.tr("label.languageSelection"))
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { OmniL10n.overrideLanguage ?? "system" },
                        set: { selected in
                            let lang = selected == "system" ? nil : selected
                            viewModel.onSelectLanguage(lang)
                        }
                    )) {
                        Text(OmniL10n.tr("lang.system")).tag("system")
                        Text(OmniL10n.tr("lang.zhHans")).tag("zh-Hans")
                        Text(OmniL10n.tr("lang.zhHant")).tag("zh-Hant")
                        Text(OmniL10n.tr("lang.en")).tag("en")
                        Text(OmniL10n.tr("lang.ja")).tag("ja")
                        Text(OmniL10n.tr("lang.ko")).tag("ko")
                    }
                    .pickerStyle(.menu)
                    .frame(minWidth: 130, maxWidth: 185)
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.systemSettings")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], alignment: .leading, spacing: 8) {
                    Button(OmniL10n.tr("btn.batterySettings")) {
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Battery-Settings.extension")
                    }
                    Button(OmniL10n.tr("btn.wifiSettings")) {
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.wifi-settings-extension")
                    }
                    Button(OmniL10n.tr("btn.bluetoothSettings")) {
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Bluetooth-Settings.extension")
                    }
                    Button(OmniL10n.tr("btn.soundSettings")) {
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Sound-Settings.extension")
                    }
                    Button(OmniL10n.tr("btn.keyboardSettings")) {
                        viewModel.onOpenSystemSettings("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                    }
                }
                .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var hotKeysCenterCard: some View {
        settingsCard(title: OmniL10n.tr("settings.general.section.hotKeys"), hintKey: "settings.hint.hotKeys") {
            hotKeyRow(titleKey: "settings.hotKey.togglePanel", action: .togglePanel)
            Divider()
            hotKeyRow(titleKey: "settings.hotKey.toggleClipboard", action: .toggleClipboard)
            Divider()
            hotKeyRow(titleKey: "settings.hotKey.captureRegionToPin", action: .captureRegionToPin)
            Divider()
            hotKeyRow(titleKey: "settings.hotKey.captureRegionToOCR", action: .captureRegionToOCR)
            Divider()
            hotKeyRow(titleKey: "settings.hotKey.toggleAwake", action: .toggleAwake)
            Divider()
            hotKeyRow(titleKey: "settings.hotKey.toggleMicMute", action: .toggleMicMute)
        }
    }

    @ViewBuilder
    private var backupAndAboutCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.about.section.transfer"), hintKey: "settings.hint.settingsTransfer") {
                HStack(spacing: 8) {
                    Button(OmniL10n.tr("settings.about.btn.export")) {
                        viewModel.onExportSettings()
                    }
                    Button(OmniL10n.tr("settings.about.btn.import")) {
                        viewModel.onImportSettings()
                    }
                    if viewModel.canUndoLastImport {
                        Button(OmniL10n.tr("settings.transfer.btn.undo")) {
                            viewModel.onUndoSettingsImport()
                        }
                        .tint(.orange)
                    }
                    Spacer()
                }
                .controlSize(.small)

                if let preview = viewModel.pendingImportPreview {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(OmniL10n.tr("settings.transfer.previewTitle"), systemImage: "doc.badge.gearshape")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(brandAccent)
                            Spacer()
                            Text(OmniL10n.trFormat("settings.transfer.diffCount", preview.diffItems.count))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if preview.diffItems.isEmpty {
                            Text(OmniL10n.tr("settings.transfer.noChanges"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(preview.diffItems.prefix(10)) { item in
                                    HStack(spacing: 6) {
                                        Text(item.key)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text("\(item.currentValue) -> \(item.importedValue)")
                                            .font(.caption2.monospacedDigit().weight(.medium))
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(8)
                            .background(Color.primary.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        HStack(spacing: 8) {
                        OmniGlassControlGroup(spacing: 8) {
                            HStack {
                                Spacer()
                                Button(OmniL10n.tr("settings.transfer.btn.cancel")) {
                                    viewModel.onCancelPendingSettingsImport()
                                }
                                .controlSize(.small)
                                .omniGlassActionButton(prominent: false)
                                Button(OmniL10n.tr("settings.transfer.btn.confirmImport")) {
                                    viewModel.onConfirmPendingSettingsImport()
                                }
                                .omniGlassActionButton(prominent: true, tint: brandAccent)
                                .controlSize(.small)
                            }
                        }
                        }
                    }
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.about")) {
                OmniAboutUpdatesSectionView(
                    scene: scene,
                    viewModel: viewModel,
                    brandAccent: brandAccent
                )
            }
        }
    }

    @ViewBuilder
    private var liquidGlassSliderSection: some View {
        let profile = OmniLiquidGlassProfile.resolve(
            backdropStyle: scene.panelBackdropStyle,
            intensity: scene.liquidGlassIntensity,
            isClassicTheme: scene.visualTheme == .classic,
            reduceTransparency: false
        )
        let percent = Int((profile.effectiveIntensity * 100).rounded())
        let tierTitle = OmniL10n.tr("settings.panel.liquidGlass.tier." + profile.tier.rawValue)

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(OmniL10n.tr("settings.panel.liquidGlass.title"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(tierTitle) · \(percent)%")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(brandAccent.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .foregroundStyle(brandAccent)
                    .clipShape(Capsule())
            }

            OmniPrecisionSlider(
                value: Binding(
                    get: { profile.effectiveIntensity },
                    set: { viewModel.onUpdateLiquidGlassIntensity($0) }
                ),
                in: 0.0...OmniLiquidGlassProfile.maxGlassTransparency,
                step: 0.01,
                accentColor: brandAccent
            )

            OmniGlassControlGroup(spacing: 6) {
                HStack(spacing: 6) {
                    liquidGlassPresetChip(0.0, tierKey: "solid")
                    liquidGlassPresetChip(0.25, tierKey: "frosted")
                    liquidGlassPresetChip(0.50, tierKey: "balanced")
                    liquidGlassPresetChip(OmniLiquidGlassProfile.maxGlassTransparency, tierKey: "crystal")
                    Spacer(minLength: 0)
                }
            }
            settingsHint("settings.panel.liquidGlass.hint")
        }
    }

    @ViewBuilder
    private func liquidGlassPresetChip(_ value: Double, tierKey: String) -> some View {
        let currentEffective = scene.panelBackdropStyle == .solid
            ? 0.0
            : min(OmniLiquidGlassProfile.maxGlassTransparency, scene.liquidGlassIntensity)
        let isActive = abs(currentEffective - value) < 0.03
        Button {
            viewModel.onUpdateLiquidGlassIntensity(value)
        } label: {
            Text("\(Int((value * 100).rounded()))% \(OmniL10n.tr("settings.panel.liquidGlass.tier." + tierKey))")
                .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                .lineLimit(1)
        }
        .controlSize(.mini)
        .omniGlassActionButton(prominent: isActive, tint: isActive ? brandAccent : nil)
    }

    func permissionNoticeBanner(
        icon: String,
        tint: Color,
        title: String,
        message: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(buttonTitle, action: action)
                .omniGlassActionButton(prominent: true, tint: tint)
                .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: 10, tint: tint.opacity(0.16), emphasized: true)
    }

    func settingsCard<Content: View>(
        title: String,
        hintKey: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Capsule()
                    .fill(brandAccent)
                    .frame(width: 3, height: 12)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            if let hintKey {
                settingsHint(hintKey)
            }
            VStack(alignment: .leading, spacing: 8) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
        }
    }

    func outerRingMetricTitle(_ metric: OmniSlotMapping.OuterRingMetric) -> String {
        switch metric {
        case .batteryOrAwakeCountdown: return OmniL10n.tr("label.outer.batteryOrAwake")
        case .batteryOnly: return OmniL10n.tr("label.outer.battery")
        case .systemLoad: return OmniL10n.tr("label.outer.systemLoad")
        case .cpuLoad: return OmniL10n.tr("label.outer.cpuLoad")
        case .memoryUsage: return OmniL10n.tr("label.outer.memoryUsage")
        case .memoryPressure: return OmniL10n.tr("label.outer.memoryPressure")
        case .gpuLoad: return OmniL10n.tr("label.outer.gpuLoad")
        case .thermalLoad: return OmniL10n.tr("label.outer.thermalLoad")
        }
    }

    func baseIndicatorMetricTitle(_ metric: OmniSlotMapping.BaseIndicatorMetric) -> String {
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

    func hotKeyRow(titleKey: String, action: OmniHotKeyAction) -> some View {
        HStack {
            Text(OmniL10n.tr(titleKey))
                .font(.system(size: 12))
            Spacer()
            OmniHotKeyRecorderButton(
                combo: viewModel.hotKeys[action],
                onChanged: { newCombo in
                    viewModel.onUpdateHotKey(action, newCombo)
                }
            )
        }
    }

    func settingsHint(_ key: String) -> some View {
        Text(OmniL10n.tr(key))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    func labeledToggle(
        _ titleKey: String,
        hintKey: String,
        isOn: Binding<Bool>
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(OmniL10n.tr(titleKey), isOn: isOn)
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            settingsHint(hintKey)
        }
    }
}

/// 独立快捷键录制按钮（捕获单次键位与修饰键组合，支持 Esc 取消及清除）
@MainActor
internal struct OmniHotKeyRecorderButton: View {
    let combo: OmniHotKeyCombo?
    let onChanged: @MainActor (OmniHotKeyCombo?) -> Void

    @State private var isRecording = false
    @State private var keyMonitor: Any? = nil

    var body: some View {
        HStack(spacing: 6) {
            OmniGlassControlGroup(spacing: 6) {
                HStack(spacing: 6) {
                    Button {
                        if isRecording {
                            stopRecording()
                        } else {
                            startRecording()
                        }
                    } label: {
                        Text(
                            isRecording
                                ? OmniL10n.tr("settings.hotKey.recording")
                                : (combo?.displayString ?? OmniL10n.tr("settings.hotKey.notSet"))
                        )
                        .font(.caption.monospaced())
                        .frame(minWidth: 96)
                    }
                    .omniGlassActionButton(
                        prominent: isRecording,
                        tint: isRecording ? .orange : nil,
                        placement: .listRow
                    )
                    .controlSize(.small)

                    if combo != nil {
                        Button(OmniL10n.tr("settings.hotKey.clear")) {
                            stopRecording()
                            onChanged(nil)
                        }
                        .omniGlassActionButton(prominent: false, placement: .listRow)
                        .controlSize(.mini)
                    }
                }
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let keyCode = event.keyCode
            let carbonMods = OmniHotKeyCombo.carbonModifiers(from: event.modifierFlags)
            let handled: Bool = MainActor.assumeIsolated {
                if keyCode == 53 { // Escape
                    stopRecording()
                    return true
                }
                guard carbonMods != 0 else {
                    return true
                }
                let captured = OmniHotKeyCombo(keyCode: UInt32(keyCode), modifiers: carbonMods)
                stopRecording()
                onChanged(captured)
                return true
            }
            return handled ? nil : event
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }
}

struct OmniDeviceOrganizerRowData: Identifiable {
    let id: String
    let name: String
    let subtitle: String?
    let isLockedVisible: Bool
    let isHidden: Bool
}

@MainActor
struct OmniDeviceOrganizerSection: View {
    let title: String
    let rows: [OmniDeviceOrganizerRowData]
    let theme: OmniAccentTheme
    let onToggleHidden: @MainActor (String, Bool) -> Void
    let onMove: @MainActor (String, Int) -> Void
    let onReset: @MainActor () -> Void
    @State private var isExpanded = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.omniVisualTheme) private var visualTheme

    var body: some View {
        let accent = OmniDesign.accent(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    isExpanded.toggle()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(accent)
                        Text(title)
                            .font(.system(size: 12, weight: .medium))
                        Text("(\(rows.count))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                if isExpanded {
                    Button(OmniL10n.tr("settings.devices.reset")) {
                        onReset()
                    }
                    .controlSize(.mini)
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                        HStack(spacing: 8) {
                            Button {
                                guard !row.isLockedVisible else { return }
                                onToggleHidden(row.id, !row.isHidden)
                            } label: {
                                Image(systemName: row.isHidden ? "eye.slash" : "eye.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(row.isLockedVisible ? accent : (row.isHidden ? Color.secondary : accent))
                                    .frame(width: 20, height: 18)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(row.isLockedVisible)

                            Text(row.name)
                                .font(.caption)
                                .foregroundStyle(row.isHidden ? .secondary : .primary)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            if let sub = row.subtitle, !sub.isEmpty {
                                Text(sub)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(accent.opacity(0.14))
                                    .foregroundStyle(accent)
                                    .clipShape(Capsule())
                            }
                            Spacer()
                            Button {
                                onMove(row.id, -1)
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(idx == 0)

                            Button {
                                onMove(row.id, 1)
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(idx == rows.count - 1)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.top, 2)
            }
        }
    }
}

@MainActor
private struct OmniAboutUpdatesSectionView: View {
    let scene: OmniSceneState
    @ObservedObject var viewModel: OmniConsoleViewModel
    let brandAccent: Color
    @ObservedObject private var updater = OmniUpdaterController.shared
    @State private var presentedLegalDoc: OmniLegalDocumentKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                Image(nsImage: OmniWidgetRenderer.renderDockIcon(scene: scene, pixelSize: 128))
                    .resizable()
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("\(OmniL10n.tr("app.brandName")) v\(updater.currentVersion) (\(updater.buildNumber))")
                            .font(.system(size: 14, weight: .bold))
                        Spacer(minLength: 8)
                        Button {
                            viewModel.onOpenExternalLink("https://torus.lunvexai.com")
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "globe")
                                Text("torus.lunvexai.com")
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(brandAccent)
                        }
                        .buttonStyle(.plain)
                    }
                    Text(OmniL10n.tr("about.description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(OmniL10n.tr("about.website")) {
                            viewModel.onOpenExternalLink("https://torus.lunvexai.com")
                        }
                        .omniGlassActionButton(prominent: false, tint: brandAccent)
                        Button(OmniL10n.tr("about.openSource")) {
                            viewModel.onOpenExternalLink("https://github.com/LunvexAI/Torus")
                        }
                        .omniGlassActionButton(prominent: false, tint: brandAccent)
                        Button(OmniL10n.tr("about.releases")) {
                            updater.openReleasePage()
                        }
                        .omniGlassActionButton(prominent: false, tint: brandAccent)
                    }
                    .controlSize(.mini)
                    .padding(.top, 2)
                }
            }

            Divider()

            Toggle(isOn: Binding(
                get: { scene.autoCheckUpdatesEnabled },
                set: { viewModel.onUpdateAutoCheckUpdates($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(OmniL10n.tr("settings.updater.toggle.autoCheck"))
                        .font(.system(size: 12))
                    Text(OmniL10n.tr("settings.updater.hint.autoCheck"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))

            HStack(spacing: 10) {
                Picker(OmniL10n.tr("settings.updater.mirrorPicker"), selection: Binding(
                    get: { scene.preferredReleaseMirror },
                    set: { viewModel.onUpdatePreferredReleaseMirror($0) }
                )) {
                    ForEach(OmniReleaseMirror.allCases) { mirror in
                        Text(OmniL10n.tr("mirror." + mirror.rawValue)).tag(mirror)
                    }
                }
                .frame(maxWidth: 300, alignment: .leading)
                Spacer()
                if case .checking = updater.updateCheckState {
                    ProgressView()
                        .controlSize(.small)
                }
                Button(OmniL10n.tr("about.checkUpdates")) {
                    viewModel.onCheckForUpdates()
                }
                .omniGlassActionButton(prominent: true, tint: brandAccent)
                .controlSize(.small)
                .disabled({
                    if case .checking = updater.updateCheckState { return true }
                    return false
                }())
            }

            updateStatusView

            HStack(spacing: 6) {
                Image(systemName: updater.isSparkleConfigured ? "sparkles" : "info.circle")
                    .font(.caption)
                    .foregroundStyle(updater.isSparkleConfigured ? brandAccent : .secondary)
                Text(OmniL10n.tr(updater.isSparkleConfigured ? "settings.about.sparkleConfigured" : "settings.about.sparkleFallback"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(.green)
                Text(OmniL10n.tr("about.privacy.detail"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Button(OmniL10n.tr("about.privacyPolicy")) {
                    presentedLegalDoc = .privacy
                }
                .omniGlassActionButton(prominent: false, tint: brandAccent)
                Button(OmniL10n.tr("about.termsOfUse")) {
                    presentedLegalDoc = .terms
                }
                .omniGlassActionButton(prominent: false, tint: brandAccent)
                Button(OmniL10n.tr("about.openSourceLicense")) {
                    presentedLegalDoc = .license
                }
                .omniGlassActionButton(prominent: false, tint: brandAccent)
            }
            .controlSize(.mini)

            HStack(spacing: 8) {
                Text(OmniL10n.tr("about.builtWith"))
                Spacer(minLength: 8)
                Text("Apache-2.0 · \(OmniL10n.tr("about.copyright"))")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        .sheet(item: $presentedLegalDoc) { doc in
            OmniLegalDocumentSheetView(
                kind: doc,
                brandAccent: brandAccent,
                onOpenExternalLink: viewModel.onOpenExternalLink
            )
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.updateCheckState {
        case .idle:
            EmptyView()
        case .checking:
            Text(OmniL10n.tr("settings.updater.status.checking"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .upToDate(let current):
            Label(
                OmniL10n.trFormat("settings.updater.status.upToDate", current),
                systemImage: "checkmark.circle.fill"
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(.green)
        case .noReleaseYet:
            HStack(spacing: 8) {
                Label(
                    OmniL10n.trFormat("settings.updater.status.noReleaseYet", updater.currentVersion),
                    systemImage: "info.circle"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Button(OmniL10n.tr("about.releases")) {
                    updater.openReleasePage()
                }
                .controlSize(.mini)
            }
        case .updateAvailable(let latest, let releaseURL, let dmgURL, _, _):
            HStack(spacing: 8) {
                Label(
                    OmniL10n.trFormat("settings.updater.status.updateAvailable", latest),
                    systemImage: "arrow.down.circle.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(brandAccent)
                Spacer()
                OmniGlassControlGroup(spacing: 6) {
                    HStack(spacing: 6) {
                        Button(OmniL10n.tr("settings.updater.btn.openInstaller")) {
                            viewModel.onOpenUpdateSheet()
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        if let dmgURL {
                            Button(OmniL10n.tr("settings.updater.btn.downloadDMG")) {
                                updater.openDownload(url: dmgURL, mirror: scene.preferredReleaseMirror)
                            }
                            .controlSize(.mini)
                            .omniGlassActionButton(prominent: false)
                        }
                        Button(OmniL10n.tr("settings.updater.btn.viewRelease")) {
                            updater.openDownload(url: releaseURL, mirror: .direct)
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(prominent: false)
                    }
                }
            }
        case .failed(let message):
            HStack(spacing: 8) {
                Label(
                    OmniL10n.trFormat("settings.updater.status.failed", message),
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(2)
                Spacer()
                Button(OmniL10n.tr("about.releases")) {
                    updater.openReleasePage()
                }
                .controlSize(.mini)
            }
        }
    }
}

private struct OmniAutomationRulesCardBody: View {
    private enum DraftTriggerKind: String, CaseIterable, Identifiable {
        case wifi
        case meeting
        case lowBattery
        case externalDisplay
        case pluggedIn
        case dailySchedule
        case appLaunched
        case focusStarted
        case focusCompleted

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .wifi: return "settings.automation.trigger.wifi"
            case .meeting: return "settings.automation.trigger.meeting"
            case .lowBattery: return "settings.automation.trigger.lowBattery"
            case .externalDisplay: return "settings.automation.trigger.externalDisplay"
            case .pluggedIn: return "settings.automation.trigger.pluggedIn"
            case .dailySchedule: return "settings.automation.trigger.dailySchedule"
            case .appLaunched: return "settings.automation.trigger.appLaunched"
            case .focusStarted: return "settings.automation.trigger.focusStarted"
            case .focusCompleted: return "settings.automation.trigger.focusCompleted"
            }
        }

        var requiresParameter: Bool {
            switch self {
            case .wifi, .meeting, .lowBattery, .dailySchedule, .appLaunched: return true
            case .externalDisplay, .pluggedIn, .focusStarted, .focusCompleted: return false
            }
        }
    }

    private enum DraftActionOption: String, CaseIterable, Identifiable {
        case muteOutput
        case muteMic
        case awakeDisplay
        case awakeLock
        case pauseClipboard
        case batterySaver
        case deskProfile
        case powerSaverCadence
        case delay5s
        case darkModeOn
        case startFocus25

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .muteOutput: return "settings.automation.action.muteOutput"
            case .muteMic: return "settings.automation.action.muteMic"
            case .awakeDisplay: return "settings.automation.action.awakeDisplay"
            case .awakeLock: return "settings.automation.action.awakeLock"
            case .pauseClipboard: return "settings.automation.action.pauseClipboard"
            case .batterySaver: return "settings.automation.action.batterySaver"
            case .deskProfile: return "settings.automation.action.deskProfile"
            case .powerSaverCadence: return "settings.automation.action.powerSaverCadence"
            case .delay5s: return "settings.automation.action.delay5s"
            case .darkModeOn: return "settings.automation.action.darkModeOn"
            case .startFocus25: return "settings.automation.action.startFocus25"
            }
        }

        var action: OmniAutomationAction {
            switch self {
            case .muteOutput: return .muteOutput(true)
            case .muteMic: return .muteMicrophone(true)
            case .awakeDisplay: return .engageAwake(.displayAlwaysOn)
            case .awakeLock: return .engageAwake(.lockScreenAllowed)
            case .pauseClipboard: return .pauseClipboard(true)
            case .batterySaver: return .applySceneProfile(.batterySaver)
            case .deskProfile: return .applySceneProfile(.desk)
            case .powerSaverCadence: return .setRefreshCadence(.powerSaver)
            case .delay5s: return .delaySeconds(5)
            case .darkModeOn: return .setDarkMode(true)
            case .startFocus25: return .startFocusTimer(minutes: 25)
            }
        }
    }

    let scene: OmniSceneState
    @ObservedObject var viewModel: OmniConsoleViewModel
    let brandAccent: Color

    @State private var isAddingRule: Bool = false
    @State private var draftName: String = ""
    @State private var draftTriggerKind: DraftTriggerKind = .wifi
    @State private var draftTriggerValue: String = ""
    @State private var selectedActions: Set<DraftActionOption> = [.muteOutput]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(scene.automationRules) { rule in
                HStack(alignment: .center, spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { rule.isEnabled },
                        set: { viewModel.onToggleAutomationRule(rule.id, $0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.name)
                            .font(.system(size: 12, weight: .medium))
                        Text(ruleSummary(rule))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()

                    Button {
                        viewModel.onRunAutomationRuleNow(rule.id)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(brandAccent)
                    .help(OmniL10n.tr("settings.automation.runNow"))

                    Button(role: .destructive) {
                        viewModel.onDeleteAutomationRule(rule.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
            }

            if isAddingRule {
                VStack(alignment: .leading, spacing: 8) {
                    TextField(OmniL10n.tr("settings.automation.ruleNamePlaceholder"), text: $draftName)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)

                    HStack(spacing: 8) {
                        Text(OmniL10n.tr("settings.automation.triggerTypeLabel"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Picker("", selection: $draftTriggerKind) {
                            ForEach(DraftTriggerKind.allCases) { kind in
                                Text(OmniL10n.tr(kind.titleKey)).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                    }

                    if draftTriggerKind.requiresParameter {
                        TextField(OmniL10n.tr("settings.automation.triggerValuePlaceholder"), text: $draftTriggerValue)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                        ForEach(DraftActionOption.allCases) { option in
                            Toggle(OmniL10n.tr(option.titleKey), isOn: Binding(
                                get: { selectedActions.contains(option) },
                                set: { checked in
                                    if checked {
                                        selectedActions.insert(option)
                                    } else {
                                        selectedActions.remove(option)
                                    }
                                }
                            ))
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .font(.system(size: 11))
                        }
                    }

                    OmniGlassControlGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            Spacer()
                            Button(OmniL10n.tr("settings.automation.cancelButton")) {
                                resetDraft()
                            }
                            .controlSize(.small)
                            .omniGlassActionButton(prominent: false)

                            Button(OmniL10n.tr("settings.automation.saveButton")) {
                                saveDraftRule()
                            }
                            .controlSize(.small)
                            .omniGlassActionButton(prominent: true, tint: brandAccent)
                            .disabled(selectedActions.isEmpty)
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
            } else {
                HStack {
                    Button(OmniL10n.tr("settings.automation.newButton")) {
                        isAddingRule = true
                    }
                    .controlSize(.small)
                    Spacer()
                }
            }
        }
    }

    private func buildDraftTrigger() -> OmniAutomationTrigger {
        let trimmed = draftTriggerValue.trimmingCharacters(in: .whitespacesAndNewlines)
        switch draftTriggerKind {
        case .wifi:
            return .wifiSSIDConnected(trimmed.isEmpty ? "Office-5G" : trimmed)
        case .meeting:
            let parts = trimmed
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return .meetingAppRunning(parts.isEmpty ? OmniAutomationTrigger.defaultMeetingApps : parts)
        case .lowBattery:
            let pct = Int(trimmed) ?? 25
            return .powerDisconnectedBelowBattery(max(5, min(90, pct)))
        case .externalDisplay:
            return .externalDisplayConnected
        case .pluggedIn:
            return .externalPowerPluggedIn
        case .dailySchedule:
            let parts = trimmed.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            let hour = parts.count >= 1 ? max(0, min(23, parts[0])) : 9
            let minute = parts.count >= 2 ? max(0, min(59, parts[1])) : 0
            return .dailySchedule(hour: hour, minute: minute)
        case .appLaunched:
            return .appLaunched(trimmed.isEmpty ? "Xcode" : trimmed)
        case .focusStarted:
            return .focusTimerStarted
        case .focusCompleted:
            return .focusTimerCompleted
        }
    }

    private func saveDraftRule() {
        let trigger = buildDraftTrigger()
        let orderedActions = DraftActionOption.allCases
            .filter { selectedActions.contains($0) }
            .map(\.action)
        guard !orderedActions.isEmpty else { return }

        let trimmedName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let ruleName = trimmedName.isEmpty ? triggerSummary(trigger) : trimmedName
        let rule = OmniAutomationRule(
            name: ruleName,
            isEnabled: true,
            trigger: trigger,
            actions: orderedActions
        )
        viewModel.onAddAutomationRule(rule)
        resetDraft()
    }

    private func resetDraft() {
        isAddingRule = false
        draftName = ""
        draftTriggerKind = .wifi
        draftTriggerValue = ""
        selectedActions = [.muteOutput]
    }

    private func ruleSummary(_ rule: OmniAutomationRule) -> String {
        let actions = rule.actions.map(actionLabel).joined(separator: " + ")
        return "\(triggerSummary(rule.trigger)) -> \(actions)"
    }

    private func triggerSummary(_ trigger: OmniAutomationTrigger) -> String {
        switch trigger {
        case .wifiSSIDConnected(let ssid):
            return "\(OmniL10n.tr("settings.automation.trigger.wifi")): \(ssid)"
        case .meetingAppRunning(let apps):
            let preview = apps.prefix(3).joined(separator: ", ")
            return "\(OmniL10n.tr("settings.automation.trigger.meeting")): \(preview)"
        case .powerDisconnectedBelowBattery(let percent):
            return "\(OmniL10n.tr("settings.automation.trigger.lowBattery")) \(percent)%"
        case .externalDisplayConnected:
            return OmniL10n.tr("settings.automation.trigger.externalDisplay")
        case .externalPowerPluggedIn:
            return OmniL10n.tr("settings.automation.trigger.pluggedIn")
        case .dailySchedule(let hour, let minute):
            return String(format: "%@ %02d:%02d", OmniL10n.tr("settings.automation.trigger.dailySchedule"), hour, minute)
        case .appLaunched(let app):
            return "\(OmniL10n.tr("settings.automation.trigger.appLaunched")): \(app)"
        case .focusTimerStarted:
            return OmniL10n.tr("settings.automation.trigger.focusStarted")
        case .focusTimerCompleted:
            return OmniL10n.tr("settings.automation.trigger.focusCompleted")
        }
    }

    private func actionLabel(_ action: OmniAutomationAction) -> String {
        switch action {
        case .muteOutput:
            return OmniL10n.tr("settings.automation.action.muteOutput")
        case .muteMicrophone:
            return OmniL10n.tr("settings.automation.action.muteMic")
        case .selectAudioOutputUID(let uid):
            return uid
        case .engageAwake(let mode):
            return OmniL10n.tr(mode == .displayAlwaysOn ? "settings.automation.action.awakeDisplay" : "settings.automation.action.awakeLock")
        case .disengageAwake:
            return OmniL10n.tr("appIntents.awakeDisengaged")
        case .pauseClipboard:
            return OmniL10n.tr("settings.automation.action.pauseClipboard")
        case .applySceneProfile(let profile):
            return OmniL10n.tr(profile == .batterySaver ? "settings.automation.action.batterySaver" : "settings.automation.action.deskProfile")
        case .setRefreshCadence:
            return OmniL10n.tr("settings.automation.action.powerSaverCadence")
        case .delaySeconds(let seconds):
            return OmniL10n.trFormat("settings.automation.action.delaySecondsFormat", seconds)
        case .setDarkMode(let enabled):
            return OmniL10n.tr(enabled ? "settings.automation.action.darkModeOn" : "settings.automation.action.darkModeOff")
        case .setNightShift(let enabled):
            return "\(OmniL10n.tr("console.system.nightShift")): \(enabled ? "ON" : "OFF")"
        case .setTrueTone(let enabled):
            return "\(OmniL10n.tr("console.system.trueTone")): \(enabled ? "ON" : "OFF")"
        case .startFocusTimer(let minutes):
            return OmniL10n.trFormat("console.focusTimer.startMinutes", minutes)
        case .ejectAllExternalVolumes:
            return OmniL10n.tr("console.drill.vitals.ejectAllExternal")
        case .showLiveHUD(let title, _):
            return "HUD: \(title)"
        }
    }
}

private struct OmniAppleIntelligenceCardBody: View {
    let status: OmniAppleIntelligenceStatus
    let isRunningSelfTest: Bool
    let selfTestMessage: String?
    let brandAccent: Color
    let onRefresh: () -> Void
    let onRunSelfTest: () -> Void
    let onAppearRefresh: () -> Void
    let onOpenSystemSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label(OmniL10n.tr("settings.ai.statusLabel"), systemImage: "sparkles")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text(statusText)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(statusColor.opacity(0.14))
                    )
            }

            HStack(spacing: 8) {
                Button(OmniL10n.tr("settings.ai.btn.refresh")) {
                    onRefresh()
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: false)

                Button {
                    onRunSelfTest()
                } label: {
                    HStack(spacing: 5) {
                        if isRunningSelfTest {
                            ProgressView()
                                .controlSize(.mini)
                        }
                        Text(OmniL10n.tr("settings.ai.btn.selfTest"))
                    }
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: status.isAvailable, tint: brandAccent)
                .disabled(isRunningSelfTest)

                if !status.isAvailable {
                    Button(OmniL10n.tr("settings.ai.btn.openSystemSettings")) {
                        onOpenSystemSettings()
                    }
                    .controlSize(.small)
                    .omniGlassActionButton(prominent: false)
                }

                Spacer()
            }

            Text(OmniAppleIntelligenceService.runtimeDiagnostics().summaryLine)
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let selfTestMessage, !selfTestMessage.isEmpty {
                Text(selfTestMessage)
                    .font(.caption)
                    .foregroundStyle(status.isAvailable ? brandAccent : .orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill((status.isAvailable ? brandAccent : Color.orange).opacity(0.10))
                    )
            }

            Divider()

            Text(OmniL10n.tr("settings.ai.capabilitiesSummary"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(OmniL10n.tr("settings.ai.appIntentsSummary"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            onAppearRefresh()
        }
    }

    private var statusText: String {
        switch status {
        case .available:
            return OmniL10n.tr("settings.ai.status.available")
        case .requiresMacOS26:
            return OmniL10n.tr("settings.ai.status.requiresMacOS26")
        case .deviceNotEligible:
            return OmniL10n.tr("settings.ai.status.deviceNotEligible")
        case .notEnabled:
            return OmniL10n.tr("settings.ai.status.notEnabled")
        case .modelNotReady:
            return OmniL10n.tr("settings.ai.status.modelNotReady")
        case .unavailable:
            return OmniL10n.tr("settings.ai.status.unavailable")
        }
    }

    private var statusColor: Color {
        switch status {
        case .available:
            return brandAccent
        case .notEnabled, .modelNotReady:
            return .orange
        case .requiresMacOS26, .deviceNotEligible, .unavailable:
            return .secondary
        }
    }
}

private struct OmniDeskProfilesCardBody: View {
    let scene: OmniSceneState
    @ObservedObject var viewModel: OmniConsoleViewModel
    let brandAccent: Color

    @State private var draftName: String = ""
    @State private var bindCurrentDisplays: Bool = true

    private var hasExternalDisplays: Bool {
        OmniDeskProfileMatcher.displaySignature(for: scene.ddcDisplays, builtinDisplayID: scene.builtinDisplayID) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if scene.deskProfiles.isEmpty {
                Text(OmniL10n.tr("settings.deskProfile.empty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(scene.deskProfiles) { profile in
                    let isActive = scene.activeDeskProfileID == profile.id
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: isActive ? "display.2" : "display")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isActive ? brandAccent : .secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(profile.name)
                                    .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                                if profile.autoApplyDisplaySignature != nil {
                                    Text(OmniL10n.tr("settings.deskProfile.autoBindBadge"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(brandAccent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(brandAccent.opacity(0.14)))
                                }
                            }

                            let displayCountText = OmniL10n.trFormat("settings.deskProfile.displaysCount", profile.displayBrightnesses.count)
                            let audioText = profile.audioOutputName ?? OmniL10n.tr("settings.profile.deskAudioOutput.none")
                            Text("\(displayCountText) · \(audioText)")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Button(OmniL10n.tr("settings.deskProfile.applyButton")) {
                            viewModel.onApplyDeskProfile(profile.id)
                        }
                        .controlSize(.mini)
                        .omniGlassActionButton(
                            prominent: true,
                            tint: isActive ? brandAccent : .secondary,
                            placement: .listRow
                        )

                        Button(role: .destructive) {
                            viewModel.onDeleteDeskProfile(profile.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }
            }

            Divider()

            HStack(spacing: 8) {
                TextField(OmniL10n.tr("settings.deskProfile.namePlaceholder"), text: $draftName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)

                Button(OmniL10n.tr("settings.deskProfile.captureButton")) {
                    viewModel.onCaptureDeskProfile(draftName, hasExternalDisplays && bindCurrentDisplays)
                    draftName = ""
                }
                .controlSize(.small)
                .omniGlassActionButton(prominent: true, tint: brandAccent)
            }

            Toggle(OmniL10n.tr("settings.deskProfile.autoBindToggle"), isOn: $bindCurrentDisplays)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.caption)
                .disabled(!hasExternalDisplays)
        }
    }
}

/// 关于弹窗离线展示的隐私政策、服务条款与开源协议类型
private enum OmniLegalDocumentKind: String, Identifiable, Sendable {
    case privacy
    case terms
    case license

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .privacy: return "about.privacyPolicy"
        case .terms: return "about.termsOfUse"
        case .license: return "about.openSourceLicense"
        }
    }

    var bodyKey: String {
        switch self {
        case .privacy: return "about.legal.privacyBody"
        case .terms: return "about.legal.termsBody"
        case .license: return "about.legal.licenseSummary"
        }
    }

    var websiteURL: String {
        switch self {
        case .privacy: return "https://torus.lunvexai.com/privacy.html"
        case .terms: return "https://torus.lunvexai.com/terms.html"
        case .license: return "https://torus.lunvexai.com/license.html"
        }
    }
}

/// 离线法律条款与 Apache 2.0 声明弹窗阅读器
@MainActor
private struct OmniLegalDocumentSheetView: View {
    let kind: OmniLegalDocumentKind
    let brandAccent: Color
    let onOpenExternalLink: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let apacheLicenseNoticeAndHeader = """
    Torus
    Copyright 2026 LunvexAI / Torus contributors

    This product includes software developed at
    Torus (https://torus.lunvexai.com) and
    https://github.com/LunvexAI/Torus.

    --------------------------------------------------------------------

                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

    Licensed under the Apache License, Version 2.0 (the "License");
    you may not use this file except in compliance with the License.
    You may obtain a copy of the License at

        http://www.apache.org/licenses/LICENSE-2.0

    Unless required by applicable law or agreed to in writing, software
    distributed under the License is distributed on an "AS IS" BASIS,
    WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    See the License for the specific language governing permissions and
    limitations under the License.
    """

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(OmniL10n.tr(kind.titleKey))
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Text("Apache-2.0")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(OmniL10n.tr(kind.bodyKey))
                        .font(.system(size: 12.5))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if kind == .license {
                        Text(Self.apacheLicenseNoticeAndHeader)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(.vertical, 4)
            }

            Divider()

            HStack {
                Button(OmniL10n.tr("about.legal.viewOnline")) {
                    onOpenExternalLink(kind.websiteURL)
                }
                .omniGlassActionButton(prominent: false, tint: brandAccent)

                Spacer()

                Button(OmniL10n.tr("about.legal.done")) {
                    dismiss()
                }
                .omniGlassActionButton(prominent: true, tint: brandAccent)
            }
            .controlSize(.small)
        }
        .padding(20)
        .frame(width: 560, height: 480)
    }
}
#endif
