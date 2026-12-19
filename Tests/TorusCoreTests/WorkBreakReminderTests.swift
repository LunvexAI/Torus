import XCTest
import Foundation
@testable import TorusCore

final class WorkBreakReminderTests: XCTestCase {
    func testDefaultConfigUsesCornerOverlayAndFriendlyNameBounds() {
        let cfg = OmniWorkBreakConfig.default
        XCTAssertFalse(cfg.isEnabled)
        XCTAssertEqual(cfg.reminderStyle, .cornerOverlay)
        XCTAssertEqual(cfg.workMinutes, 45)
        XCTAssertEqual(cfg.shortBreakMinutes, 5)
        XCTAssertEqual(cfg.longBreakMinutes, 15)
        XCTAssertFalse(cfg.requiresSystemNotificationPermission, "未启用时不应请求通知权限")

        var enabled = cfg
        enabled.isEnabled = true
        XCTAssertTrue(enabled.requiresSystemNotificationPermission, "默认开启角落浮窗+系统通知补充时应提示授权")
    }

    func testWorkToBreakToCompletionAndLongBreakCycle() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        cfg.workMinutes = 25
        cfg.shortBreakMinutes = 5
        cfg.longBreakMinutes = 15
        cfg.sessionsBeforeLongBreak = 2
        cfg.pauseCountdownOnActivityDuringRest = false

        var engine = OmniWorkBreakEngine(config: cfg)
        engine.startWorkSession(at: t0, resetSubReminders: true)
        XCTAssertEqual(engine.phase, .working)
        XCTAssertFalse(engine.isLongBreakNext)

        let due1 = engine.tick(at: t0.addingTimeInterval(25 * 60 + 1), idleSeconds: 10)
        XCTAssertEqual(due1, [.breakDue(isLongBreak: false, recommendedDurationSeconds: 5 * 60)])
        XCTAssertEqual(engine.phase, .breakDue)

        _ = engine.startBreak(at: t0.addingTimeInterval(25 * 60 + 2))
        let done1 = engine.tick(at: t0.addingTimeInterval(30 * 60 + 3), idleSeconds: 10)
        XCTAssertEqual(done1, [.breakCompleted(isLongBreak: false, durationSeconds: 5 * 60)])
        XCTAssertEqual(engine.sessionsSinceLongBreak, 1)
        XCTAssertTrue(engine.isLongBreakNext)

