import Foundation

/// Turns schedule, exams, assignments and changes into `PlannedNotification`s.
///
/// Rules in one place:
/// - every alert is grouped by course (`threadID`), so Notification Center shows one stack per course;
/// - kinds the student switched off produce nothing;
/// - during quiet hours, non-essential alerts arrive silently (passive) instead of being dropped;
/// - iOS keeps at most 64 pending requests per app, so `budget` keeps the soonest and most important.
public struct NotificationPlanner: Sendable {
    /// iOS limit for pending local notifications per app.
    public static let systemPendingLimit = 64

    public let preferences: NotificationPreferences
    public let calendar: Calendar

    public init(preferences: NotificationPreferences, calendar: Calendar) {
        self.preferences = preferences
        self.calendar = calendar
    }

    // MARK: Scheduled reminders

    /// Weekly reminders before each class meeting. Online classes carry the join link for the "انضم الآن" action.
    public func lectureReminders(for schedule: SemesterSchedule) -> [PlannedNotification] {
        schedule.meetings.compactMap { meeting in
            let link: URL?
            let isOnline: Bool
            if case .online(let url) = meeting.mode { isOnline = true; link = url } else { isOnline = false; link = nil }
            let kind: NotificationKind = isOnline ? .onlineClass : .lecture
            let lead = isOnline ? preferences.onlineLeadMinutes : preferences.lectureLeadMinutes
            guard preferences.allows(kind), lead > 0 else { return nil }

            // A lead that crosses midnight moves the reminder to the previous day.
            var fire = meeting.start.minutes - lead
            var weekday = meeting.weekday
            if fire < 0 {
                fire += 24 * 60
                weekday = Weekday(rawValue: weekday.rawValue == 1 ? 7 : weekday.rawValue - 1) ?? weekday
            }
            let title = schedule.section(for: meeting.courseCode)?.course.title ?? meeting.courseCode.rawValue
            let body = isOnline
                ? "الكلاس الأونلاين يبدأ بعد \(lead) دقيقة" + (link == nil ? " · الرابط لسا ما نزل" : "")
                : "بعد \(lead) دقيقة · القاعة \(meeting.room ?? "—")"
            var info = ["course": meeting.courseCode.rawValue]
            if let link { info["join"] = link.absoluteString }
            return PlannedNotification(
                id: "lecture-\(meeting.id)", kind: kind, title: title, body: body,
                threadID: Self.thread(for: meeting.courseCode),
                trigger: .weekly(weekday, TimeOfDay(minutes: fire)), urgency: .timeSensitive,
                route: isOnline ? .today : .schedule, relevance: 0.9, info: info)
        }
    }

    /// One reminder per lead time in `examLeadHours` (default: the evening before and two hours before).
    public func examReminders(for exams: [Exam], now: Date) -> [PlannedNotification] {
        guard preferences.allows(.exam) else { return [] }
        return exams.flatMap { exam -> [PlannedNotification] in
            guard let day = calendar.date(from: exam.date),
                  let start = calendar.date(byAdding: .minute, value: exam.start.minutes, to: calendar.startOfDay(for: day))
            else { return [] }
            return preferences.examLeadHours.sorted(by: >).compactMap { hours in
                let fire = start.addingTimeInterval(TimeInterval(-hours * 3600))
                guard fire > now else { return nil }
                let soon = hours <= 3
                return PlannedNotification(
                    id: "exam-\(exam.id)-\(hours)h", kind: .exam,
                    title: soon ? "اختبار \(exam.courseCode.rawValue) بعد \(hours) ساعة" : "اختبار بكرة: \(exam.courseCode.rawValue)",
                    body: "الساعة \(exam.start.description)\(exam.room.map { " · القاعة \($0)" } ?? "") — بالتوفيق!",
                    threadID: Self.thread(for: exam.courseCode),
                    trigger: .at(fire), urgency: soon ? .timeSensitive : .active,
                    route: .exams, relevance: soon ? 1 : 0.8, info: ["course": exam.courseCode.rawValue])
            }
        }
    }

