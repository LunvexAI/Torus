import Foundation

/// 专注计时器 / 番茄钟运行阶段
public enum OmniFocusTimerPhase: String, Sendable, Equatable, Hashable, Codable {
    case idle
    case running
    case paused
    case completed
}

/// 专注计时器运行模式
public enum OmniFocusTimerMode: String, Sendable, Equatable, Hashable, Codable {
    case singleCountdown
    case pomodoro
}

/// 专注计时器实时状态快照（采用绝对截止时间，熄屏或挂起恢复后零时间漂移）
public struct OmniFocusTimerSnapshot: Sendable, Equatable, Hashable {
    public var phase: OmniFocusTimerPhase
    public var mode: OmniFocusTimerMode
    public var pomodoroWorkMinutes: Int
    public var pomodoroBreakMinutes: Int
    public var isBreakPhase: Bool
    public var completedSessions: Int
    public var showsInMenuBar: Bool
    public var totalSeconds: Int
    public var endDate: Date?
    public var pausedRemainingSeconds: Int
    public var label: String?

    public static let idle = OmniFocusTimerSnapshot(
        phase: .idle,
        mode: .singleCountdown,
        pomodoroWorkMinutes: 25,
        pomodoroBreakMinutes: 5,
        isBreakPhase: false,
        completedSessions: 0,
        showsInMenuBar: true,
        totalSeconds: 0,
        endDate: nil,
        pausedRemainingSeconds: 0,
        label: nil
    )

    public static let presetMinutes: [Int] = [5, 15, 25, 45]

    public init(
        phase: OmniFocusTimerPhase = .idle,
        mode: OmniFocusTimerMode = .singleCountdown,
        pomodoroWorkMinutes: Int = 25,
        pomodoroBreakMinutes: Int = 5,
        isBreakPhase: Bool = false,
        completedSessions: Int = 0,
        showsInMenuBar: Bool = true,
        totalSeconds: Int = 0,
        endDate: Date? = nil,
        pausedRemainingSeconds: Int = 0,
        label: String? = nil
    ) {
        self.phase = phase
        self.mode = mode
        self.pomodoroWorkMinutes = max(1, min(180, pomodoroWorkMinutes))
        self.pomodoroBreakMinutes = max(1, min(60, pomodoroBreakMinutes))
        self.isBreakPhase = isBreakPhase
        self.completedSessions = max(0, completedSessions)
        self.showsInMenuBar = showsInMenuBar
        self.totalSeconds = max(0, totalSeconds)
        self.endDate = endDate
        self.pausedRemainingSeconds = max(0, pausedRemainingSeconds)
        self.label = label
    }

    public var isActive: Bool {
        phase == .running || phase == .paused
    }

    /// 供菜单栏胶囊渲染的紧凑文本（仅激活且允许上栏时返回）
    public func menuBarBadgeText(at now: Date = Date()) -> String? {
        guard isActive, showsInMenuBar else { return nil }
        let formatted = formattedRemaining(at: now)
        if mode == .pomodoro && isBreakPhase {
            return "B \(formatted)"
        }
        return formatted
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        switch phase {
        case .idle, .completed:
            return 0
        case .paused:
            return max(0, pausedRemainingSeconds)
        case .running:
            guard let endDate else { return 0 }
            let delta = endDate.timeIntervalSince(now)
            return max(0, Int(ceil(delta)))
        }
    }

    /// 返回已完成比例（0.0 ~ 1.0）
    public func progress(at now: Date = Date()) -> Double {
        guard totalSeconds > 0 else { return phase == .completed ? 1.0 : 0.0 }
        switch phase {
        case .idle:
            return 0.0
        case .completed:
            return 1.0
        case .running, .paused:
            let rem = Double(remainingSeconds(at: now))
            let completed = max(0.0, Double(totalSeconds) - rem)
            return min(1.0, max(0.0, completed / Double(totalSeconds)))
        }
    }

    public func formattedRemaining(at now: Date = Date()) -> String {
        let rem = remainingSeconds(at: now)
        let hours = rem / 3600
        let minutes = (rem % 3600) / 60
        let seconds = rem % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    public func hasReachedCompletion(at now: Date = Date()) -> Bool {
        guard phase == .running else { return false }
        guard let endDate else { return true }
        return now >= endDate
    }
}

/// 纯函数专注计时器状态机
public enum OmniFocusTimerEngine: Sendable {
    public static func start(
        minutes: Int,
        label: String? = nil,
        showsInMenuBar: Bool = true,
        now: Date = Date()
    ) -> OmniFocusTimerSnapshot {
        let clampedMinutes = max(1, min(360, minutes))
        let total = clampedMinutes * 60
        let cleanLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        return OmniFocusTimerSnapshot(
            phase: .running,
            mode: .singleCountdown,
            showsInMenuBar: showsInMenuBar,
            totalSeconds: total,
            endDate: now.addingTimeInterval(TimeInterval(total)),
            pausedRemainingSeconds: total,
            label: (cleanLabel?.isEmpty == false) ? cleanLabel : nil
        )
    }

