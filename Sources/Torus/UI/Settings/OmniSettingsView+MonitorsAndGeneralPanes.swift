import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#if canImport(ServiceManagement)
import ServiceManagement
#endif

// MARK: - 左侧分组侧栏设置：面板监控、通用热键、关于更新与共用组件
extension OmniSettingsView {
    // MARK: 3. 面板与监控
    var panelAndMonitorsSettingsPane: some View {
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
                Text(OmniL10n.tr("settings.panel.backdropStyle"))
                    .font(.system(size: 12))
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
            }

            settingsCard(title: OmniL10n.tr("settings.panel.section.interaction"), hintKey: "settings.hint.rightClickAction") {
                Picker(OmniL10n.tr("picker.rightClickAction"), selection: Binding(
                    get: { scene.rightClickAction },
                    set: { viewModel.onUpdateRightClickAction($0) }
                )) {
                    ForEach(OmniRightClickAction.allCases) { action in
                        Text(OmniL10n.tr("rightClick." + action.rawValue)).tag(action)
                    }
                }
                .frame(maxWidth: 460, alignment: .leading)
                Divider()
                labeledToggle("settings.panel.toggle.hoverExpand", hintKey: "settings.hint.hoverExpand", isOn: Binding(
                    get: { scene.enablesHoverToOpenPanel },
                    set: { viewModel.onUpdateEnablesHoverToOpenPanel($0) }
                ))
                Divider()
                labeledToggle("settings.panel.toggle.rememberRoute", hintKey: "settings.hint.rememberRoute", isOn: Binding(
                    get: { scene.remembersLastPanelRoute },
                    set: { viewModel.onUpdateRemembersLastPanelRoute($0) }
                ))
            }

