import Foundation
import Combine
import TorusCore
#if canImport(AppKit)
import AppKit
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

/// 工作休息提醒运行时协调器（管理状态机、系统通知权限引导、零轮询调度与浮窗展示）
@MainActor
public final class OmniWorkBreakController: ObservableObject {
    public static let shared = OmniWorkBreakController()

    @Published public private(set) var config: OmniWorkBreakConfig
    @Published public private(set) var snapshot: OmniWorkBreakSnapshot
    @Published public private(set) var notificationAuthStatus: OmniNotificationAuthStatus = .notDetermined

    private let store: OmniWorkBreakStore
    private var engine: OmniWorkBreakEngine
    private var nextWakeTimer: Timer?
    private var restUITimer: Timer?
    private var isFullScreenBreakActive: Bool = false
    private var didAutoLockThisBreak: Bool = false

    #if canImport(AppKit) && canImport(SwiftUI)
    private let overlay = OmniWorkBreakOverlayController()
    #endif

    public var isInMeetingProvider: (() -> Bool)?
    public var accentThemeProvider: (() -> OmniAccentTheme)?
    public var glassIntensityProvider: (() -> Double)?

    private init(store: OmniWorkBreakStore = OmniWorkBreakStore()) {
        self.store = store
        let loadedConfig = store.loadConfig()
        let loadedRecords = store.loadRecords()
        self.config = loadedConfig
        self.engine = OmniWorkBreakEngine(config: loadedConfig, records: loadedRecords)
        self.snapshot = engine.snapshot()

        #if canImport(AppKit) && canImport(SwiftUI)
        overlay.onStartBreakFullScreen = { [weak self] in self?.startBreakFullScreenNow() }
        overlay.onSnooze = { [weak self] in self?.snooze() }
        overlay.onExtendBreak = { [weak self] in self?.extendBreak(minutes: 5) }
        overlay.onSkip = { [weak self] in self?.skipBreak() }
        overlay.onDismiss = { [weak self] in self?.overlay.dismissAll() }
        overlay.onLockScreen = { [weak self] in self?.lockScreenNow() }
        overlay.onSleepMac = { [weak self] in self?.sleepMacNow() }
        overlay.onToggleAutoLock = { [weak self] in self?.toggleAutoLockDuringBreak() }
        #endif

        refreshNotificationAuthorizationStatus()
        if loadedConfig.isEnabled {
            engine.startWorkSession(at: Date(), resetSubReminders: true)
            self.snapshot = engine.snapshot()
            scheduleNextWake()
        }
    }

    public func updateConfig(_ newConfig: OmniWorkBreakConfig) {
        let wasEnabled = config.isEnabled
        config = newConfig
        store.saveConfig(newConfig)
        engine.updateConfig(newConfig, at: Date())
        snapshot = engine.snapshot()

        if !newConfig.isEnabled {
            cancelTimers()
            #if canImport(AppKit) && canImport(SwiftUI)
            overlay.dismissAll()
            #endif
            return
        }

        if newConfig.requiresSystemNotificationPermission && !wasEnabled {
            refreshNotificationAuthorizationStatus()
        }
        scheduleNextWake()
    }

    public func startBreakNow() {
        isFullScreenBreakActive = (config.reminderStyle == .fullScreenOverlay)
        didAutoLockThisBreak = false
        _ = engine.startBreak(at: Date())
        snapshot = engine.snapshot()
        presentActiveBreakUI(forceFullScreen: false)
        startRestUITimer()
        scheduleNextWake()
    }

    /// 点击提醒浮窗或菜单栏面板的「立即休息」时，直接进入全屏液态玻璃遮罩
    public func startBreakFullScreenNow() {
        isFullScreenBreakActive = true
        didAutoLockThisBreak = false
        _ = engine.startBreak(at: Date())
        snapshot = engine.snapshot()
        presentActiveBreakUI(forceFullScreen: true)
        startRestUITimer()
        scheduleNextWake()
    }

    /// 在全屏休息界面一键切换「无操作自动锁屏」开关（开启时从完整延迟重新计时）
    public func toggleAutoLockDuringBreak() {
        var next = config
        next.autoLockDuringFullScreenBreak.toggle()
        didAutoLockThisBreak = false
        updateConfig(next)
        #if canImport(AppKit) && canImport(SwiftUI)
        overlay.updateCountdown(
            remainingSeconds: snapshot.remainingSeconds(),
            pausedByActivity: snapshot.restPausedByActivity,
            autoLockRemainingSeconds: next.autoLockDuringFullScreenBreak ? next.autoLockDelaySeconds : nil,
            autoLockEnabled: next.autoLockDuringFullScreenBreak,
            autoLockDelaySeconds: next.autoLockDelaySeconds,
            idleAction: next.idleActionDuringFullScreenBreak
        )
        #endif
    }

