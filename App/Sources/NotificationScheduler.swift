import Foundation
import Observation
import UserNotifications
import UnioDomain
import FeatureSettings

/// Local notifications only (no push server). What to send is decided by `NotificationPlanner`
/// in UnioDomain (unit-tested); this file only maps plans to `UNNotificationRequest`s and handles actions.
enum NotificationScheduler {
    enum Category: String, CaseIterable {
        case lecture = "LECTURE", online = "ONLINE_CLASS", exam = "EXAM", change = "SCHEDULE_CHANGE"
        case grade = "GRADE", announcement = "ANNOUNCEMENT", assignment = "ASSIGNMENT", recap = "WEEKLY_RECAP"

        init(_ kind: NotificationKind) {
            switch kind {
            case .lecture: self = .lecture
            case .onlineClass: self = .online
            case .exam: self = .exam
            case .scheduleChange: self = .change
            case .grade: self = .grade
            case .announcement: self = .announcement
            case .assignment: self = .assignment
            case .weeklyRecap: self = .recap
            }
        }
    }

    enum Action: String {
        case join = "JOIN", attended = "ATTENDED", snooze = "SNOOZE_10", openLink = "OPEN_LINK"
        case markRead = "MARK_READ", remindLater = "REMIND_1H"
    }

    /// Prefixes of scheduled (not immediate) requests; cleared and rebuilt on every reschedule.
    private static let scheduledPrefixes = ["lecture-", "exam-", "assignment-", "recap-"]

    // MARK: Setup

    static func registerCategories() {
        func action(_ id: Action, _ title: String, _ symbol: String, foreground: Bool = false) -> UNNotificationAction {
            UNNotificationAction(identifier: id.rawValue, title: title, options: foreground ? [.foreground] : [],
                                 icon: UNNotificationActionIcon(systemImageName: symbol))
        }
        let join = action(.join, "انضم الآن", "video.fill", foreground: true)
        let attended = action(.attended, "سجّل حضوري", "checkmark.circle.fill")
        let snooze = action(.snooze, "ذكّرني بعد ١٠ دقايق", "clock.arrow.circlepath")
        let open = action(.openLink, "افتح", "arrow.up.right.square", foreground: true)
        let read = action(.markRead, "تمت القراءة", "envelope.open.fill")
        let later = action(.remindLater, "ذكّرني بعد ساعة", "clock.fill")

        let actions: [Category: [UNNotificationAction]] = [
            .lecture: [attended, snooze], .online: [join, attended, snooze],
            .announcement: [open, read], .assignment: [open, later],
        ]
        let categories = Set(Category.allCases.map { category in
            UNNotificationCategory(identifier: category.rawValue, actions: actions[category] ?? [], intentIdentifiers: [],
                                   hiddenPreviewsBodyPlaceholder: "تنبيه من Unio", options: [])
        })
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    @discardableResult
    static func requestAuthorization() async -> Bool {
        // providesAppNotificationSettings adds an "Unio notification settings" link in iOS Settings.
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge, .providesAppNotificationSettings])) ?? false
    }

    static func isAuthorized() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    // MARK: Scheduling

    /// Rebuilds every scheduled reminder from current data. Safe to call often: it replaces, never duplicates.
    static func reschedule(schedule: SemesterSchedule?, exams: [Exam], assignments: [Assignment],
                           calendar: Calendar, now: Date) async {
        let planner = NotificationPlanner(preferences: SettingsModel.loadNotifications(), calendar: calendar)
        var planned: [PlannedNotification] = []
        if let schedule { planned += planner.lectureReminders(for: schedule) }
        planned += planner.examReminders(for: exams, now: now)
        planned += planner.assignmentReminders(for: assignments, now: now)
        if let recap = planner.weeklyRecap(schedule: schedule, exams: exams, assignments: assignments, now: now) {
            planned.append(recap)
        }

        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests().map(\.identifier)
            .filter { id in scheduledPrefixes.contains { id.hasPrefix($0) } }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        for item in NotificationPlanner.budget(planned) {
            try? await center.add(request(for: item, calendar: calendar))
        }
    }

    /// Real changes found by a sync (room, time, sections, grades).
    static func notify(changes: [SemesterChange], calendar: Calendar = .current) async {
        let planner = NotificationPlanner(preferences: SettingsModel.loadNotifications(), calendar: calendar)
        await deliver(planner.changeAlerts(for: changes, now: .now), calendar: calendar)
    }

    /// New important/urgent announcements from email or Classroom. Body is the on-device summary only.
    static func notify(announcements: [Announcement], calendar: Calendar = .current) async {
        let planner = NotificationPlanner(preferences: SettingsModel.loadNotifications(), calendar: calendar)
        await deliver(planner.announcementAlerts(for: announcements, now: .now), calendar: calendar)
    }

    static func sendTest() async {
        let test = PlannedNotification(id: "test-\(UUID().uuidString)", kind: .announcement, title: "Unio",
                                       body: "التنبيهات شغالة تمام", threadID: "test", trigger: .immediately, route: .settings)
        await deliver([test], calendar: .current)
    }

    /// Re-sends a delivered notification later ("ذكّرني بعد ١٠ دقايق" / "بعد ساعة").
    static func snooze(_ content: UNNotificationContent, minutes: Int) async {
        guard let copy = content.mutableCopy() as? UNMutableNotificationContent else { return }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false)
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: "snooze-\(UUID().uuidString)", content: copy, trigger: trigger))
    }

    static func setBadge(_ count: Int) async {
        try? await UNUserNotificationCenter.current().setBadgeCount(count)
    }

    static func removeAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        Task { await setBadge(0) }
    }

    // MARK: Mapping

    private static func deliver(_ planned: [PlannedNotification], calendar: Calendar) async {
        for item in planned { try? await UNUserNotificationCenter.current().add(request(for: item, calendar: calendar)) }
    }

    static func request(for item: PlannedNotification, calendar: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.threadIdentifier = item.threadID
        content.categoryIdentifier = Category(item.kind).rawValue
        content.relevanceScore = item.relevance
        content.targetContentIdentifier = item.route.rawValue
        content.sound = item.playsSound ? .default : nil
        content.interruptionLevel = switch item.urgency {
        case .passive: .passive
        case .active: .active
        case .timeSensitive: .timeSensitive
        }
        var info = item.info
        info["route"] = item.route.rawValue
        content.userInfo = info

        let trigger: UNNotificationTrigger?
        switch item.trigger {
        case .weekly(let weekday, let time):
            trigger = UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: time.hour, minute: time.minute, weekday: weekday.rawValue), repeats: true)
        case .at(let date):
            trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date), repeats: false)
        case .immediately:
            trigger = nil
        }
        return UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
    }
}

/// Where a tapped notification wants to go. `RootView` watches `route` and switches tabs.
@MainActor
@Observable
final class NotificationRouter {
    static let shared = NotificationRouter()
    var route: NotificationRoute?
}
