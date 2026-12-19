import Foundation

/// 工作休息提醒引擎输出事件（由宿主 App 驱动系统通知 / 液态玻璃浮窗 / 全屏遮罩）
public enum OmniWorkBreakEvent: Sendable, Equatable {
    case breakDue(isLongBreak: Bool, recommendedDurationSeconds: Int)
    case breakStarted(isLongBreak: Bool, durationSeconds: Int)
    case breakCompleted(isLongBreak: Bool, durationSeconds: Int)
    case breakSkipped
    case eyeRestDue
    case waterDue
    case customReminderDue(OmniCustomReminder)
}

/// 工作休息提醒核心状态机（纯逻辑、零常驻 Timer、可注入 Date 与 Calendar 便于高覆盖单测）
public struct OmniWorkBreakEngine: Sendable {
    public private(set) var config: OmniWorkBreakConfig
    public private(set) var phase: OmniWorkBreakPhase = .disabled
    public private(set) var sessionsSinceLongBreak: Int = 0
    public private(set) var phaseEndDate: Date?
    public private(set) var totalPhaseSeconds: Int = 0
    public private(set) var pausedRemainingSeconds: Int = 0
    public private(set) var activeRestDurationSeconds: Int = 0
    public private(set) var restPausedByActivity: Bool = false
    public private(set) var records: [OmniWorkBreakRecord] = []

    private var lastEyeRestAt: Date?
    private var lastWaterAt: Date?
    private var lastCustomReminderAt: [String: Date] = [:]
    private var calendar: Calendar

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public init(
        config: OmniWorkBreakConfig = .default,
        records: [OmniWorkBreakRecord] = [],
        calendar: Calendar = .current
    ) {
        self.config = config
        self.records = records
        self.calendar = calendar
        if config.isEnabled {
            self.phase = .working
        }
    }

    /// 下一轮是否为长休息
    public var isLongBreakNext: Bool {
        sessionsSinceLongBreak + 1 >= config.sessionsBeforeLongBreak
    }

    /// 更新配置（立即生效并保持合理状态）
    public mutating func updateConfig(_ newConfig: OmniWorkBreakConfig, at now: Date = Date()) {
        let wasEnabled = config.isEnabled
        config = newConfig
        if !config.isEnabled {
            phase = .disabled
            phaseEndDate = nil
            pausedRemainingSeconds = 0
            restPausedByActivity = false
            return
        }
        if !wasEnabled || phase == .disabled {
            startWorkSession(at: now, resetSubReminders: true)
        } else if phase == .offHours && config.isWithinWorkSchedule(at: now, calendar: calendar) {
            startWorkSession(at: now, resetSubReminders: false)
        }
    }

    /// 开启一轮新的工作计时
    public mutating func startWorkSession(at now: Date = Date(), resetSubReminders: Bool = false) {
        guard config.isEnabled else {
            phase = .disabled
            return
        }
        if !config.isWithinWorkSchedule(at: now, calendar: calendar) {
            phase = .offHours
            phaseEndDate = nil
            pausedRemainingSeconds = 0
            return
        }
        let secs = config.workMinutes * 60
        phase = .working
        totalPhaseSeconds = secs
        phaseEndDate = now.addingTimeInterval(TimeInterval(secs))
        pausedRemainingSeconds = secs
        activeRestDurationSeconds = 0
        restPausedByActivity = false
        if resetSubReminders || lastEyeRestAt == nil { lastEyeRestAt = now }
        if resetSubReminders || lastWaterAt == nil { lastWaterAt = now }
        for rem in config.customReminders where rem.isEnabled {
            if resetSubReminders || lastCustomReminderAt[rem.id] == nil {
                lastCustomReminderAt[rem.id] = now
            }
        }
    }

    /// 立即开始休息（用户手动点击或浮窗确认）
    @discardableResult
    public mutating func startBreak(at now: Date = Date()) -> OmniWorkBreakEvent? {
        guard config.isEnabled else { return nil }
        let isLong = isLongBreakNext
        let duration = (isLong ? config.longBreakMinutes : config.shortBreakMinutes) * 60
        phase = .resting
        totalPhaseSeconds = duration
        activeRestDurationSeconds = duration
        pausedRemainingSeconds = duration
        phaseEndDate = now.addingTimeInterval(TimeInterval(duration))
        restPausedByActivity = false
        return .breakStarted(isLongBreak: isLong, durationSeconds: duration)
    }