    /// A reminder `assignmentLeadHours` before the due date for work that is not turned in yet.
    public func assignmentReminders(for assignments: [Assignment], now: Date) -> [PlannedNotification] {
        guard preferences.allows(.assignment) else { return [] }
        return assignments.compactMap { assignment in
            guard assignment.state == .assigned, let due = assignment.dueDate else { return nil }
            let fire = due.addingTimeInterval(TimeInterval(-preferences.assignmentLeadHours * 3600))
            guard fire > now else { return nil }
            var info: [String: String] = [:]
            if let code = assignment.courseCode { info["course"] = code.rawValue }
            if let link = assignment.link { info["link"] = link.absoluteString }
            let planned = PlannedNotification(
                id: "assignment-\(assignment.id)", kind: .assignment, title: "تسليم قريب: \(assignment.title)",
                body: "باقي \(preferences.assignmentLeadHours) ساعة على موعد التسليم",
                threadID: assignment.courseCode.map(Self.thread(for:)) ?? "assignments", trigger: .at(fire), route: .inbox, relevance: 0.7, info: info)
            return quieted(planned, at: fire)
        }
    }

    /// One calm summary on Thursday evening (end of the Saudi week): how many classes, exams and
    /// deliverables are coming next week. A single, predictable, useful touchpoint brings students back
    /// without nagging (docs/ENGAGEMENT.md). Returns nil when there is nothing worth saying.
    public func weeklyRecap(schedule: SemesterSchedule?, exams: [Exam], assignments: [Assignment],
                            now: Date) -> PlannedNotification? {
        guard preferences.allows(.weeklyRecap), let fire = nextThursdayEvening(after: now),
              let weekStart = calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: fire)),
              let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart),
              let examHorizon = calendar.date(byAdding: .day, value: 14, to: weekStart) else { return nil }

        let lectures = schedule?.meetings.count ?? 0
        let upcomingExams = exams.filter { exam in
            guard let day = calendar.date(from: exam.date) else { return false }
            return day >= weekStart && day < examHorizon
        }.count
        let due = assignments.filter { item in
            guard item.state == .assigned, let date = item.dueDate else { return false }
            return date >= weekStart && date < weekEnd
        }.count
        guard lectures + upcomingExams + due > 0 else { return nil }

        var parts: [String] = []
        if lectures > 0 { parts.append("\(lectures) محاضرة") }
        if due > 0 { parts.append("\(due) تسليم") }
        if upcomingExams > 0 { parts.append("\(upcomingExams) اختبار خلال أسبوعين") }
        return PlannedNotification(
            id: "recap-weekly", kind: .weeklyRecap, title: "أسبوعك الجاي",
            body: parts.joined(separator: " · ") + ". خذ نظرة وجهّز نفسك.",
            threadID: "weekly-recap", trigger: .at(fire), urgency: .passive, playsSound: false,
            route: .today, relevance: 0.4)
    }

    /// Thursday 20:00 strictly after `now`.
    func nextThursdayEvening(after now: Date) -> Date? {
        calendar.nextDate(after: now, matching: DateComponents(hour: 20, minute: 0, weekday: Weekday.thursday.rawValue),
                          matchingPolicy: .nextTime)
    }

    // MARK: Immediate alerts

    /// Real differences found by a sync. Room and time changes are time-sensitive.
    public func changeAlerts(for changes: [SemesterChange], now: Date) -> [PlannedNotification] {
        changes.compactMap { change -> PlannedNotification? in
            let planned: PlannedNotification
            switch change {
            case .roomChanged(let course, let weekday, _, let to):
                planned = immediate("room-\(course.rawValue)-\(weekday.rawValue)-\(to ?? "")", .scheduleChange, course,
                                    title: "تغيّرت القاعة: \(course.rawValue)",
                                    body: "يوم \(weekday.arabicName) · القاعة الجديدة \(to ?? "—")",
                                    urgency: .timeSensitive, route: .schedule, relevance: 1)
            case .timeChanged(let course, let weekday, _, let toStart):
                planned = immediate("time-\(course.rawValue)-\(weekday.rawValue)-\(toStart.minutes)", .scheduleChange, course,
                                    title: "تغيّر الموعد: \(course.rawValue)",
                                    body: "يوم \(weekday.arabicName) · الموعد الجديد \(toStart.description)",
                                    urgency: .timeSensitive, route: .schedule, relevance: 1)
            case .sectionAdded(let section):
                planned = immediate("added-\(section.course.code.rawValue)", .scheduleChange, section.course.code,
                                    title: "انضاف مقرر لجدولك", body: section.course.title, route: .schedule)
            case .sectionRemoved(let section):
                planned = immediate("removed-\(section.course.code.rawValue)", .scheduleChange, section.course.code,
                                    title: "انحذف مقرر من جدولك", body: section.course.title, route: .schedule)
            case .gradePosted(let grade):
                planned = immediate("grade-\(grade.id)", .grade, grade.course.code,
                                    title: "نزلت درجة جديدة", body: grade.course.title, route: .grades, relevance: 0.9)
            case .gpaChanged(_, let to):
                guard let to else { return nil }
                planned = PlannedNotification(id: "gpa-\(Int(to * 100))", kind: .grade, title: "تحدّث معدلك",
                                              body: String(format: "المعدل التراكمي: %.2f", to), threadID: "grades",
                                              trigger: .immediately, route: .grades, relevance: 0.8)
            }
            guard preferences.allows(planned.kind) else { return nil }
            return quieted(planned, at: now)
        }
    }

    /// Important and urgent announcements, newest first, at most `limit` so a big inbox sync is not a flood.
    public func announcementAlerts(for announcements: [Announcement], now: Date, limit: Int = 5) -> [PlannedNotification] {
        guard preferences.allows(.announcement) else { return [] }
        return announcements
            .filter { $0.priority >= .important && !$0.isRead }
            .sorted { $0.receivedAt > $1.receivedAt }
            .prefix(limit)
            .map { item in
                var info = ["announcement": item.id]
                if let code = item.courseCode { info["course"] = code.rawValue }
                if let link = item.originalLink { info["link"] = link.absoluteString }
                let planned = PlannedNotification(
                    id: "ann-\(item.id)", kind: .announcement,
                    title: item.courseCode.map { "\($0.rawValue): \(item.title)" } ?? item.title,
                    body: item.summary ?? "", threadID: item.courseCode.map(Self.thread(for:)) ?? "announcements", trigger: .immediately,
                    urgency: item.priority == .urgent ? .timeSensitive : .active, playsSound: item.priority == .urgent,
                    route: .inbox, relevance: item.priority == .urgent ? 1 : 0.6, info: info)
                return quieted(planned, at: now)
            }
    }

    // MARK: Budget

    /// Keeps at most `limit` requests: weekly class reminders first (they cover the whole term),
    /// then dated reminders by soonest. Leaves a little room for immediate alerts.
    public static func budget(_ planned: [PlannedNotification], limit: Int = systemPendingLimit - 4) -> [PlannedNotification] {
        let weekly = planned.filter { if case .weekly = $0.trigger { true } else { false } }
        let dated = planned.compactMap { item -> (Date, PlannedNotification)? in
            if case .at(let date) = item.trigger { (date, item) } else { nil }
        }
        .sorted { $0.0 < $1.0 }
        .map(\.1)
        return Array((weekly + dated).prefix(limit))
    }

    // MARK: Helpers

    public static func thread(for course: CourseCode) -> String { "course-\(course.rawValue)" }

    /// Inside quiet hours, a non-essential alert keeps its place in Notification Center but makes no sound.
    func quieted(_ planned: PlannedNotification, at date: Date) -> PlannedNotification {
        guard !planned.kind.ignoresQuietHours, let quiet = preferences.quietHours else { return planned }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        guard quiet.contains(TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)) else { return planned }
        var copy = planned
        copy.urgency = .passive
        copy.playsSound = false
        return copy
    }

    private func immediate(_ id: String, _ kind: NotificationKind, _ course: CourseCode, title: String, body: String,
                           urgency: NotificationUrgency = .active, route: NotificationRoute,
                           relevance: Double = 0.7) -> PlannedNotification {
        PlannedNotification(id: id, kind: kind, title: title, body: body, threadID: Self.thread(for: course), trigger: .immediately, urgency: urgency,
                            route: route, relevance: relevance, info: ["course": course.rawValue])
    }
}
