import Foundation
#if canImport(EventKit)
import EventKit
#endif

/// 日历访问授权状态映射
public enum OmniCalendarAuthorizationState: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
}

/// 按需 EventKit 日历日程提供者（未启用或未授权绝不主动弹框或轮询）
@MainActor
public final class OmniCalendarMeetingProvider {
    #if canImport(EventKit) && os(macOS)
    private let eventStore = EKEventStore()
    #endif

    public init() {}

    public func currentAuthorizationState() -> OmniCalendarAuthorizationState {
        #if canImport(EventKit) && os(macOS)
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .authorized:
            return .authorized
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted, .writeOnly:
            return .denied
        @unknown default:
            return .denied
        }
        #else
        return .denied
        #endif
    }

    public func requestAccess() async -> Bool {
        #if canImport(EventKit) && os(macOS)
        if currentAuthorizationState() == .authorized {
            return true
        }
        do {
            if #available(macOS 14.0, *) {
                return try await eventStore.requestFullAccessToEvents()
            } else {
                return try await withCheckedThrowingContinuation { cont in
                    eventStore.requestAccess(to: .event) { granted, error in
                        if let error {
                            cont.resume(throwing: error)
                        } else {
                            cont.resume(returning: granted)
                        }
                    }
                }
            }
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    public func fetchUpcomingMeetings(now: Date = Date(), limit: Int = 3) -> [OmniUpcomingMeetingItem] {
        #if canImport(EventKit) && os(macOS)
        guard currentAuthorizationState() == .authorized else { return [] }
        let cal = Calendar.current
        let endOfDay = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
        let startWindow = now.addingTimeInterval(-3600)
        let predicate = eventStore.predicateForEvents(withStart: startWindow, end: endOfDay, calendars: nil)
        let events = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }

        return events.prefix(max(1, limit)).map { ev in
            let parsed = OmniMeetingLinkParser.extract(url: ev.url, location: ev.location, notes: ev.notes)
            return OmniUpcomingMeetingItem(
                id: ev.eventIdentifier ?? "\(ev.title ?? "")-\(ev.startDate.timeIntervalSince1970)",
                title: (ev.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? ev.title! : "Untitled",
                startDate: ev.startDate,
                endDate: ev.endDate,
                calendarTitle: ev.calendar?.title ?? "",
                meetingURL: parsed?.url,
                platform: parsed?.platform
            )
        }
        #else
        return []
        #endif
    }
}