    /// 推迟本次休息（工作到期前顺延进入工作态）
    public mutating func snooze(minutes: Int? = nil, at now: Date = Date()) {
        guard config.isEnabled else { return }
        let mins = max(1, min(30, minutes ?? config.snoozeMinutes))
        let secs = mins * 60
        phase = .snoozed
        totalPhaseSeconds = secs
        pausedRemainingSeconds = secs
        phaseEndDate = now.addingTimeInterval(TimeInterval(secs))
        restPausedByActivity = false
    }

    /// 休息进行中延长本次休息时长（在当前剩余休息时间基础上累加）
    public mutating func extendBreak(minutes: Int = 5, at now: Date = Date()) {
        guard config.isEnabled, phase == .resting else { return }
        let extra = max(1, min(60, minutes)) * 60
        let currentRem = currentRemainingSeconds(at: now)
        let newRem = currentRem + extra
        totalPhaseSeconds += extra
        activeRestDurationSeconds += extra
        pausedRemainingSeconds = newRem
        if !restPausedByActivity {
            phaseEndDate = now.addingTimeInterval(TimeInterval(newRem))
        }
    }

    /// 跳过本次休息并真实记录为 skipped（绝不伪造 completed）
    @discardableResult
    public mutating func skipBreak(at now: Date = Date()) -> OmniWorkBreakEvent? {
        guard config.isEnabled else { return nil }
        let isLong = isLongBreakNext
        appendRecord(OmniWorkBreakRecord(
            timestamp: now,
            kind: isLong ? .longBreak : .shortBreak,
            outcome: .skipped,
            durationSeconds: 0
        ))
        startWorkSession(at: now)
        return .breakSkipped
    }

    /// 手动暂停/继续
    public mutating func toggleManualPause(at now: Date = Date()) {
        guard config.isEnabled else { return }
        if phase == .pausedManual {
            let rem = max(1, pausedRemainingSeconds)
            phase = .working
            phaseEndDate = now.addingTimeInterval(TimeInterval(rem))
        } else if phase == .working || phase == .snoozed {
            pausedRemainingSeconds = currentRemainingSeconds(at: now)
            phase = .pausedManual
            phaseEndDate = nil
        }
    }

    /// 打卡一次饮水
    public mutating func logWater(at now: Date = Date()) {
        appendRecord(OmniWorkBreakRecord(timestamp: now, kind: .water, outcome: .completed, durationSeconds: 0))
        lastWaterAt = now
    }

    /// 打卡一次护眼远眺
    public mutating func logEyeRest(at now: Date = Date()) {
        appendRecord(OmniWorkBreakRecord(timestamp: now, kind: .eyeRest, outcome: .completed, durationSeconds: 20))
        lastEyeRestAt = now
    }

