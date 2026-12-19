import SwiftUI
import TorusCore
#if canImport(AppKit)
import AppKit
#endif
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

/// 设置中心「工作休息提醒」视图（满宽两端对齐排版、预设胶囊 + 自定义数字输入、自定义提醒增删改、通知权限引导、7 日统计）
struct OmniWorkBreakSettingsPane: View {
    @ObservedObject private var controller = OmniWorkBreakController.shared
    @Environment(\.colorScheme) private var colorScheme
    let accentTheme: OmniAccentTheme
    let visualTheme: OmniVisualTheme

    @State private var importResultText: String?
    @State private var isAddingCustomReminder: Bool = false
    @State private var newReminderTitle: String = ""
    @State private var newReminderBody: String = ""
    @State private var newReminderInterval: Int = 30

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
        VStack(alignment: .leading, spacing: 12) {
            statusAndToggleCard
            notificationPermissionCard
            reminderModeCard
            rhythmCard
            subRemindersCard
            customRemindersCard
            smartPauseCard
            weeklySummaryCard
        }
        .onAppear {
            controller.refreshNotificationAuthorizationStatus()
        }
    }

    private var statusAndToggleCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.title"),
            subtitle: OmniL10n.tr("workBreak.subtitle")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(OmniL10n.tr("workBreak.enable"))
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Toggle("", isOn: configBinding.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                if controller.config.isEnabled {
                    HStack(spacing: 10) {
                        statPill(label: OmniL10n.tr("workBreak.stat.phase"), value: phaseDisplayText)
                        statPill(
                            label: OmniL10n.tr("workBreak.stat.today"),
                            value: "\(controller.snapshot.todayCompletedBreaks)/\(controller.config.dailyBreakGoal)"
                        )
                        statPill(
                            label: OmniL10n.tr("workBreak.stat.streak"),
                            value: OmniL10n.trFormat("workBreak.stat.daysFormat", controller.snapshot.streakDays)
                        )
                        statPill(
                            label: OmniL10n.tr("workBreak.stat.water"),
                            value: "\(controller.snapshot.todayWaterCount)"
                        )
                    }

                    HStack(spacing: 8) {
                        Button(OmniL10n.tr("workBreak.action.startBreak")) {
                            controller.startBreakFullScreenNow()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accentColor)

                        Button(OmniL10n.tr("workBreak.action.snooze")) {
                            controller.snooze()
                        }
                        .buttonStyle(.bordered)

                        Button(OmniL10n.tr("workBreak.action.logWater")) {
                            controller.logWater()
                        }
                        .buttonStyle(.bordered)

                        Spacer(minLength: 0)

                        Button(OmniL10n.tr("workBreak.action.testReminder")) {
                            controller.sendTestReminder()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var notificationPermissionCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.permission.title"),
            subtitle: OmniL10n.tr("workBreak.permission.hint")
        ) {
            HStack(spacing: 10) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                Text(notificationStatusText)
                    .font(.system(size: 12.5, weight: .medium))
                Spacer(minLength: 8)

                switch controller.notificationAuthStatus {
                case .notDetermined:
                    Button(OmniL10n.tr("workBreak.permission.request")) {
                        controller.requestNotificationAuthorization()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentColor)
                case .denied:
                    Button(OmniL10n.tr("workBreak.permission.openSettings")) {
                        controller.openSystemNotificationSettings()
                    }
                    .buttonStyle(.bordered)
                case .authorized, .provisional:
                    Button(OmniL10n.tr("workBreak.permission.refresh")) {
                        controller.refreshNotificationAuthorizationStatus()
                    }
                    .buttonStyle(.bordered)
                case .unavailable:
                    Text(OmniL10n.tr("workBreak.permission.appOnly"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var reminderModeCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.style.title"),
            subtitle: OmniL10n.tr("workBreak.style.hint")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                OmniSegmentedControl(
                    selection: configBinding.reminderStyle,
                    options: [
                        OmniSegmentedControl.Option(value: .cornerOverlay, title: OmniL10n.tr("workBreak.style.corner")),
                        OmniSegmentedControl.Option(value: .systemNotification, title: OmniL10n.tr("workBreak.style.system")),
                        OmniSegmentedControl.Option(value: .fullScreenOverlay, title: OmniL10n.tr("workBreak.style.fullscreen"))
                    ],
                    theme: accentTheme
                )

                if controller.config.reminderStyle != .systemNotification {
                    HStack {
                        Text(OmniL10n.tr("workBreak.style.alsoSystem"))
                            .font(.system(size: 12.5))
                        Spacer()
                        Toggle("", isOn: configBinding.alsoSendSystemNotification)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }
            }
        }
    }

    private var rhythmCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.rhythm.title"),
            subtitle: OmniL10n.tr("workBreak.rhythm.hintSimple")
        ) {
            VStack(spacing: 10) {
                durationInputRow(
                    label: OmniL10n.tr("workBreak.label.work"),
                    unit: OmniL10n.tr("workBreak.unit.minute"),
                    value: configBinding.workMinutes,
                    range: 5...180,
                    presets: [25, 45, 60, 90]
                )
                Divider()
                durationInputRow(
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
                durationInputRow(
                    label: OmniL10n.tr("workBreak.label.snooze"),
                    unit: OmniL10n.tr("workBreak.unit.minute"),
                    value: configBinding.snoozeMinutes,
                    range: 1...30,
                    presets: [3, 5, 10, 15]
                )
                Divider()
                durationInputRow(
                    label: OmniL10n.tr("workBreak.label.dailyGoal"),
                    unit: OmniL10n.tr("workBreak.unit.times"),
                    value: configBinding.dailyBreakGoal,
                    range: 1...24,
                    presets: [4, 6, 8, 12]
                )
            }
        }
    }

    private var subRemindersCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.sub.title"),
            subtitle: OmniL10n.tr("workBreak.sub.hint")
        ) {
            VStack(spacing: 10) {
                HStack {
                    Text(OmniL10n.tr("workBreak.sub.eyeRest"))
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Toggle("", isOn: configBinding.eyeRestEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                if controller.config.eyeRestEnabled {
                    durationInputRow(
                        label: OmniL10n.tr("workBreak.label.eyeInterval"),
                        unit: OmniL10n.tr("workBreak.unit.minute"),
                        value: configBinding.eyeRestIntervalMinutes,
                        range: 10...60,
                        presets: [15, 20, 30, 45]
                    )
                }
                Divider()
                HStack {
                    Text(OmniL10n.tr("workBreak.sub.water"))
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Toggle("", isOn: configBinding.waterReminderEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                if controller.config.waterReminderEnabled {
                    durationInputRow(
                        label: OmniL10n.tr("workBreak.label.waterInterval"),
                        unit: OmniL10n.tr("workBreak.unit.minute"),
                        value: configBinding.waterReminderIntervalMinutes,
                        range: 15...180,
                        presets: [30, 45, 60, 90]
                    )
                }
            }
        }
    }

    private var customRemindersCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.custom.title"),
            subtitle: OmniL10n.tr("workBreak.custom.subtitle")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if controller.config.customReminders.isEmpty && !isAddingCustomReminder {
                    Text(OmniL10n.tr("workBreak.custom.empty"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                ForEach(controller.config.customReminders) { rem in
                    HStack(spacing: 10) {
                        Image(systemName: rem.iconName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(rem.isEnabled ? accentColor : .secondary)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(rem.title)
                                .font(.system(size: 12.5, weight: .medium))
                            Text(rem.body.isEmpty
                                 ? OmniL10n.trFormat("workBreak.custom.everyMinutes", rem.intervalMinutes)
                                 : "\(rem.body) · \(OmniL10n.trFormat("workBreak.custom.everyMinutes", rem.intervalMinutes))")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        Button {
                            controller.previewCustomReminder(rem)
                        } label: {
                            Image(systemName: "play.circle")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help(OmniL10n.tr("workBreak.action.testReminder"))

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
                        .controlSize(.small)

                        Button {
                            controller.removeCustomReminder(id: rem.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }

                if isAddingCustomReminder {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(OmniL10n.tr("workBreak.custom.titlePlaceholder"), text: $newReminderTitle)
                            .textFieldStyle(.roundedBorder)
                        TextField(OmniL10n.tr("workBreak.custom.bodyPlaceholder"), text: $newReminderBody)
                            .textFieldStyle(.roundedBorder)
                        durationInputRow(
                            label: OmniL10n.tr("workBreak.custom.intervalLabel"),
                            unit: OmniL10n.tr("workBreak.unit.minute"),
                            value: $newReminderInterval,
                            range: 1...720,
                            presets: [15, 30, 45, 60]
                        )
                        HStack(spacing: 8) {
                            Spacer()
                            Button(OmniL10n.tr("workBreak.custom.cancel")) {
                                isAddingCustomReminder = false
                                newReminderTitle = ""
                                newReminderBody = ""
                            }
                            .buttonStyle(.bordered)
                            Button(OmniL10n.tr("workBreak.custom.save")) {
                                let rem = OmniCustomReminder(
                                    title: newReminderTitle,
                                    body: newReminderBody,
                                    intervalMinutes: newReminderInterval,
                                    isEnabled: true
                                )
                                controller.addCustomReminder(rem)
                                isAddingCustomReminder = false
                                newReminderTitle = ""
                                newReminderBody = ""
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(accentColor)
                            .disabled(newReminderTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                } else {
                    HStack {
                        Spacer()
                        Button {
                            isAddingCustomReminder = true
                        } label: {
                            Label(OmniL10n.tr("workBreak.custom.add"), systemImage: "plus")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var smartPauseCard: some View {
        OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.smart.title"),
            subtitle: OmniL10n.tr("workBreak.smart.hint")
        ) {
            VStack(spacing: 10) {
                HStack {
                    Text(OmniL10n.tr("workBreak.smart.meetingPause"))
                        .font(.system(size: 12.5))
                    Spacer()
                    Toggle("", isOn: configBinding.pauseDuringMeetings)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                Divider()
                HStack {
                    Text(OmniL10n.tr("workBreak.smart.activityPause"))
                        .font(.system(size: 12.5))
                    Spacer()
                    Toggle("", isOn: configBinding.pauseCountdownOnActivityDuringRest)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                Divider()
                durationInputRow(
                    label: OmniL10n.tr("workBreak.label.idleReset"),
                    unit: OmniL10n.tr("workBreak.unit.minute"),
                    value: configBinding.idleResetMinutes,
                    range: 3...60,
                    presets: [5, 10, 15, 20]
                )
                Divider()
                HStack {
                    Text(OmniL10n.tr("workBreak.smart.idleActionTitle"))
                        .font(.system(size: 12.5))
                    Spacer()
                    Toggle("", isOn: configBinding.autoLockDuringFullScreenBreak)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                if controller.config.autoLockDuringFullScreenBreak {
                    OmniSegmentedControl(
                        selection: configBinding.idleActionDuringFullScreenBreak,
                        options: [
                            OmniSegmentedControl.Option(value: .screenSaver, title: OmniL10n.tr("workBreak.smart.actionScreenSaver")),
                            OmniSegmentedControl.Option(value: .lockScreen, title: OmniL10n.tr("workBreak.smart.actionLockScreen"))
                        ],
                        theme: accentTheme
                    )
                    durationInputRow(
                        label: OmniL10n.tr("workBreak.label.autoLockDelay"),
                        unit: OmniL10n.tr("workBreak.unit.minute"),
                        value: Binding(
                            get: { max(1, controller.config.autoLockDelaySeconds / 60) },
                            set: { mins in
                                var next = controller.config
                                next.autoLockDelaySeconds = max(30, min(1800, mins * 60))
                                controller.updateConfig(next)
                            }
                        ),
                        range: 1...30,
                        presets: [1, 2, 3, 5]
                    )
                }
            }
        }
    }

    private var weeklySummaryCard: some View {
        let summaries = controller.dailySummaries(days: 14)
        let totalCompleted = summaries.reduce(0) { $0 + $1.completedBreaks }
        let peak = max(controller.config.dailyBreakGoal, summaries.map(\.completedBreaks).max() ?? 1, 1)
        let lastKey = summaries.last?.dayKey
        return OmniSettingsCardShell(
            title: OmniL10n.tr("workBreak.stats.title14"),
            subtitle: OmniL10n.tr("workBreak.stats.hint")
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text(OmniL10n.tr("workBreak.stats.days14"))
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(accentColor.opacity(0.18)))
                        .foregroundStyle(accentColor)
                    Spacer()
                    Text(OmniL10n.trFormat("workBreak.stats.totalBreaks", totalCompleted))
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                if totalCompleted == 0 {
                    Text(OmniL10n.tr("workBreak.stats.emptyHint"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(summaries) { day in
                        let isToday = day.dayKey == lastKey
                        let barHeight: CGFloat = day.completedBreaks > 0
                            ? max(12, CGFloat(day.completedBreaks) / CGFloat(peak) * 68)
                            : 6
                        let parts = day.dayKey.split(separator: "-")
                        let dateLabel: String = parts.count == 3
                            ? "\(parts[1])/\(parts[2])"
                            : String(day.dayKey.suffix(5))
                        VStack(spacing: 4) {
                            if day.completedBreaks > 0 {
                                Text("\(day.completedBreaks)")
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(isToday ? accentColor : .secondary)
                            } else {
                                Text("0")
                                    .font(.system(size: 8.5, design: .monospaced))
                                    .foregroundStyle(.secondary.opacity(0.55))
                            }
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(day.completedBreaks > 0 ? (isToday ? accentColor : accentColor.opacity(0.75)) : Color.primary.opacity(0.16))
                                .frame(height: barHeight)
                            Text(dateLabel)
                                .font(.system(size: 8.5, weight: isToday ? .bold : .regular, design: .monospaced))
                                .foregroundStyle(isToday ? accentColor : .secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 102, alignment: .bottom)
                .padding(.top, 2)

                Text(OmniL10n.tr("workBreak.stats.axisHint"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary.opacity(0.85))

                Divider()

                HStack(spacing: 8) {
                    Button(OmniL10n.tr("workBreak.data.export")) {
                        exportJSON()
                    }
                    .buttonStyle(.bordered)
                    Button(OmniL10n.tr("workBreak.data.import")) {
                        importJSON()
                    }
                    .buttonStyle(.bordered)
                    if let importResultText {
                        Text(importResultText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// 满宽两端对齐参数行：左标签 + 右侧（预设快捷胶囊 + 可直接输入数字的输入框 + 步进按钮 + 单位）
    private func durationInputRow(
        label: String,
        unit: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        presets: [Int]
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12.5))
                .lineLimit(1)

            Spacer(minLength: 10)

            HStack(spacing: 4) {
                ForEach(presets, id: \.self) { preset in
                    let isSelected = value.wrappedValue == preset
                    Button {
                        value.wrappedValue = preset
                    } label: {
                        Text("\(preset)")
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(isSelected ? accentColor.opacity(0.22) : Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(isSelected ? accentColor : .primary.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 3) {
                Button {
                    value.wrappedValue = max(range.lowerBound, value.wrappedValue - 1)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)

                TextField("", value: Binding(
                    get: { value.wrappedValue },
                    set: { value.wrappedValue = min(range.upperBound, max(range.lowerBound, $0)) }
                ), format: .number)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(width: 40, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )

                Button {
                    value.wrappedValue = min(range.upperBound, value.wrappedValue + 1)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            Text(unit)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
        }
    }

    private func statPill(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private var phaseDisplayText: String {
        switch controller.snapshot.phase {
        case .disabled: return OmniL10n.tr("workBreak.phase.disabled")
        case .offHours: return OmniL10n.tr("workBreak.phase.offHours")
        case .working: return controller.snapshot.formattedRemaining()
        case .breakDue: return OmniL10n.tr("workBreak.phase.due")
        case .resting: return controller.snapshot.formattedRemaining()
        case .snoozed: return controller.snapshot.formattedRemaining()
        case .pausedByIdle: return OmniL10n.tr("workBreak.phase.idle")
        case .pausedByMeeting: return OmniL10n.tr("workBreak.phase.meeting")
        case .pausedManual: return OmniL10n.tr("workBreak.phase.paused")
        }
    }

    private var statusColor: Color {
        switch controller.notificationAuthStatus {
        case .authorized, .provisional: return .green
        case .notDetermined: return .orange
        case .denied: return .red
        case .unavailable: return .gray
        }
    }

    private var notificationStatusText: String {
        switch controller.notificationAuthStatus {
        case .authorized, .provisional: return OmniL10n.tr("workBreak.permission.authorized")
        case .notDetermined: return OmniL10n.tr("workBreak.permission.notDetermined")
        case .denied: return OmniL10n.tr("workBreak.permission.denied")
        case .unavailable: return OmniL10n.tr("workBreak.permission.unavailable")
        }
    }

    private func exportJSON() {
        #if canImport(AppKit)
        guard let data = controller.exportArchiveJSON() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "torus-work-break-records.json"
        if #available(macOS 11.0, *) {
            panel.allowedContentTypes = [.json]
        }
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url, options: [.atomic])
        }
        #endif
    }

    private func importJSON() {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if #available(macOS 11.0, *) {
            panel.allowedContentTypes = [.json]
        }
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            let added = controller.importArchiveJSON(data)
            importResultText = OmniL10n.trFormat("workBreak.data.importedCount", added)
        }
        #endif
    }
}

private struct OmniSettingsCardShell<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            content()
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
}
