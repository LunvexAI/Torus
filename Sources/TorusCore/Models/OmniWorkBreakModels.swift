import Foundation

/// 全屏休息期间无操作达到阈值后执行的系统动作（默认启动屏保，体验更温和且退出屏保后仍回到休息遮罩）
public enum OmniWorkBreakIdleAction: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case screenSaver
    case lockScreen

    public var id: String { rawValue }
}

/// 工作休息提醒展示方式（默认使用温和的右上角液态玻璃浮窗）
public enum OmniWorkBreakReminderStyle: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    /// 右上角系统通知（需引导用户授权 macOS 通知权限）
    case systemNotification
    /// 右上角温和液态玻璃浮窗（默认，不抢焦点，支持跳过/推迟/立即休息）
    case cornerOverlay
    /// 全屏液态玻璃遮罩（居中大倒计时，仍可随时跳过或推迟）
    case fullScreenOverlay

    public var id: String { rawValue }
}

/// 工作休息提醒运行阶段
public enum OmniWorkBreakPhase: String, Sendable, Equatable, Hashable, Codable {
    case disabled
    case offHours
    case working
    case breakDue
    case resting
    case snoozed
    case pausedByIdle
    case pausedByMeeting
    case pausedManual
}

/// 打卡记录类型
public enum OmniWorkBreakRecordKind: String, Sendable, Equatable, Hashable, Codable {
    case shortBreak
    case longBreak
    case eyeRest
    case water
    case custom
}

/// 用户自定义周期提醒（支持自定义标题、内容、图标与间隔分钟数）
public struct OmniCustomReminder: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: String
    public var title: String
    public var body: String
    public var intervalMinutes: Int
    public var isEnabled: Bool
    public var iconName: String

    public init(
        id: String = UUID().uuidString,
        title: String,
        body: String = "",
        intervalMinutes: Int = 30,
        isEnabled: Bool = true,
        iconName: String = "bell.badge.fill"
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        self.intervalMinutes = max(1, min(720, intervalMinutes))
        self.isEnabled = isEnabled
        self.iconName = iconName.isEmpty ? "bell.badge.fill" : iconName
    }
}

/// 打卡结果
public enum OmniWorkBreakRecordOutcome: String, Sendable, Equatable, Hashable, Codable {
    case completed
    case skipped
}

/// macOS 系统通知权限状态镜像（保持 TorusCore 与 UserNotifications 解耦，真实反映系统状态）
public enum OmniNotificationAuthStatus: String, Sendable, Equatable, Hashable, Codable {
    case notDetermined
    case authorized
    case denied
    case provisional
    case unavailable

    public var canDeliverNotification: Bool {
        self == .authorized || self == .provisional
    }
}

/// 单条工作休息/护眼/饮水记录
public struct OmniWorkBreakRecord: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: String
    public let timestamp: Date
    public let kind: OmniWorkBreakRecordKind
    public let outcome: OmniWorkBreakRecordOutcome
    public let durationSeconds: Int

    public init(
        id: String = UUID().uuidString,
        timestamp: Date = Date(),
        kind: OmniWorkBreakRecordKind,
        outcome: OmniWorkBreakRecordOutcome,
        durationSeconds: Int = 0
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.outcome = outcome
        self.durationSeconds = max(0, durationSeconds)
    }
}

/// 每日聚合统计（供 7 日柱状图与 30 日热力图渲染）
public struct OmniWorkBreakDailySummary: Identifiable, Sendable, Equatable, Hashable {
    public let dayKey: String
    public let date: Date
    public let completedBreaks: Int
    public let skippedBreaks: Int
    public let waterCount: Int
    public let eyeRestCount: Int
    public let dailyGoal: Int

    public var id: String { dayKey }

    public var completionRate: Double {
        let denom = max(1, dailyGoal)
        return min(1.0, Double(completedBreaks) / Double(denom))
    }