    public static func startPomodoro(
        workMinutes: Int = 25,
        breakMinutes: Int = 5,
        label: String? = nil,
        completedSessions: Int = 0,
        showsInMenuBar: Bool = true,
        now: Date = Date()
    ) -> OmniFocusTimerSnapshot {
        let clampedWork = max(1, min(180, workMinutes))
        let clampedBreak = max(1, min(60, breakMinutes))
        let total = clampedWork * 60
        let cleanLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        return OmniFocusTimerSnapshot(
            phase: .running,
            mode: .pomodoro,
            pomodoroWorkMinutes: clampedWork,
            pomodoroBreakMinutes: clampedBreak,
            isBreakPhase: false,
            completedSessions: max(0, completedSessions),
            showsInMenuBar: showsInMenuBar,
            totalSeconds: total,
            endDate: now.addingTimeInterval(TimeInterval(total)),
            pausedRemainingSeconds: total,
            label: (cleanLabel?.isEmpty == false) ? cleanLabel : nil
        )
    }

    /// 番茄钟阶段自动流转：专注结束 -> 累计完成轮次 +1 并进入休息；休息结束 -> 自动进入下一轮专注
    public static func advancePomodoroPhase(
        from snapshot: OmniFocusTimerSnapshot,
        now: Date = Date()
    ) -> OmniFocusTimerSnapshot {
        guard snapshot.mode == .pomodoro else {
            return markCompleted(snapshot)
        }
        if snapshot.isBreakPhase {
            let workSecs = snapshot.pomodoroWorkMinutes * 60
            return OmniFocusTimerSnapshot(
                phase: .running,
                mode: .pomodoro,
                pomodoroWorkMinutes: snapshot.pomodoroWorkMinutes,
                pomodoroBreakMinutes: snapshot.pomodoroBreakMinutes,
                isBreakPhase: false,
                completedSessions: snapshot.completedSessions,
                showsInMenuBar: snapshot.showsInMenuBar,
                totalSeconds: workSecs,
                endDate: now.addingTimeInterval(TimeInterval(workSecs)),
                pausedRemainingSeconds: workSecs,
                label: snapshot.label
            )
        } else {
            let breakSecs = snapshot.pomodoroBreakMinutes * 60
            return OmniFocusTimerSnapshot(
                phase: .running,
                mode: .pomodoro,
                pomodoroWorkMinutes: snapshot.pomodoroWorkMinutes,
                pomodoroBreakMinutes: snapshot.pomodoroBreakMinutes,
                isBreakPhase: true,
                completedSessions: snapshot.completedSessions + 1,
                showsInMenuBar: snapshot.showsInMenuBar,
                totalSeconds: breakSecs,
                endDate: now.addingTimeInterval(TimeInterval(breakSecs)),
                pausedRemainingSeconds: breakSecs,
                label: snapshot.label
            )
        }
    }

    public static func pause(
        _ snapshot: OmniFocusTimerSnapshot,
        now: Date = Date()
    ) -> OmniFocusTimerSnapshot {
        guard snapshot.phase == .running else { return snapshot }
        let rem = snapshot.remainingSeconds(at: now)
        if rem <= 0 {
            return markCompleted(snapshot)
        }
        var next = snapshot
        next.phase = .paused
        next.endDate = nil
        next.pausedRemainingSeconds = rem
        return next
    }

    public static func resume(
        _ snapshot: OmniFocusTimerSnapshot,
        now: Date = Date()
    ) -> OmniFocusTimerSnapshot {
        guard snapshot.phase == .paused else { return snapshot }
        let rem = max(1, snapshot.pausedRemainingSeconds)
        var next = snapshot
        next.phase = .running
        next.endDate = now.addingTimeInterval(TimeInterval(rem))
        return next
    }

    public static func extend(
        _ snapshot: OmniFocusTimerSnapshot,
        addMinutes: Int,
        now: Date = Date()
    ) -> OmniFocusTimerSnapshot {
        let clampedAdd = max(1, min(120, addMinutes))
        let deltaSeconds = clampedAdd * 60
        switch snapshot.phase {
        case .idle, .completed:
            return start(minutes: clampedAdd, label: snapshot.label, showsInMenuBar: snapshot.showsInMenuBar, now: now)
        case .paused:
            var next = snapshot
            next.pausedRemainingSeconds += deltaSeconds
            next.totalSeconds += deltaSeconds
            return next
        case .running:
            let currentRem = snapshot.remainingSeconds(at: now)
            let newRem = currentRem + deltaSeconds
            var next = snapshot
            next.totalSeconds += deltaSeconds
            next.endDate = now.addingTimeInterval(TimeInterval(newRem))
            next.pausedRemainingSeconds = newRem
            return next
        }
    }

    public static func markCompleted(_ snapshot: OmniFocusTimerSnapshot) -> OmniFocusTimerSnapshot {
        var next = snapshot
        next.phase = .completed
        next.endDate = nil
        next.pausedRemainingSeconds = 0
        return next
    }

    public static func reset() -> OmniFocusTimerSnapshot {
        .idle
    }
}