    /// 启动 macOS 原生屏保（**刻意保留全屏休息遮罩不关闭**，用户退出屏保/解锁后若休息未结束仍直接回到休息界面）
    public func startScreenSaverNow() {
        #if canImport(AppKit)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-a", "ScreenSaverEngine"]
        try? p.run()
        #endif
    }

    /// 安全锁屏（使用 macOS 官方 CGSession -suspend；失败时回退至熄屏）
    public func lockScreenNow() {
        #if canImport(AppKit)
        // 保留全屏休息遮罩不销毁，解锁返回时若休息未结束仍可继续看到剩余倒计时
        let cgSession = "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession"
        if FileManager.default.isExecutableFile(atPath: cgSession) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: cgSession)
            p.arguments = ["-suspend"]
            try? p.run()
        } else {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            p.arguments = ["displaysleepnow"]
            try? p.run()
        }
        #endif
    }

    /// 立即让 Mac 进入休眠（使用 macOS 官方 pmset sleepnow）
    public func sleepMacNow() {
        #if canImport(AppKit)
        overlay.dismissAll()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["sleepnow"]
        try? p.run()
        #endif
    }

    public func snooze(minutes: Int? = nil) {
        engine.snooze(minutes: minutes, at: Date())
        snapshot = engine.snapshot()
        stopRestUITimer()
        #if canImport(AppKit) && canImport(SwiftUI)
        overlay.dismissAll()
        #endif
        scheduleNextWake()
    }

    /// 休息中再延长 N 分钟（不退出全屏遮罩）
    public func extendBreak(minutes: Int = 5) {
        engine.extendBreak(minutes: minutes, at: Date())
        snapshot = engine.snapshot()
        #if canImport(AppKit) && canImport(SwiftUI)
        overlay.updateCountdown(
            remainingSeconds: snapshot.remainingSeconds(),
            pausedByActivity: snapshot.restPausedByActivity
        )
        #endif
        scheduleNextWake()
    }

    public func skipBreak() {
        _ = engine.skipBreak(at: Date())
        persistAndRefresh()
        stopRestUITimer()
        #if canImport(AppKit) && canImport(SwiftUI)
        overlay.dismissAll()
        #endif
        scheduleNextWake()
    }

    public func togglePause() {
        engine.toggleManualPause(at: Date())
        snapshot = engine.snapshot()
        scheduleNextWake()
    }

    public func logWater() {
        engine.logWater(at: Date())
        persistAndRefresh()
    }

    public func logEyeRest() {
        engine.logEyeRest(at: Date())
        persistAndRefresh()
    }

    public func dailySummaries(days: Int) -> [OmniWorkBreakDailySummary] {
        engine.dailySummaries(days: days, endingAt: Date())
    }

    public func exportArchiveJSON() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(engine.exportArchive(at: Date()))
    }

    @discardableResult
    public func importArchiveJSON(_ data: Data) -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let archive = try? decoder.decode(OmniWorkBreakArchive.self, from: data) else { return 0 }
        let added = engine.mergeArchive(archive)
        if added > 0 {
            persistAndRefresh()
        }
        return added
    }

    /// 真实读取 macOS 通知权限状态（严禁伪造授权结果）
    public func refreshNotificationAuthorizationStatus() {
        #if canImport(UserNotifications)
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.bundleIdentifier != nil else {
            notificationAuthStatus = .unavailable
            return
        }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let mapped: OmniNotificationAuthStatus
            switch settings.authorizationStatus {
            case .notDetermined: mapped = .notDetermined
            case .authorized: mapped = .authorized
            case .denied: mapped = .denied
            case .provisional: mapped = .provisional
            case .ephemeral: mapped = .provisional
            @unknown default: mapped = .unavailable
            }
            Task { @MainActor [weak self] in
                self?.notificationAuthStatus = mapped
            }
        }
        #else
        notificationAuthStatus = .unavailable
        #endif
    }

    /// 主动引导用户弹出系统通知授权弹窗
    public func requestNotificationAuthorization() {
        #if canImport(UserNotifications)
        guard Bundle.main.bundleURL.pathExtension == "app",
              Bundle.main.bundleIdentifier != nil else {
            notificationAuthStatus = .unavailable
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refreshNotificationAuthorizationStatus()
            }
        }
        #endif
    }

    /// 打开系统设置 -> 通知面板（当权限已被拒绝时引导用户手动开启）
    public func openSystemNotificationSettings() {
        #if canImport(AppKit)
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    /// 发送测试提醒（方便用户立即预览浮窗/通知效果）
    public func sendTestReminder() {
        handleEvent(.breakDue(isLongBreak: false, recommendedDurationSeconds: config.shortBreakMinutes * 60))
    }

    public func addCustomReminder(_ reminder: OmniCustomReminder) {
        guard !reminder.title.isEmpty else { return }
        var next = config
        next.customReminders.append(reminder)
        updateConfig(next)
    }

    public func updateCustomReminder(_ reminder: OmniCustomReminder) {
        var next = config
        if let idx = next.customReminders.firstIndex(where: { $0.id == reminder.id }) {
            next.customReminders[idx] = reminder
            updateConfig(next)
        }
    }

    public func removeCustomReminder(id: String) {
        var next = config
        next.customReminders.removeAll { $0.id == id }
        updateConfig(next)
    }

    public func previewCustomReminder(_ reminder: OmniCustomReminder) {
        handleEvent(.customReminderDue(reminder))
    }

    /// 熄屏/系统休眠时调用：取消所有定时唤醒，确保 0 Hz
    public func handleScreenSleep() {
        cancelTimers()
    }

    /// 亮屏/系统唤醒时调用：按绝对时间重算状态并安排下一次单次唤醒
    public func handleScreenWake() {
        guard config.isEnabled else { return }
        evaluateNow()
        scheduleNextWake()
    }

    private func evaluateNow() {
        let idle = currentSystemIdleSeconds()
        let inMeeting = isInMeetingProvider?() ?? false
        let events = engine.tick(at: Date(), idleSeconds: idle, isInMeeting: inMeeting)
        if !events.isEmpty {
            store.saveRecords(engine.records)
        }
        snapshot = engine.snapshot()
        for ev in events {
            handleEvent(ev)
        }
        if engine.phase == .resting {
            startRestUITimer()
        } else {
            stopRestUITimer()
        }
    }

    private func handleEvent(_ event: OmniWorkBreakEvent) {
        let shouldNotify = (config.reminderStyle == .systemNotification || config.alsoSendSystemNotification)
        switch event {
        case .breakDue(let isLong, let durSecs):
            let title = OmniL10n.tr(isLong ? "workBreak.notify.longBreakTitle" : "workBreak.notify.shortBreakTitle")
            let body = OmniL10n.trFormat("workBreak.notify.breakBody", max(1, durSecs / 60))
            if shouldNotify {
                deliverSystemNotification(id: "torus.workbreak.due", title: title, body: body)
            }
            if config.reminderStyle != .systemNotification {
                presentDueOverlay(title: title, subtitle: body, isLongBreak: isLong, durationSeconds: durSecs)
            }
        case .breakStarted(let isLong, let durSecs):
            presentActiveBreakUI(isLongOverride: isLong, durationOverride: durSecs)
        case .breakCompleted:
            stopRestUITimer()
            #if canImport(AppKit) && canImport(SwiftUI)
            overlay.dismissAll()
            #endif
            if shouldNotify {
                deliverSystemNotification(
                    id: "torus.workbreak.done",
                    title: OmniL10n.tr("workBreak.notify.doneTitle"),
                    body: OmniL10n.tr("workBreak.notify.doneBody")
                )
            }
        case .breakSkipped:
            break
        case .eyeRestDue:
            let title = OmniL10n.tr("workBreak.notify.eyeTitle")
            let body = OmniL10n.tr("workBreak.notify.eyeBody")
            if shouldNotify {
                deliverSystemNotification(id: "torus.workbreak.eye", title: title, body: body)
            }
        case .waterDue:
            let title = OmniL10n.tr("workBreak.notify.waterTitle")
            let body = OmniL10n.tr("workBreak.notify.waterBody")
            if shouldNotify {
                deliverSystemNotification(id: "torus.workbreak.water", title: title, body: body)
            }
        case .customReminderDue(let reminder):
            let title = reminder.title
            let body = reminder.body.isEmpty ? OmniL10n.tr("workBreak.custom.defaultBody") : reminder.body
            if shouldNotify {
                deliverSystemNotification(id: "torus.workbreak.custom.\(reminder.id)", title: title, body: body)
            }
            if config.reminderStyle != .systemNotification {
                presentDueOverlay(title: title, subtitle: body, isLongBreak: false, durationSeconds: config.shortBreakMinutes * 60)
            }
        }
    }

    private func presentDueOverlay(title: String, subtitle: String, isLongBreak: Bool, durationSeconds: Int) {
        #if canImport(AppKit) && canImport(SwiftUI)
        let accent = accentThemeProvider?() ?? .cobalt
        let glass = glassIntensityProvider?() ?? 0.65
        if config.reminderStyle == .fullScreenOverlay {
            overlay.showFullScreen(
                title: title,
                subtitle: subtitle,
                isLongBreak: isLongBreak,
                isResting: false,
                remainingSeconds: durationSeconds,
                totalSeconds: durationSeconds,
                pausedByActivity: false,
                accentTheme: accent,
                glassIntensity: glass
            )
        } else {
            overlay.showCorner(
                title: title,
                subtitle: subtitle,
                isLongBreak: isLongBreak,
                isResting: false,
                remainingSeconds: durationSeconds,
                totalSeconds: durationSeconds,
                pausedByActivity: false,
                accentTheme: accent,
                glassIntensity: glass
            )
        }
        #endif
    }

    private func presentActiveBreakUI(
        isLongOverride: Bool? = nil,
        durationOverride: Int? = nil,
        forceFullScreen: Bool = false
    ) {
        #if canImport(AppKit) && canImport(SwiftUI)
        let isLong = isLongOverride ?? engine.isLongBreakNext
        let total = durationOverride ?? engine.activeRestDurationSeconds
        let rem = engine.snapshot().remainingSeconds()
        let title = OmniL10n.tr("workBreak.notify.shortBreakTitle")
        let subtitle = OmniL10n.tr("workBreak.overlay.restingHint")
        let accent = accentThemeProvider?() ?? .cobalt
        let glass = glassIntensityProvider?() ?? 0.65
        if forceFullScreen || config.reminderStyle == .fullScreenOverlay {
            overlay.showFullScreen(
                title: title,
                subtitle: subtitle,
                isLongBreak: isLong,
                isResting: true,
                remainingSeconds: rem,
                totalSeconds: max(1, total),
                pausedByActivity: engine.restPausedByActivity,
                accentTheme: accent,
                glassIntensity: glass
            )
        } else {
            overlay.showCorner(
                title: title,
                subtitle: subtitle,
                isLongBreak: isLong,
                isResting: true,
                remainingSeconds: rem,
                totalSeconds: max(1, total),
                pausedByActivity: engine.restPausedByActivity,
                accentTheme: accent,
                glassIntensity: glass
            )
        }
        #endif
    }

    private func deliverSystemNotification(id: String, title: String, body: String) {
        #if canImport(UserNotifications)
        guard notificationAuthStatus.canDeliverNotification else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
        #endif
    }

    private func scheduleNextWake() {
        nextWakeTimer?.invalidate()
        nextWakeTimer = nil
        guard config.isEnabled else { return }
        let interval: TimeInterval
        if let end = engine.phaseEndDate {
            interval = max(1.0, min(60.0, end.timeIntervalSinceNow + 0.25))
        } else {
            interval = 30.0
        }
        nextWakeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.evaluateNow()
                self.scheduleNextWake()
            }
        }
    }

    private func startRestUITimer() {
        guard restUITimer == nil else { return }
        restUITimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.evaluateNow()
                var autoLockRem: Int? = nil
                if self.isFullScreenBreakActive && self.engine.phase == .resting && self.config.autoLockDuringFullScreenBreak {
                    let idle = self.currentSystemIdleSeconds()
                    // 只要有键鼠移动/操作（idle < 1.0s），倒计时即自动重置回完整等待时长
                    let remaining = idle < 1.0
                        ? self.config.autoLockDelaySeconds
                        : Int(ceil(Double(self.config.autoLockDelaySeconds) - idle))
                    if remaining <= 0 && !self.didAutoLockThisBreak {
                        self.didAutoLockThisBreak = true
                        if self.config.idleActionDuringFullScreenBreak == .screenSaver {
                            self.startScreenSaverNow()
                        } else {
                            self.lockScreenNow()
                        }
                        return
                    }
                    autoLockRem = max(0, remaining)
                }
                #if canImport(AppKit) && canImport(SwiftUI)
                self.overlay.updateCountdown(
                    remainingSeconds: self.snapshot.remainingSeconds(),
                    pausedByActivity: self.snapshot.restPausedByActivity,
                    autoLockRemainingSeconds: autoLockRem,
                    autoLockEnabled: self.config.autoLockDuringFullScreenBreak,
                    autoLockDelaySeconds: self.config.autoLockDelaySeconds,
                    idleAction: self.config.idleActionDuringFullScreenBreak
                )
                #endif
            }
        }
    }

    private func stopRestUITimer() {
        restUITimer?.invalidate()
        restUITimer = nil
        isFullScreenBreakActive = false
        didAutoLockThisBreak = false
    }

    private func cancelTimers() {
        nextWakeTimer?.invalidate()
        nextWakeTimer = nil
        stopRestUITimer()
    }

    private func persistAndRefresh() {
        store.saveRecords(engine.records)
        snapshot = engine.snapshot()
    }

    private func currentSystemIdleSeconds() -> TimeInterval {
        #if canImport(CoreGraphics)
        let anyEvent = CGEventType(rawValue: UInt32.max)!
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
        #else
        return 0
        #endif
    }
}