    public init(
        dayKey: String,
        date: Date,
        completedBreaks: Int,
        skippedBreaks: Int,
        waterCount: Int,
        eyeRestCount: Int,
        dailyGoal: Int
    ) {
        self.dayKey = dayKey
        self.date = date
        self.completedBreaks = max(0, completedBreaks)
        self.skippedBreaks = max(0, skippedBreaks)
        self.waterCount = max(0, waterCount)
        self.eyeRestCount = max(0, eyeRestCount)
        self.dailyGoal = max(1, dailyGoal)
    }
}

/// 工作休息提醒完整配置（所有时长均有合理上下界，防止非法输入）
public struct OmniWorkBreakConfig: Sendable, Equatable, Hashable, Codable {
    public var isEnabled: Bool
    public var workMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var sessionsBeforeLongBreak: Int
    public var snoozeMinutes: Int
    public var dailyBreakGoal: Int

    /// 提醒方式（默认温和右上角液态玻璃浮窗）
    public var reminderStyle: OmniWorkBreakReminderStyle
    /// 在使用浮窗/遮罩的同时，是否额外发送右上角系统通知（启用时需授权通知权限）
    public var alsoSendSystemNotification: Bool

    /// 护眼远眺提醒（20-20-20）
    public var eyeRestEnabled: Bool
    public var eyeRestIntervalMinutes: Int
    /// 饮水提醒
    public var waterReminderEnabled: Bool
    public var waterReminderIntervalMinutes: Int
    public var dailyWaterGoal: Int

    /// 智能暂停与重置
    public var pauseDuringMeetings: Bool
    public var idleResetMinutes: Int
    public var pauseCountdownOnActivityDuringRest: Bool

    /// 工作时段（0 = 00:00, 1440 = 24:00；weekdays 使用 Calendar.weekday 1=周日..7=周六）
    public var workScheduleEnabled: Bool
    public var workStartMinutes: Int
    public var workEndMinutes: Int
    public var workdays: Set<Int>

    /// 用户自定义周期提醒列表（向后兼容旧版无此字段的 JSON 配置）
    public var customReminders: [OmniCustomReminder]

    /// 全屏休息期间无操作自动动作（默认开启，2 分钟无操作启动屏保，不直接黑屏锁死）
    public var autoLockDuringFullScreenBreak: Bool
    public var autoLockDelaySeconds: Int
    public var idleActionDuringFullScreenBreak: OmniWorkBreakIdleAction

    public static let `default` = OmniWorkBreakConfig(
        isEnabled: false,
        workMinutes: 45,
        shortBreakMinutes: 5,
        longBreakMinutes: 15,
        sessionsBeforeLongBreak: 4,
        snoozeMinutes: 5,
        dailyBreakGoal: 8,
        reminderStyle: .cornerOverlay,
        alsoSendSystemNotification: true,
        eyeRestEnabled: false,
        eyeRestIntervalMinutes: 20,
        waterReminderEnabled: false,
        waterReminderIntervalMinutes: 60,
        dailyWaterGoal: 8,
        pauseDuringMeetings: true,
        idleResetMinutes: 10,
        pauseCountdownOnActivityDuringRest: true,
        workScheduleEnabled: false,
        workStartMinutes: 9 * 60,
        workEndMinutes: 18 * 60 + 30,
        workdays: [2, 3, 4, 5, 6],
        customReminders: [],
        autoLockDuringFullScreenBreak: true,
        autoLockDelaySeconds: 120,
        idleActionDuringFullScreenBreak: .screenSaver
    )