    /// 主推进方法（由单次调度定时器或系统唤醒/环境变更触发，绝不每秒空转）
    public mutating func tick(
        at now: Date = Date(),
        idleSeconds: TimeInterval = 0,
        isInMeeting: Bool = false
    ) -> [OmniWorkBreakEvent] {
        guard config.isEnabled else {
            phase = .disabled
            return []
        }

        // 1. 工作时段检查
        if !config.isWithinWorkSchedule(at: now, calendar: calendar) {
            if phase != .resting && phase != .offHours {
                phase = .offHours
                phaseEndDate = nil
                pausedRemainingSeconds = 0
            }
            return []
        } else if phase == .offHours {
            startWorkSession(at: now, resetSubReminders: true)
            return []
        }

        var events: [OmniWorkBreakEvent] = []

        // 2. 长时间离开工位自动重置久坐计时
        let idleResetThreshold = TimeInterval(config.idleResetMinutes * 60)
        if phase == .working || phase == .snoozed || phase == .breakDue || phase == .pausedByIdle {
            if idleSeconds >= idleResetThreshold {
                phase = .pausedByIdle
                phaseEndDate = nil
                pausedRemainingSeconds = config.workMinutes * 60
                return []
            } else if phase == .pausedByIdle {
                startWorkSession(at: now, resetSubReminders: false)
                return []
            }
        }

        // 3. 会议/麦克风占用智能顺延
        if config.pauseDuringMeetings && (phase == .working || phase == .snoozed || phase == .pausedByMeeting) {
            if isInMeeting {
                if phase != .pausedByMeeting {
                    pausedRemainingSeconds = currentRemainingSeconds(at: now)
                    phase = .pausedByMeeting
                    phaseEndDate = nil
                }
                return []
            } else if phase == .pausedByMeeting {
                let rem = max(1, pausedRemainingSeconds)
                phase = .working
                phaseEndDate = now.addingTimeInterval(TimeInterval(rem))
            }
        }

        // 4. 主阶段到期推进
        switch phase {
        case .working, .snoozed:
            if let end = phaseEndDate, now >= end {
                let isLong = isLongBreakNext
                let duration = (isLong ? config.longBreakMinutes : config.shortBreakMinutes) * 60
                phase = .breakDue
                phaseEndDate = nil
                pausedRemainingSeconds = 0
                events.append(.breakDue(isLongBreak: isLong, recommendedDurationSeconds: duration))
            } else {
                // 工作期副提醒检查（护眼 / 饮水）
                if config.eyeRestEnabled, let last = lastEyeRestAt,
                   now.timeIntervalSince(last) >= TimeInterval(config.eyeRestIntervalMinutes * 60) {
                    lastEyeRestAt = now
                    events.append(.eyeRestDue)
                }
                if config.waterReminderEnabled, let last = lastWaterAt,
                   now.timeIntervalSince(last) >= TimeInterval(config.waterReminderIntervalMinutes * 60) {
                    lastWaterAt = now
                    events.append(.waterDue)
                }
                for rem in config.customReminders where rem.isEnabled {
                    let last = lastCustomReminderAt[rem.id] ?? now
                    if lastCustomReminderAt[rem.id] == nil {
                        lastCustomReminderAt[rem.id] = now
                    } else if now.timeIntervalSince(last) >= TimeInterval(rem.intervalMinutes * 60) {
                        lastCustomReminderAt[rem.id] = now
                        events.append(.customReminderDue(rem))
                    }
                }
            }
        case .resting:
            if config.pauseCountdownOnActivityDuringRest {
                if idleSeconds < 1.5 {
                    if !restPausedByActivity {
                        pausedRemainingSeconds = currentRemainingSeconds(at: now)
                        restPausedByActivity = true
                        phaseEndDate = nil
                    }
                    return []
                } else if restPausedByActivity {
                    restPausedByActivity = false
                    phaseEndDate = now.addingTimeInterval(TimeInterval(max(1, pausedRemainingSeconds)))
                }
            }
            if let end = phaseEndDate, now >= end {
                let isLong = isLongBreakNext
                let dur = activeRestDurationSeconds
                appendRecord(OmniWorkBreakRecord(
                    timestamp: now,
                    kind: isLong ? .longBreak : .shortBreak,
                    outcome: .completed,
                    durationSeconds: dur
                ))
                if isLong {
                    sessionsSinceLongBreak = 0
                } else {
                    sessionsSinceLongBreak += 1
                }
                events.append(.breakCompleted(isLongBreak: isLong, durationSeconds: dur))
                startWorkSession(at: now)
            }
        case .disabled, .offHours, .breakDue, .pausedByIdle, .pausedByMeeting, .pausedManual:
            break
        }

        return events
    }

    /// 导出 JSON 档案
    public func exportArchive(at now: Date = Date()) -> OmniWorkBreakArchive {
        OmniWorkBreakArchive(schemaVersion: 1, exportedAt: now, records: records)
    }

    /// 合并导入 JSON 档案（严格按 record.id 去重，返回新增条数）
    @discardableResult
    public mutating func mergeArchive(_ archive: OmniWorkBreakArchive) -> Int {
        var existingIDs = Set(records.map(\.id))
        var added = 0
        for rec in archive.records {
            if existingIDs.insert(rec.id).inserted {
                records.append(rec)
                added += 1
            }
        }
        records.sort { $0.timestamp < $1.timestamp }
        return added
    }

