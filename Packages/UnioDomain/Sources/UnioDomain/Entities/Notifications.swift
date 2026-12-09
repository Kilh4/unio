import Foundation

/// The kinds of alert Unio can send. Each kind can be switched off on its own in Settings.
public enum NotificationKind: String, CaseIterable, Sendable, Codable {
    case lecture, onlineClass, exam, scheduleChange, grade, announcement, assignment, weeklyRecap

    public var arabicTitle: String {
        switch self {
        case .lecture: "تذكير المحاضرات"
        case .onlineClass: "الكلاسات الأونلاين"
        case .exam: "الاختبارات"
        case .scheduleChange: "تغيير القاعة أو الموعد"
        case .grade: "الدرجات والمعدل"
        case .announcement: "الإعلانات المهمة"
        case .assignment: "مواعيد التسليم"
        case .weeklyRecap: "ملخص الأسبوع (الخميس مساءً)"
        }
    }

    /// Reminders the student set up on purpose. These still ring during quiet hours.
    public var ignoresQuietHours: Bool {
        switch self {
        case .lecture, .onlineClass, .exam: true
        default: false
        }
    }
}

/// Screens a notification can open. Raw values double as `targetContentIdentifier`
/// so iPad multi-window routes the tap to the right scene.
public enum NotificationRoute: String, Sendable, Codable, CaseIterable {
    case today, schedule, inbox, hub, exams, grades, courses, settings
}

/// How strongly iOS should present an alert (maps to `UNNotificationInterruptionLevel`).
public enum NotificationUrgency: Int, Sendable, Codable, Comparable {
    case passive = 0, active = 1, timeSensitive = 2
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A daily window (can wrap past midnight) when non-essential alerts arrive silently.
public struct QuietHours: Hashable, Sendable, Codable {
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(start: TimeOfDay, end: TimeOfDay) {
        self.start = start
        self.end = end
    }

    public static let night = QuietHours(start: TimeOfDay(hour: 23, minute: 0), end: TimeOfDay(hour: 7, minute: 0))

    public func contains(_ time: TimeOfDay) -> Bool {
        if start == end { return false }
        if start < end { return time >= start && time < end }
        return time >= start || time < end
    }
}

/// Everything the student can tune about alerts. Stored as JSON in UserDefaults by the app.
public struct NotificationPreferences: Hashable, Sendable, Codable {
    public var enabled: Set<NotificationKind>
    public var lectureLeadMinutes: Int
    public var onlineLeadMinutes: Int
    /// Hours before an exam to remind. Several values give several reminders.
    public var examLeadHours: [Int]
    public var assignmentLeadHours: Int
    public var quietHours: QuietHours?

    public init(enabled: Set<NotificationKind> = Set(NotificationKind.allCases), lectureLeadMinutes: Int = 15,
                onlineLeadMinutes: Int = 10, examLeadHours: [Int] = [20, 2], assignmentLeadHours: Int = 24,
                quietHours: QuietHours? = .night) {
        self.enabled = enabled
        self.lectureLeadMinutes = lectureLeadMinutes
        self.onlineLeadMinutes = onlineLeadMinutes
        self.examLeadHours = examLeadHours
        self.assignmentLeadHours = assignmentLeadHours
        self.quietHours = quietHours
    }

    public func allows(_ kind: NotificationKind) -> Bool { enabled.contains(kind) }

    public static let storageKey = "settings.notifications"
}

/// A notification described as plain data. The app turns it into a `UNNotificationRequest`;
/// keeping it here means the rules are unit-tested on Linux.
public struct PlannedNotification: Hashable, Sendable, Identifiable {
    public enum Trigger: Hashable, Sendable {
        /// Repeats every week at this weekday and time.
        case weekly(Weekday, TimeOfDay)
        case at(Date)
        case immediately
    }

    public let id: String
    public let kind: NotificationKind
    public var title: String
    public var body: String
    /// Groups alerts in Notification Center (one stack per course).
    public var threadID: String
    public var trigger: Trigger
    public var urgency: NotificationUrgency
    public var playsSound: Bool
    public var route: NotificationRoute
    /// 0...1, used by the Scheduled Summary to pick what to feature.
    public var relevance: Double
    /// Extra values for actions: "join" (meeting link), "link" (original item), "course", "announcement".
    public var info: [String: String]

    public init(id: String, kind: NotificationKind, title: String, body: String, threadID: String,
                trigger: Trigger, urgency: NotificationUrgency = .active,
                playsSound: Bool = true, route: NotificationRoute, relevance: Double = 0.5, info: [String: String] = [:]) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.threadID = threadID
        self.trigger = trigger
        self.urgency = urgency
        self.playsSound = playsSound
        self.route = route
        self.relevance = relevance
        self.info = info
    }
}