    public init(
        isEnabled: Bool = false,
        workMinutes: Int = 45,
        shortBreakMinutes: Int = 5,
        longBreakMinutes: Int = 15,
        sessionsBeforeLongBreak: Int = 4,
        snoozeMinutes: Int = 5,
        dailyBreakGoal: Int = 8,
        reminderStyle: OmniWorkBreakReminderStyle = .cornerOverlay,
        alsoSendSystemNotification: Bool = true,
        eyeRestEnabled: Bool = false,
        eyeRestIntervalMinutes: Int = 20,
        waterReminderEnabled: Bool = false,
        waterReminderIntervalMinutes: Int = 60,
        dailyWaterGoal: Int = 8,
        pauseDuringMeetings: Bool = true,
        idleResetMinutes: Int = 10,
        pauseCountdownOnActivityDuringRest: Bool = true,
        workScheduleEnabled: Bool = false,
        workStartMinutes: Int = 9 * 60,
        workEndMinutes: Int = 18 * 60 + 30,
        workdays: Set<Int> = [2, 3, 4, 5, 6],
        customReminders: [OmniCustomReminder] = [],
        autoLockDuringFullScreenBreak: Bool = true,
        autoLockDelaySeconds: Int = 120,
        idleActionDuringFullScreenBreak: OmniWorkBreakIdleAction = .screenSaver
    ) {
        self.isEnabled = isEnabled
        self.workMinutes = max(5, min(180, workMinutes))
        self.shortBreakMinutes = max(1, min(30, shortBreakMinutes))
        self.longBreakMinutes = max(5, min(60, longBreakMinutes))
        self.sessionsBeforeLongBreak = max(2, min(10, sessionsBeforeLongBreak))
        self.snoozeMinutes = max(1, min(30, snoozeMinutes))
        self.dailyBreakGoal = max(1, min(24, dailyBreakGoal))
        self.reminderStyle = reminderStyle
        self.alsoSendSystemNotification = alsoSendSystemNotification
        self.eyeRestEnabled = eyeRestEnabled
        self.eyeRestIntervalMinutes = max(10, min(60, eyeRestIntervalMinutes))
        self.waterReminderEnabled = waterReminderEnabled
        self.waterReminderIntervalMinutes = max(15, min(180, waterReminderIntervalMinutes))
        self.dailyWaterGoal = max(1, min(20, dailyWaterGoal))
        self.pauseDuringMeetings = pauseDuringMeetings
        self.idleResetMinutes = max(3, min(60, idleResetMinutes))
        self.pauseCountdownOnActivityDuringRest = pauseCountdownOnActivityDuringRest
        self.workScheduleEnabled = workScheduleEnabled
        self.workStartMinutes = max(0, min(1439, workStartMinutes))
        self.workEndMinutes = max(0, min(1439, workEndMinutes))
        self.workdays = workdays.isEmpty ? [2, 3, 4, 5, 6] : workdays
        self.customReminders = customReminders
        self.autoLockDuringFullScreenBreak = autoLockDuringFullScreenBreak
        self.autoLockDelaySeconds = max(30, min(1800, autoLockDelaySeconds))
        self.idleActionDuringFullScreenBreak = idleActionDuringFullScreenBreak
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            workMinutes: try c.decodeIfPresent(Int.self, forKey: .workMinutes) ?? 45,
            shortBreakMinutes: try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? 5,
            longBreakMinutes: try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? 15,
            sessionsBeforeLongBreak: try c.decodeIfPresent(Int.self, forKey: .sessionsBeforeLongBreak) ?? 4,
            snoozeMinutes: try c.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? 5,
            dailyBreakGoal: try c.decodeIfPresent(Int.self, forKey: .dailyBreakGoal) ?? 8,
            reminderStyle: try c.decodeIfPresent(OmniWorkBreakReminderStyle.self, forKey: .reminderStyle) ?? .cornerOverlay,
            alsoSendSystemNotification: try c.decodeIfPresent(Bool.self, forKey: .alsoSendSystemNotification) ?? true,
            eyeRestEnabled: try c.decodeIfPresent(Bool.self, forKey: .eyeRestEnabled) ?? false,
            eyeRestIntervalMinutes: try c.decodeIfPresent(Int.self, forKey: .eyeRestIntervalMinutes) ?? 20,
            waterReminderEnabled: try c.decodeIfPresent(Bool.self, forKey: .waterReminderEnabled) ?? false,
            waterReminderIntervalMinutes: try c.decodeIfPresent(Int.self, forKey: .waterReminderIntervalMinutes) ?? 60,
            dailyWaterGoal: try c.decodeIfPresent(Int.self, forKey: .dailyWaterGoal) ?? 8,
            pauseDuringMeetings: try c.decodeIfPresent(Bool.self, forKey: .pauseDuringMeetings) ?? true,
            idleResetMinutes: try c.decodeIfPresent(Int.self, forKey: .idleResetMinutes) ?? 10,
            pauseCountdownOnActivityDuringRest: try c.decodeIfPresent(Bool.self, forKey: .pauseCountdownOnActivityDuringRest) ?? true,
            workScheduleEnabled: try c.decodeIfPresent(Bool.self, forKey: .workScheduleEnabled) ?? false,
            workStartMinutes: try c.decodeIfPresent(Int.self, forKey: .workStartMinutes) ?? 9 * 60,
            workEndMinutes: try c.decodeIfPresent(Int.self, forKey: .workEndMinutes) ?? 18 * 60 + 30,
            workdays: try c.decodeIfPresent(Set<Int>.self, forKey: .workdays) ?? [2, 3, 4, 5, 6],
            customReminders: try c.decodeIfPresent([OmniCustomReminder].self, forKey: .customReminders) ?? [],
            autoLockDuringFullScreenBreak: try c.decodeIfPresent(Bool.self, forKey: .autoLockDuringFullScreenBreak) ?? true,
            autoLockDelaySeconds: try c.decodeIfPresent(Int.self, forKey: .autoLockDelaySeconds) ?? 120,
            idleActionDuringFullScreenBreak: try c.decodeIfPresent(OmniWorkBreakIdleAction.self, forKey: .idleActionDuringFullScreenBreak) ?? .screenSaver
        )
    }

    /// 是否需要 macOS 系统通知权限
    public var requiresSystemNotificationPermission: Bool {
        isEnabled && (reminderStyle == .systemNotification || alsoSendSystemNotification)
    }

    /// 判断给定时间是否落在工作时段内（若未启用时段限制则恒为 true）
    public func isWithinWorkSchedule(at date: Date, calendar: Calendar = .current) -> Bool {
        guard workScheduleEnabled else { return true }
        let comps = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = comps.weekday, workdays.contains(weekday) else { return false }
        let currentMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        if workStartMinutes <= workEndMinutes {
            return currentMinutes >= workStartMinutes && currentMinutes <= workEndMinutes
        } else {
            // 支持跨午夜班次
            return currentMinutes >= workStartMinutes || currentMinutes <= workEndMinutes
        }
    }
}

