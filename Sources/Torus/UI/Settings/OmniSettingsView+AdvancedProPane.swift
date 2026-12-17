import Foundation
import TorusCore
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

// MARK: - 独立复用的专业设置卡片组件（分别归入电源、性能、智能三大频道）
extension OmniSettingsView {
    /// 可选特权电源守护进程设置卡（统一归口于「电源与防休眠」）
    @ViewBuilder
    var privilegedHelperSettingsCard: some View {
        settingsCard(title: OmniL10n.tr("settings.powerHelper.section"), hintKey: "settings.powerHelper.hint") {
                HStack(spacing: 8) {
                    Circle()
                        .fill(scene.privilegedHelperStatus == .enabled ? brandAccent : (scene.privilegedHelperStatus == .requiresApproval ? Color.orange : Color.secondary.opacity(0.45)))
                        .frame(width: 7, height: 7)
                    Text(OmniL10n.tr("powerHelper.status." + scene.privilegedHelperStatus.rawValue))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button(OmniL10n.tr("settings.powerHelper.btn.refresh")) {
                        viewModel.onRefreshPrivilegedHelperStatus()
                    }
                    .controlSize(.mini)
                    .omniGlassActionButton(prominent: false)
                }

                HStack(spacing: 8) {
                    if scene.privilegedHelperStatus == .enabled {
                        Button(OmniL10n.tr("settings.powerHelper.btn.unregister")) {
                            viewModel.onUnregisterPrivilegedHelper()
                        }
                        .omniGlassActionButton(prominent: false, tint: .orange)
                    } else if scene.privilegedHelperStatus == .requiresApproval {
                        Button(OmniL10n.tr("settings.powerHelper.btn.openLoginItems")) {
                            viewModel.onOpenLoginItemsSettings()
                        }
                        .omniGlassActionButton(prominent: true, tint: .orange)
                    } else {
                        Button(OmniL10n.tr("settings.powerHelper.btn.register")) {
                            viewModel.onRegisterPrivilegedHelper()
                        }
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                    }
                    Spacer()
                }
                .controlSize(.small)

                if let errMsg = viewModel.powerHelperLastError, !errMsg.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Text(OmniL10n.trFormat("settings.powerHelper.lastError", errMsg))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 2)
                }
        }
    }

    /// 本地 JSON 图标插件配置卡（统一归口于「场景、自动化与 AI」）
    @ViewBuilder
    var localJSONPluginSettingsCard: some View {
        settingsCard(title: OmniL10n.tr("settings.section.localPlugin"), hintKey: "settings.hint.localPlugin") {
                labeledToggle("settings.advanced.plugin.toggleCapsule", hintKey: "settings.advanced.plugin.toggleCapsuleHint", isOn: Binding(
                    get: { scene.isCapsuleEnabled(.plugin) },
                    set: { viewModel.onUpdateCapsuleEnabled(.plugin, $0) }
                ))
                Divider()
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
                OmniGlassControlGroup(spacing: 8) {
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
                }

                if viewModel.availableLocalPlugins.count > 1 {
                    Divider()
                    HStack(spacing: 8) {
                        Text(OmniL10n.tr("settings.plugin.activePicker"))
                            .font(.system(size: 12))
                        Spacer()
                        Picker("", selection: Binding(
                            get: { scene.preferredLocalPluginID ?? viewModel.availableLocalPlugins.first?.pluginID ?? "" },
                            set: { viewModel.onSelectPreferredLocalPlugin($0.isEmpty ? nil : $0) }
                        )) {
                            ForEach(viewModel.availableLocalPlugins, id: \.pluginID) { item in
                                Text("\(item.pluginName) (\(item.topLabel))").tag(item.pluginID)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 240)
                    }
                }

                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(OmniL10n.tr("settings.plugin.gallery.title"))
                        .font(.system(size: 12, weight: .semibold))
                    Text(OmniL10n.tr("settings.plugin.gallery.hint"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(OmniLocalIconPluginTemplate.builtInTemplates) { template in
                        let parsed = template.initialData.accentHex.flatMap { OmniHexColorParser.parse($0) }
                        let badgeColor: Color = parsed.map {
                            Color(red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.alpha)
                        } ?? brandAccent
                        let isInstalled = viewModel.availableLocalPlugins.contains { $0.pluginID == template.manifest.id }
                        let isActive = scene.showsPluginCapsule && (
                            scene.localPluginSnapshot?.pluginID == template.manifest.id
                                || scene.preferredLocalPluginID == template.manifest.id
                        )
                        HStack(spacing: 10) {
                            VStack(spacing: 1) {
                                Text(template.manifest.label)
                                    .font(.system(size: 8.5, weight: .bold).monospaced())
                                    .foregroundStyle(.secondary)
                                Text(template.initialData.value)
                                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(badgeColor)
                            }
                            .frame(width: 50, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(badgeColor.opacity(0.12))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(badgeColor.opacity(isActive ? 0.80 : 0.32), lineWidth: isActive ? 1.2 : 0.75)
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Label(OmniL10n.tr(template.titleKey), systemImage: template.symbolName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(OmniL10n.tr(template.descriptionKey))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }

                            Spacer(minLength: 4)

                            HStack(spacing: 6) {
                                Button {
                                    viewModel.onCopyPluginTemplateCommand(template)
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10.5))
                                }
                                .help(OmniL10n.tr("settings.plugin.copyCommand"))
                                .omniGlassActionButton(prominent: false, placement: .listRow)
                                .controlSize(.mini)

                                if isActive {
                                    Text(OmniL10n.tr("settings.plugin.gallery.activeBadge"))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(badgeColor)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(badgeColor.opacity(0.16)))
                                } else {
                                    Button(OmniL10n.tr(isInstalled ? "settings.plugin.gallery.switchActive" : "settings.plugin.gallery.install")) {
                                        viewModel.onInstallPluginTemplate(template)
                                    }
                                    .controlSize(.mini)
                                    .omniGlassActionButton(prominent: true, tint: badgeColor, placement: .listRow)
                                }
                            }
                        }
                        .padding(7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isActive ? badgeColor.opacity(0.08) : Color.primary.opacity(0.035))
                        )
                    }
                }

                settingsHint("settings.plugin.securityHint")
        }
    }

    /// 底层性能遥测分频调优与传感器开关卡（统一归口于「性能与传感器」）
    @ViewBuilder
    var systemVitalsTuningCard: some View {
        settingsCard(title: OmniL10n.tr("section.systemVitals"), hintKey: "settings.hint.temperatureMonitoring") {
                HStack(spacing: 8) {
                    Text(OmniL10n.tr("settings.vitals.cadencePreset.label"))
                        .font(.system(size: 12))
                    Spacer(minLength: 6)
                    let activePreset = scene.hardwareRefreshSchedule.matchedPreset
                    ForEach(OmniRefreshCadencePreset.allCases) { preset in
                        let selected = (activePreset == preset)
                        Button {
                            viewModel.onUpdateHardwareRefreshSchedule(preset.schedule)
                        } label: {
                            Text(OmniL10n.tr("settings.vitals.cadencePreset." + preset.rawValue))
                                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(selected ? brandAccent.opacity(0.16) : Color.primary.opacity(0.06))
                                .foregroundStyle(selected ? brandAccent : Color.primary.opacity(0.85))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(selected ? brandAccent.opacity(0.45) : Color.clear, lineWidth: 0.9)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Divider()
                labeledToggle("settings.vitals.toggle.temperatureMonitoring", hintKey: "settings.hint.temperatureMonitoring", isOn: Binding(
                    get: { scene.showsTemperatureMonitoring },
                    set: { viewModel.onUpdateShowsTemperatureMonitoring($0) }
                ))
                Divider()
                labeledToggle("settings.vitals.toggle.includePurgeableMemory", hintKey: "settings.hint.includePurgeableMemory", isOn: Binding(
                    get: { scene.includesPurgeableInUsedMemory },
                    set: { viewModel.onUpdateIncludesPurgeableInUsedMemory($0) }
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
#endif