            settingsCard(title: OmniL10n.tr("settings.panel.section.scroll"), hintKey: "settings.hint.panelScroll") {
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

            settingsCard(title: OmniL10n.tr("settings.input.section.label"), hintKey: "settings.hint.pinyinLabel") {
                labeledToggle("settings.input.toggle.zhong", hintKey: "settings.hint.pinyinZhong", isOn: Binding(
                    get: { scene.usesZhongForPinyinLabel },
                    set: { viewModel.onUpdateUsesZhongForPinyinLabel($0) }
                ))
            }

            settingsCard(title: OmniL10n.tr("section.systemVitals"), hintKey: "settings.hint.temperatureMonitoring") {
                labeledToggle("settings.vitals.toggle.temperatureMonitoring", hintKey: "settings.hint.temperatureMonitoring", isOn: Binding(
                    get: { scene.showsTemperatureMonitoring },
                    set: { viewModel.onUpdateShowsTemperatureMonitoring($0) }
                ))
                Divider()
                Picker(OmniL10n.tr("settings.vitals.label.fastRefreshInterval"), selection: Binding(
                    get: { scene.hardwareRefreshSchedule.fastMetricsIntervalSeconds },
                    set: { next in
                        var updated = scene.hardwareRefreshSchedule
                        updated.fastMetricsIntervalSeconds = next
                        viewModel.onUpdateHardwareRefreshSchedule(updated)
                    }
                )) {
                    ForEach([1, 2, 3, 5, 10], id: \.self) { sec in
                        Text(OmniL10n.trFormat("settings.general.seconds", sec)).tag(sec)
                    }
                }
                .frame(maxWidth: 460, alignment: .leading)
                Divider()
                Picker(OmniL10n.tr("settings.vitals.label.slowRefreshInterval"), selection: Binding(
                    get: { scene.hardwareRefreshSchedule.slowMetricsIntervalSeconds },
                    set: { next in
                        var updated = scene.hardwareRefreshSchedule
                        updated.slowMetricsIntervalSeconds = next
                        viewModel.onUpdateHardwareRefreshSchedule(updated)
                    }
                )) {
                    ForEach([2, 4, 6, 10, 15, 30], id: \.self) { sec in
                        Text(OmniL10n.trFormat("settings.general.seconds", sec)).tag(sec)
                    }
                }
                .frame(maxWidth: 460, alignment: .leading)
                settingsHint("settings.hint.vitalsRefreshSchedule")
            }
        }
    }

    // MARK: 4. 通用与热键
    var generalAndHotKeysSettingsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.general.section.accentTheme"), hintKey: "settings.hint.accentTheme") {
                HStack(spacing: 6) {
                    ForEach(OmniAccentTheme.allCases) { theme in
                        let selected = (scene.accentTheme == theme)
                        let swatch = OmniDesign.accent(for: theme, colorScheme: colorScheme)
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
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(selected ? swatch.opacity(0.18) : Color.primary.opacity(0.05))
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(selected ? swatch.opacity(0.55) : Color.clear, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.language"), hintKey: "settings.hint.language") {
                HStack {
                    Text(OmniL10n.tr("label.languageSelection"))
                        .font(.system(size: 12))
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
                    .frame(width: 180)
                }
            }

            settingsCard(title: OmniL10n.tr("settings.general.section.hotKeys"), hintKey: "settings.hint.hotKeys") {
                hotKeyRow(titleKey: "settings.hotKey.togglePanel", action: .togglePanel)
                Divider()
                hotKeyRow(titleKey: "settings.hotKey.toggleClipboard", action: .toggleClipboard)
                Divider()
                hotKeyRow(titleKey: "settings.hotKey.toggleAwake", action: .toggleAwake)
                Divider()
                hotKeyRow(titleKey: "settings.hotKey.toggleMicMute", action: .toggleMicMute)
            }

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
                            Spacer()
                            Button(OmniL10n.tr("settings.transfer.btn.cancel")) {
                                viewModel.onCancelPendingSettingsImport()
                            }
                            .controlSize(.small)
                            Button(OmniL10n.tr("settings.transfer.btn.confirmImport")) {
                                viewModel.onConfirmPendingSettingsImport()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(brandAccent)
                            .controlSize(.small)
                        }
                    }
                }
            }

            settingsCard(title: OmniL10n.tr("settings.section.systemSettings")) {
                HStack(spacing: 8) {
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

    // MARK: 7. 关于与更新
    var aboutAndUpdatesSettingsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard(title: OmniL10n.tr("settings.section.about")) {
                OmniAboutUpdatesSectionView(
                    scene: scene,
                    viewModel: viewModel,
                    brandAccent: brandAccent
                )
            }
        }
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
                .buttonStyle(.borderedProminent)
                .tint(tint)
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
            .buttonStyle(.bordered)
            .tint(isRecording ? .orange : .primary)
            .controlSize(.small)

            if combo != nil {
                Button(OmniL10n.tr("settings.hotKey.clear")) {
                    stopRecording()
                    onChanged(nil)
                }
                .controlSize(.mini)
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

    var body: some View {
        let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(nsImage: OmniWidgetRenderer.renderDockIcon(scene: scene, pixelSize: 64))
                    .resizable()
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(OmniL10n.tr("app.brandName")) v\(updater.currentVersion) (\(updater.buildNumber))")
                        .font(.system(size: 14, weight: .bold))
                    Text(OmniL10n.tr("about.description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(OmniL10n.tr("about.openSource")) {
                            viewModel.onOpenExternalLink("https://github.com/LunvexAI/Torus")
                        }
                        Button(OmniL10n.tr("about.releases")) {
                            updater.openReleasePage()
                        }
                    }
                    .controlSize(.mini)
                    .padding(.top, 2)
                }
            }

            Divider()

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
                .buttonStyle(.borderedProminent)
                .tint(brandAccent)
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
        case .updateAvailable(let latest, let releaseURL, let dmgURL, _):
            HStack(spacing: 8) {
                Label(
                    OmniL10n.trFormat("settings.updater.status.updateAvailable", latest),
                    systemImage: "arrow.down.circle.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(brandAccent)
                Spacer()
                if let dmgURL {
                    Button(OmniL10n.tr("settings.updater.btn.downloadDMG")) {
                        updater.openDownload(url: dmgURL, mirror: scene.preferredReleaseMirror)
                    }
                    .controlSize(.mini)
                    .buttonStyle(.borderedProminent)
                    .tint(brandAccent)
                }
                Button(OmniL10n.tr("settings.updater.btn.viewRelease")) {
                    updater.openDownload(url: releaseURL, mirror: .direct)
                }
                .controlSize(.mini)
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
#endif