/// 实时状态快照（供 UI 卡片、浮窗、菜单栏胶囊无副作用渲染）
public struct OmniWorkBreakSnapshot: Sendable, Equatable, Hashable {
    public var phase: OmniWorkBreakPhase
    public var isLongBreakNext: Bool
    public var sessionsSinceLongBreak: Int
    public var phaseEndDate: Date?
    public var totalPhaseSeconds: Int
    public var pausedRemainingSeconds: Int
    public var activeRestDurationSeconds: Int
    public var todayCompletedBreaks: Int
    public var todaySkippedBreaks: Int
    public var todayWaterCount: Int
    public var todayEyeRestCount: Int
    public var streakDays: Int
    public var restPausedByActivity: Bool
    public var nextEyeRestDate: Date?
    public var nextWaterDate: Date?
    public var nextCustomReminderDates: [String: Date]

    public static let disabled = OmniWorkBreakSnapshot(
        phase: .disabled,
        isLongBreakNext: false,
        sessionsSinceLongBreak: 0,
        phaseEndDate: nil,
        totalPhaseSeconds: 0,
        pausedRemainingSeconds: 0,
        activeRestDurationSeconds: 0,
        todayCompletedBreaks: 0,
        todaySkippedBreaks: 0,
        todayWaterCount: 0,
        todayEyeRestCount: 0,
        streakDays: 0,
        restPausedByActivity: false,
        nextEyeRestDate: nil,
        nextWaterDate: nil,
        nextCustomReminderDates: [:]
    )

