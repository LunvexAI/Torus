import SwiftUI
import TorusCore

/// 「性能与传感器」页内的逐项设备采集开关矩阵卡片（预设切换 + 7 项独立开关 + 资源开销标签）
struct OmniVitalsCollectorMatrixCard: View {
    @ObservedObject private var collector = OmniVitalsCollectorController.shared
    @Environment(\.colorScheme) private var colorScheme
    let accentTheme: OmniAccentTheme
    let visualTheme: OmniVisualTheme
    let fastIntervalSeconds: Int
    let slowIntervalSeconds: Int
    let onLinkedCapsuleDisabled: (OmniMenuBarCapsuleKind) -> Void

    private var accentColor: Color {
        OmniDesign.accent(for: accentTheme, visualTheme: visualTheme, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(OmniL10n.tr("vitals.collector.title"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(OmniL10n.tr("vitals.collector.subtitle"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(OmniL10n.trFormat("vitals.collector.enabledCount", collector.flags.enabledCount, OmniVitalsCollectorKind.allCases.count))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accentColor.opacity(0.14), in: Capsule())
                    .foregroundStyle(accentColor)
            }

            HStack(spacing: 6) {
                ForEach(OmniVitalsCollectorPreset.allCases) { preset in
                    let isSelected = collector.flags.activePreset == preset
                    Button {
                        let prev = collector.flags
                        collector.applyPreset(preset)
                        notifyDisabledCapsules(from: prev, to: preset.flags)
                    } label: {
                        Text(OmniL10n.tr("vitals.collector.preset." + preset.rawValue))
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(isSelected ? accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(isSelected ? accentColor : .primary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }

            Divider()

            VStack(spacing: 6) {
                ForEach(OmniVitalsCollectorKind.allCases) { kind in
                    HStack(spacing: 8) {
                        Image(systemName: kind.systemImage)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(collector.flags.isEnabled(kind) ? accentColor : .secondary)
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(OmniL10n.tr("vitals.collector.kind." + kind.rawValue))
                                .font(.system(size: 12.5, weight: .medium))
                            Text(rowSubtitle(for: kind))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 6)

                        Text(OmniL10n.tr(kind.costLevelKey))
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(costColor(for: kind).opacity(0.14), in: Capsule())
                            .foregroundStyle(costColor(for: kind))

                        Toggle("", isOn: Binding(
                            get: { collector.flags.isEnabled(kind) },
                            set: { enabled in
                                collector.setEnabled(enabled, for: kind)
                                if !enabled, let capsule = kind.linkedMenuBarCapsule {
                                    onLinkedCapsuleDisabled(capsule)
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    private func rowSubtitle(for kind: OmniVitalsCollectorKind) -> String {
        switch kind {
        case .thermalAndFans, .diskAndVolumes, .topProcesses:
            return OmniL10n.trFormat("vitals.collector.cadenceSlow", slowIntervalSeconds)
        case .cpu, .memory, .gpu, .fps:
            return OmniL10n.trFormat("vitals.collector.cadenceFast", fastIntervalSeconds)
        }
    }

    private func costColor(for kind: OmniVitalsCollectorKind) -> Color {
        switch kind {
        case .cpu, .memory: return .green
        case .gpu, .fps: return accentColor
        case .thermalAndFans, .diskAndVolumes: return .orange
        case .topProcesses: return .red
        }
    }

    private func notifyDisabledCapsules(from prev: OmniVitalsCollectorFlags, to next: OmniVitalsCollectorFlags) {
        let newlyDisabled = next.disabledLinkedCapsules.subtracting(prev.disabledLinkedCapsules)
        for capsule in newlyDisabled {
            onLinkedCapsuleDisabled(capsule)
        }
    }
}
