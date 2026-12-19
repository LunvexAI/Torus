import SwiftUI
import TorusCore

/// 统一主面板内的「工作休息提醒」详情与快捷设置页（复用主面板 Liquid Glass 材质、主题色与收起/切换逻辑）
struct OmniWorkBreakDetailsView: View {
    @ObservedObject private var controller = OmniWorkBreakController.shared
    @Environment(\.colorScheme) private var colorScheme
    let accentTheme: OmniAccentTheme
    let visualTheme: OmniVisualTheme
    let onOpenFullSettings: () -> Void

    @State private var isAddingCustom: Bool = false
    @State private var newTitle: String = ""
    @State private var newInterval: Int = 30

    private var accentColor: Color {
        OmniDesign.accent(for: accentTheme, visualTheme: visualTheme, colorScheme: colorScheme)
    }

    private var configBinding: Binding<OmniWorkBreakConfig> {
        Binding(
            get: { controller.config },
            set: { controller.updateConfig($0) }
        )
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { timeline in
            let now = timeline.date
            VStack(alignment: .leading, spacing: 10) {
                // 1. 状态与总开关卡片
                cardContainer {
                    HStack(spacing: 8) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(accentColor)
                        Text(OmniL10n.tr("workBreak.title"))
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(controller.config.isEnabled ? controller.snapshot.formattedRemaining(at: now) : OmniL10n.tr("workBreak.phase.disabled"))
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(accentColor)
                        Toggle("", isOn: configBinding.isEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    if controller.config.isEnabled {
                        ProgressView(value: controller.snapshot.progress(at: now))
                            .progressViewStyle(.linear)
                            .tint(accentColor)

                    HStack(spacing: 8) {
                        Text(OmniL10n.trFormat(
                            "workBreak.card.summary",
                            controller.snapshot.todayCompletedBreaks,
                            controller.config.dailyBreakGoal,
                            controller.snapshot.todayWaterCount
                        ))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        Spacer()
                        Text(OmniL10n.trFormat("workBreak.stat.daysFormat", controller.snapshot.streakDays))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accentColor.opacity(0.16), in: Capsule())
                            .foregroundStyle(accentColor)
                    }

                    HStack(spacing: 6) {
                        Button(OmniL10n.tr("workBreak.action.startBreak")) {
                            controller.startBreakFullScreenNow()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(accentColor)

                        Button(OmniL10n.tr("workBreak.action.snooze")) {
                            controller.snooze()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(OmniL10n.tr("workBreak.action.logWater")) {
                            controller.logWater()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Spacer(minLength: 0)

                        Button(OmniL10n.tr("workBreak.action.testReminder")) {
                            controller.sendTestReminder()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            // 2. 快捷节律与提醒样式设置（无需跳去设置窗口即可就地调整）
            cardContainer {
                Text(OmniL10n.tr("workBreak.rhythm.title"))
                    .font(.system(size: 12, weight: .semibold))

                compactPresetRow(
                    label: OmniL10n.tr("workBreak.label.work"),
                    unit: OmniL10n.tr("workBreak.unit.minute"),
                    value: configBinding.workMinutes,
                    range: 5...180,
                    presets: [25, 45, 60, 90]
                )
                compactPresetRow(
                    label: OmniL10n.tr("workBreak.label.break"),
                    unit: OmniL10n.tr("workBreak.unit.minute"),
                    value: Binding(
                        get: { controller.config.shortBreakMinutes },
                        set: { val in
                            var next = controller.config
                            next.shortBreakMinutes = val
                            next.longBreakMinutes = val
                            controller.updateConfig(next)
                        }
                    ),
                    range: 1...60,
                    presets: [3, 5, 10, 15]
                )

                Divider()

                OmniSegmentedControl(
                    selection: configBinding.reminderStyle,
                    options: [
                        OmniSegmentedControl.Option(value: .cornerOverlay, title: OmniL10n.tr("workBreak.style.corner")),
                        OmniSegmentedControl.Option(value: .systemNotification, title: OmniL10n.tr("workBreak.style.system")),
                        OmniSegmentedControl.Option(value: .fullScreenOverlay, title: OmniL10n.tr("workBreak.style.fullscreen"))
                    ],
                    theme: accentTheme
                )
            }

            // 3. 护眼 / 饮水 / 自定义提醒就地开关与新增
            cardContainer {
                HStack {
                    Text(OmniL10n.tr("workBreak.dropdown.remindersTitle"))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button {
                        isAddingCustom.toggle()
                    } label: {
                        Label(OmniL10n.tr("workBreak.custom.add"), systemImage: isAddingCustom ? "xmark" : "plus")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                // 内置护眼开关
                HStack(spacing: 8) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(controller.config.eyeRestEnabled ? accentColor : .secondary)
                        .frame(width: 16)
                    Text(OmniL10n.tr("workBreak.dropdown.eyeRest"))
                        .font(.system(size: 11.5))
                    Spacer()
                    if controller.config.isEnabled && controller.config.eyeRestEnabled {
                        Text(OmniWorkBreakSnapshot.formattedCountdown(until: controller.snapshot.nextEyeRestDate, at: now))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accentColor)
                    } else {
                        Text(OmniL10n.trFormat("workBreak.custom.everyMinutes", controller.config.eyeRestIntervalMinutes))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Toggle("", isOn: configBinding.eyeRestEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }

                // 内置饮水开关
                HStack(spacing: 8) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(controller.config.waterReminderEnabled ? accentColor : .secondary)
                        .frame(width: 16)
                    Text(OmniL10n.tr("workBreak.dropdown.water"))
                        .font(.system(size: 11.5))
                    Spacer()
                    if controller.config.isEnabled && controller.config.waterReminderEnabled {
                        Text(OmniWorkBreakSnapshot.formattedCountdown(until: controller.snapshot.nextWaterDate, at: now))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accentColor)
                    } else {
                        Text(OmniL10n.trFormat("workBreak.custom.everyMinutes", controller.config.waterReminderIntervalMinutes))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Toggle("", isOn: configBinding.waterReminderEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }

                // 自定义提醒列表
                ForEach(controller.config.customReminders) { rem in
                    HStack(spacing: 8) {
                        Image(systemName: rem.iconName)
                            .font(.system(size: 11))
                            .foregroundStyle(rem.isEnabled ? accentColor : .secondary)
                            .frame(width: 16)
                        Text(rem.title)
                            .font(.system(size: 11.5))
                            .lineLimit(1)
                        Spacer()
                        if controller.config.isEnabled && rem.isEnabled {
                            Text(OmniWorkBreakSnapshot.formattedCountdown(until: controller.snapshot.nextCustomReminderDates[rem.id], at: now))
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(accentColor)
                        } else {
                            Text(OmniL10n.trFormat("workBreak.custom.everyMinutes", rem.intervalMinutes))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            controller.previewCustomReminder(rem)
                        } label: {
                            Image(systemName: "play.circle")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        Toggle("", isOn: Binding(
                            get: { rem.isEnabled },
                            set: { on in
                                var updated = rem
                                updated.isEnabled = on
                                controller.updateCustomReminder(updated)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }
                }

                if isAddingCustom {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(OmniL10n.tr("workBreak.custom.titlePlaceholder"), text: $newTitle)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                        compactPresetRow(
                            label: OmniL10n.tr("workBreak.custom.intervalLabel"),
                            unit: OmniL10n.tr("workBreak.unit.minute"),
                            value: $newInterval,
                            range: 1...720,
                            presets: [15, 30, 45, 60]
                        )
                        HStack {
                            Spacer()
                            Button(OmniL10n.tr("workBreak.custom.save")) {
                                controller.addCustomReminder(OmniCustomReminder(
                                    title: newTitle,
                                    intervalMinutes: newInterval,
                                    isEnabled: true
                                ))
                                newTitle = ""
                                isAddingCustom = false
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .tint(accentColor)
                            .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }

            // 4. 底部直达完整统计与通知权限设置
            HStack {
                Spacer()
                Button(action: onOpenFullSettings) {
                    Label(OmniL10n.tr("workBreak.action.openSettings"), systemImage: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            }
        }
    }

    private func cardContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    private func compactPresetRow(
        label: String,
        unit: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        presets: [Int]
    ) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11.5))
                .lineLimit(1)
            Spacer(minLength: 4)
            ForEach(presets, id: \.self) { p in
                let selected = value.wrappedValue == p
                Button {
                    value.wrappedValue = p
                } label: {
                    Text("\(p)")
                        .font(.system(size: 10.5, weight: selected ? .semibold : .regular, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(selected ? accentColor.opacity(0.22) : Color.primary.opacity(0.06)))
                        .foregroundStyle(selected ? accentColor : .primary.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            TextField("", value: Binding(
                get: { value.wrappedValue },
                set: { value.wrappedValue = min(range.upperBound, max(range.lowerBound, $0)) }
            ), format: .number)
            .textFieldStyle(.plain)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .multilineTextAlignment(.center)
            .frame(width: 34, height: 20)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.08)))
            Text(unit)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
    }
}