    public init(
        phase: OmniWorkBreakPhase = .disabled,
        isLongBreakNext: Bool = false,
        sessionsSinceLongBreak: Int = 0,
        phaseEndDate: Date? = nil,
        totalPhaseSeconds: Int = 0,
        pausedRemainingSeconds: Int = 0,
        activeRestDurationSeconds: Int = 0,
        todayCompletedBreaks: Int = 0,
        todaySkippedBreaks: Int = 0,
        todayWaterCount: Int = 0,
        todayEyeRestCount: Int = 0,
        streakDays: Int = 0,
        restPausedByActivity: Bool = false,
        nextEyeRestDate: Date? = nil,
        nextWaterDate: Date? = nil,
        nextCustomReminderDates: [String: Date] = [:]
    ) {
        self.phase = phase
        self.isLongBreakNext = isLongBreakNext
        self.sessionsSinceLongBreak = max(0, sessionsSinceLongBreak)
        self.phaseEndDate = phaseEndDate
        self.totalPhaseSeconds = max(0, totalPhaseSeconds)
        self.pausedRemainingSeconds = max(0, pausedRemainingSeconds)
        self.activeRestDurationSeconds = max(0, activeRestDurationSeconds)
        self.todayCompletedBreaks = max(0, todayCompletedBreaks)
        self.todaySkippedBreaks = max(0, todaySkippedBreaks)
        self.todayWaterCount = max(0, todayWaterCount)
        self.todayEyeRestCount = max(0, todayEyeRestCount)
        self.streakDays = max(0, streakDays)
        self.restPausedByActivity = restPausedByActivity
        self.nextEyeRestDate = nextEyeRestDate
        self.nextWaterDate = nextWaterDate
        self.nextCustomReminderDates = nextCustomReminderDates
    }

    public static func formattedCountdown(until target: Date?, at now: Date = Date()) -> String {
        guard let target else { return "--:--" }
        let rem = max(0, Int(ceil(target.timeIntervalSince(now))))
        let h = rem / 3600
        let m = (rem % 3600) / 60
        let s = rem % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        switch phase {
        case .working, .resting, .snoozed:
            guard let phaseEndDate else { return max(0, pausedRemainingSeconds) }
            if restPausedByActivity && phase == .resting {
                return max(0, pausedRemainingSeconds)
            }
            return max(0, Int(ceil(phaseEndDate.timeIntervalSince(now))))
        case .pausedManual, .pausedByIdle, .pausedByMeeting:
            return max(0, pausedRemainingSeconds)
        case .disabled, .offHours, .breakDue:
            return 0
        }
    }

    public func progress(at now: Date = Date()) -> Double {
        guard totalPhaseSeconds > 0 else { return 0 }
        let rem = Double(remainingSeconds(at: now))
        return min(1.0, max(0.0, (Double(totalPhaseSeconds) - rem) / Double(totalPhaseSeconds)))
    }

    public func formattedRemaining(at now: Date = Date()) -> String {
        let rem = remainingSeconds(at: now)
        let h = rem / 3600
        let m = (rem % 3600) / 60
        let s = rem % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}

/// 导出/导入用 JSON 档案（支持跨设备去重合并）
public struct OmniWorkBreakArchive: Sendable, Codable, Equatable {
    public var schemaVersion: Int
    public var exportedAt: Date
    public var records: [OmniWorkBreakRecord]

    public init(schemaVersion: Int = 1, exportedAt: Date = Date(), records: [OmniWorkBreakRecord]) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.records = records
    }
}
