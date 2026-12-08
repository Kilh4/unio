import Foundation
import UserNotifications
import UnioDomain

/// Local notifications only (no push server). Lecture reminders repeat weekly; change alerts are diff-based.
enum NotificationScheduler {
    static let onlineCategory = "ONLINE_CLASS"
    static let joinAction = "JOIN"

    static func registerCategories() {
        let join = UNNotificationAction(identifier: joinAction, title: "انضم الآن", options: [.foreground])
        let category = UNNotificationCategory(identifier: onlineCategory, actions: [join], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func scheduleLectureReminders(_ schedule: SemesterSchedule, leadMinutes: Int, onlineLeadMinutes: Int) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("lecture-") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard leadMinutes > 0 || onlineLeadMinutes > 0 else { return }

        for meeting in schedule.meetings {
            let isOnline: Bool
            let link: URL?
            if case .online(let url) = meeting.mode { isOnline = true; link = url } else { isOnline = false; link = nil }
            let lead = isOnline ? onlineLeadMinutes : leadMinutes
            guard lead > 0 else { continue }
            let fire = meeting.start.minutes - lead
            guard fire >= 0 else { continue }

            let content = UNMutableNotificationContent()
            let title = schedule.section(for: meeting.courseCode)?.course.title ?? meeting.courseCode.rawValue
            content.title = title
            content.body = isOnline ? "الكلاس الأونلاين يبدأ بعد \(lead) دقيقة" : "بعد \(lead) دقيقة · القاعة \(meeting.room ?? "—")"
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            if isOnline {
                content.categoryIdentifier = onlineCategory
                if let link { content.userInfo = ["join": link.absoluteString] }
            }
            var components = DateComponents()
            components.weekday = meeting.weekday.rawValue
            components.hour = fire / 60
            components.minute = fire % 60
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "lecture-\(meeting.id)", content: content, trigger: trigger))
        }
    }

    static func scheduleExamReminders(_ exams: [Exam], calendar: Calendar) async {
        let center = UNUserNotificationCenter.current()
        for exam in exams {
            guard let day = calendar.date(from: exam.date),
                  let eveningBefore = calendar.date(byAdding: .hour, value: -4, to: day) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "اختبار بكرة: \(exam.courseCode.rawValue)"
            content.body = "الساعة \(exam.start.description)\(exam.room.map { " · \($0)" } ?? "") — بالتوفيق!"
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: eveningBefore), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "exam-\(exam.id)", content: content, trigger: trigger))
        }
    }

    /// Urgent alerts for real changes only (room change, new grade, section change).
    static func notify(changes: [SemesterChange]) async {
        let center = UNUserNotificationCenter.current()
        for change in changes {
            let content = UNMutableNotificationContent()
            switch change {
            case .roomChanged(let course, _, _, let to):
                content.title = "تغيّرت القاعة: \(course.rawValue)"
                content.body = "القاعة الجديدة: \(to ?? "—")"
                content.interruptionLevel = .timeSensitive
            case .timeChanged(let course, _, _, let toStart):
                content.title = "تغيّر الموعد: \(course.rawValue)"
                content.body = "الموعد الجديد: \(toStart.description)"
                content.interruptionLevel = .timeSensitive
            case .gradePosted(let grade):
                content.title = "نزلت درجة جديدة 🎓"
                content.body = grade.course.title
            case .gpaChanged(_, let to):
                content.title = "تحدّث معدلك"
                content.body = to.map { String(format: "المعدل التراكمي: %.2f", $0) } ?? ""
            case .sectionAdded(let section):
                content.title = "انضاف مقرر لجدولك"
                content.body = section.course.title
            case .sectionRemoved(let section):
                content.title = "انحذف مقرر من جدولك"
                content.body = section.course.title
            }
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    /// New important/urgent announcements from email or Classroom. Body is the on-device summary only.
    static func notify(announcements: [Announcement]) async {
        let center = UNUserNotificationCenter.current()
        for item in announcements.prefix(5) {
            let content = UNMutableNotificationContent()
            content.title = item.courseCode.map { "\($0.rawValue): \(item.title)" } ?? item.title
            content.body = item.summary ?? ""
            content.threadIdentifier = "announcements"
            content.interruptionLevel = item.priority == .urgent ? .timeSensitive : .active
            content.sound = item.priority == .urgent ? .default : nil
            try? await center.add(UNNotificationRequest(identifier: "ann-\(item.id)", content: content, trigger: nil))
        }
    }

    static func removeAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}