    /// 生成实时快照
    public func snapshot(at now: Date = Date()) -> OmniWorkBreakSnapshot {
        let todayKey = Self.dayFormatter.string(from: now)
        var completedBreaks = 0
        var skippedBreaks = 0
        var waterCount = 0
        var eyeCount = 0
        for rec in records where Self.dayFormatter.string(from: rec.timestamp) == todayKey {
            switch (rec.kind, rec.outcome) {
            case (.shortBreak, .completed), (.longBreak, .completed):
                completedBreaks += 1
            case (.shortBreak, .skipped), (.longBreak, .skipped):
                skippedBreaks += 1
            case (.water, .completed):
                waterCount += 1
            case (.eyeRest, .completed):
                eyeCount += 1
            default:
                break
            }
        }
        let nextEye: Date? = (config.isEnabled && config.eyeRestEnabled)
            ? (lastEyeRestAt ?? now).addingTimeInterval(TimeInterval(config.eyeRestIntervalMinutes * 60))
            : nil
        let nextWater: Date? = (config.isEnabled && config.waterReminderEnabled)
            ? (lastWaterAt ?? now).addingTimeInterval(TimeInterval(config.waterReminderIntervalMinutes * 60))
            : nil
        var nextCustom: [String: Date] = [:]
        if config.isEnabled {
            for rem in config.customReminders where rem.isEnabled {
                nextCustom[rem.id] = (lastCustomReminderAt[rem.id] ?? now)
                    .addingTimeInterval(TimeInterval(rem.intervalMinutes * 60))
            }
        }
        return OmniWorkBreakSnapshot(
            phase: phase,
            isLongBreakNext: isLongBreakNext,
            sessionsSinceLongBreak: sessionsSinceLongBreak,
            phaseEndDate: phaseEndDate,
            totalPhaseSeconds: totalPhaseSeconds,
            pausedRemainingSeconds: pausedRemainingSeconds,
            activeRestDurationSeconds: activeRestDurationSeconds,
            todayCompletedBreaks: completedBreaks,
            todaySkippedBreaks: skippedBreaks,
            todayWaterCount: waterCount,
            todayEyeRestCount: eyeCount,
            streakDays: computeStreakDays(at: now),
            restPausedByActivity: restPausedByActivity,
            nextEyeRestDate: nextEye,
            nextWaterDate: nextWater,
            nextCustomReminderDates: nextCustom
        )
    }

    /// 生成最近 N 天（如 7 天柱图、30 天热力图）的每日汇总
    public func dailySummaries(days: Int, endingAt now: Date = Date()) -> [OmniWorkBreakDailySummary] {
        let count = max(1, min(90, days))
        let startOfToday = calendar.startOfDay(for: now)
        var buckets: [String: (breaks: Int, skipped: Int, water: Int, eye: Int)] = [:]
        for rec in records {
            let key = Self.dayFormatter.string(from: rec.timestamp)
            var b = buckets[key] ?? (0, 0, 0, 0)
            switch (rec.kind, rec.outcome) {
            case (.shortBreak, .completed), (.longBreak, .completed): b.breaks += 1
            case (.shortBreak, .skipped), (.longBreak, .skipped): b.skipped += 1
            case (.water, .completed): b.water += 1
            case (.eyeRest, .completed): b.eye += 1
            default: break
            }
            buckets[key] = b
        }
        var result: [OmniWorkBreakDailySummary] = []
        result.reserveCapacity(count)
        for offset in stride(from: count - 1, through: 0, by: -1) {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: startOfToday) else { continue }
            let key = Self.dayFormatter.string(from: date)
            let b = buckets[key] ?? (0, 0, 0, 0)
            result.append(OmniWorkBreakDailySummary(
                dayKey: key,
                date: date,
                completedBreaks: b.breaks,
                skippedBreaks: b.skipped,
                waterCount: b.water,
                eyeRestCount: b.eye,
                dailyGoal: config.dailyBreakGoal
            ))
        }
        return result
    }

    private mutating func appendRecord(_ record: OmniWorkBreakRecord) {
        records.append(record)
        // 保留最近 180 天记录，避免无限膨胀
        if records.count > 10_000 {
            records.removeFirst(records.count - 10_000)
        }
    }

    private func computeStreakDays(at now: Date) -> Int {
        let completedDays = Set(records.compactMap { rec -> String? in
            guard (rec.kind == .shortBreak || rec.kind == .longBreak), rec.outcome == .completed else {
                return nil
            }
            return Self.dayFormatter.string(from: rec.timestamp)
        })
        let startOfToday = calendar.startOfDay(for: now)
        var streak = 0
        for offset in 0..<365 {
            guard let d = calendar.date(byAdding: .day, value: -offset, to: startOfToday) else { break }
            let key = Self.dayFormatter.string(from: d)
            if completedDays.contains(key) {
                streak += 1
            } else if offset == 0 {
                // 今天还没完成第一次休息时，允许延续昨天的连续天数
                continue
            } else {
                break
            }
        }
        return streak
    }

    private func currentRemainingSeconds(at now: Date) -> Int {
        guard let phaseEndDate else { return max(0, pausedRemainingSeconds) }
        return max(0, Int(ceil(phaseEndDate.timeIntervalSince(now))))
    }
}