        // 第二轮应触发长休息
        let due2 = engine.tick(at: t0.addingTimeInterval(55 * 60 + 4), idleSeconds: 10)
        XCTAssertEqual(due2, [.breakDue(isLongBreak: true, recommendedDurationSeconds: 15 * 60)])
    }

    func testSkipRecordsSkippedNotCompleted() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        var engine = OmniWorkBreakEngine(config: cfg)
        engine.startWorkSession(at: t0)
        let ev = engine.skipBreak(at: t0.addingTimeInterval(10))
        XCTAssertEqual(ev, .breakSkipped)
        let snap = engine.snapshot(at: t0.addingTimeInterval(10))
        XCTAssertEqual(snap.todayCompletedBreaks, 0)
        XCTAssertEqual(snap.todaySkippedBreaks, 1)
    }

    func testMeetingAndIdleAutoPause() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        cfg.workMinutes = 45
        cfg.idleResetMinutes = 10
        cfg.pauseDuringMeetings = true

        var engine = OmniWorkBreakEngine(config: cfg)
        engine.startWorkSession(at: t0)

        // 会议中自动暂停
        _ = engine.tick(at: t0.addingTimeInterval(60), idleSeconds: 0, isInMeeting: true)
        XCTAssertEqual(engine.phase, .pausedByMeeting)
        _ = engine.tick(at: t0.addingTimeInterval(120), idleSeconds: 0, isInMeeting: false)
        XCTAssertEqual(engine.phase, .working)

        // 离开工位超过 10 分钟自动进入 idle 并重置
        _ = engine.tick(at: t0.addingTimeInterval(900), idleSeconds: 601, isInMeeting: false)
        XCTAssertEqual(engine.phase, .pausedByIdle)
        _ = engine.tick(at: t0.addingTimeInterval(960), idleSeconds: 1, isInMeeting: false)
        XCTAssertEqual(engine.phase, .working)
    }

    func testArchiveMergeDeduplicatesByID() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let r1 = OmniWorkBreakRecord(id: "a", timestamp: t0, kind: .shortBreak, outcome: .completed, durationSeconds: 300)
        let r2 = OmniWorkBreakRecord(id: "b", timestamp: t0.addingTimeInterval(600), kind: .water, outcome: .completed, durationSeconds: 0)
        var engine = OmniWorkBreakEngine(config: .default, records: [r1])
        let added = engine.mergeArchive(OmniWorkBreakArchive(exportedAt: t0, records: [r1, r2]))
        XCTAssertEqual(added, 1)
        XCTAssertEqual(engine.records.count, 2)
    }

    func testRestCountdownPausesOnUserActivity() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        cfg.pauseCountdownOnActivityDuringRest = true
        var engine = OmniWorkBreakEngine(config: cfg)
        _ = engine.startBreak(at: t0)
        _ = engine.tick(at: t0.addingTimeInterval(10), idleSeconds: 0.2)
        XCTAssertTrue(engine.restPausedByActivity)
        _ = engine.tick(at: t0.addingTimeInterval(15), idleSeconds: 3.0)
        XCTAssertFalse(engine.restPausedByActivity)
    }

    func testDailySummariesCountAndStreak() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let r1 = OmniWorkBreakRecord(timestamp: yesterday.addingTimeInterval(3600), kind: .shortBreak, outcome: .completed, durationSeconds: 300)
        let r2 = OmniWorkBreakRecord(timestamp: today.addingTimeInterval(3600), kind: .shortBreak, outcome: .completed, durationSeconds: 300)
        let r3 = OmniWorkBreakRecord(timestamp: today.addingTimeInterval(7200), kind: .water, outcome: .completed, durationSeconds: 0)
        let engine = OmniWorkBreakEngine(config: .default, records: [r1, r2, r3], calendar: cal)
        let snap = engine.snapshot(at: today.addingTimeInterval(8000))
        XCTAssertEqual(snap.streakDays, 2)
        XCTAssertEqual(snap.todayCompletedBreaks, 1)
        XCTAssertEqual(snap.todayWaterCount, 1)
        XCTAssertEqual(engine.dailySummaries(days: 7, endingAt: today).count, 7)
    }

    func testCustomReminderFiresAndLegacyConfigDecodes() throws {
        // 旧版无 customReminders 字段的 JSON 必须无损解码
        let legacyJSON = #"{"isEnabled":true,"workMinutes":30,"shortBreakMinutes":5,"longBreakMinutes":15,"sessionsBeforeLongBreak":4,"snoozeMinutes":5,"dailyBreakGoal":8,"reminderStyle":"cornerOverlay","alsoSendSystemNotification":true,"eyeRestEnabled":false,"eyeRestIntervalMinutes":20,"waterReminderEnabled":false,"waterReminderIntervalMinutes":60,"dailyWaterGoal":8,"pauseDuringMeetings":true,"idleResetMinutes":10,"pauseCountdownOnActivityDuringRest":true,"workScheduleEnabled":false,"workStartMinutes":540,"workEndMinutes":1110,"workdays":[2,3,4,5,6]}"#
        let decoded = try JSONDecoder().decode(OmniWorkBreakConfig.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.customReminders, [])

        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        cfg.workMinutes = 60
        let custom = OmniCustomReminder(id: "stretch", title: "站立伸展", body: "活动肩颈", intervalMinutes: 15, isEnabled: true)
        cfg.customReminders = [custom]

        var engine = OmniWorkBreakEngine(config: cfg)
        engine.startWorkSession(at: t0, resetSubReminders: true)
        let evs = engine.tick(at: t0.addingTimeInterval(15 * 60 + 1), idleSeconds: 10)
        XCTAssertEqual(evs, [.customReminderDue(custom)])
    }

    func testExtendBreakAddsTimeDuringActiveRest() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        cfg.shortBreakMinutes = 5
        var engine = OmniWorkBreakEngine(config: cfg)
        _ = engine.startBreak(at: t0)
        let before = engine.snapshot(at: t0).remainingSeconds(at: t0)
        XCTAssertEqual(before, 300)

        engine.extendBreak(minutes: 5, at: t0.addingTimeInterval(60))
        let after = engine.snapshot(at: t0.addingTimeInterval(60)).remainingSeconds(at: t0.addingTimeInterval(60))
        XCTAssertEqual(after, 540, "剩余 4 分钟时再加 5 分钟应为 9 分钟（540 秒）")
        XCTAssertEqual(engine.phase, .resting)
    }

    func testWorkBreakCapsulePersistsInPreferencesAndCountdownDatesPopulate() throws {
        // 1. showsWorkBreakCapsule 必须通过 OmniPreferencesStore.AppearancePreferences JSON 往返持久化
        var scene = OmniSceneState()
        scene.showsWorkBreakCapsule = true
        let prefs = OmniPreferencesStore.AppearancePreferences(scene: scene)
        let data = try JSONEncoder().encode(prefs)
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: data)
        var restored = OmniSceneState()
        decoded.apply(to: &restored)
        XCTAssertTrue(restored.showsWorkBreakCapsule, "showsWorkBreakCapsule 重启后必须保留")

        // 2. 下拉面板所需各提醒倒计时日期必须正确计算
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        var cfg = OmniWorkBreakConfig.default
        cfg.isEnabled = true
        cfg.eyeRestEnabled = true
        cfg.eyeRestIntervalMinutes = 20
        cfg.waterReminderEnabled = true
        cfg.waterReminderIntervalMinutes = 60
        let custom = OmniCustomReminder(id: "c1", title: "站立", intervalMinutes: 30, isEnabled: true)
        cfg.customReminders = [custom]
        var engine = OmniWorkBreakEngine(config: cfg)
        engine.startWorkSession(at: t0, resetSubReminders: true)
        let snap = engine.snapshot(at: t0)
        XCTAssertEqual(snap.nextEyeRestDate, t0.addingTimeInterval(20 * 60))
        XCTAssertEqual(snap.nextWaterDate, t0.addingTimeInterval(60 * 60))
        XCTAssertEqual(snap.nextCustomReminderDates["c1"], t0.addingTimeInterval(30 * 60))
        XCTAssertEqual(OmniWorkBreakSnapshot.formattedCountdown(until: snap.nextEyeRestDate, at: t0), "20:00")
    }
}
