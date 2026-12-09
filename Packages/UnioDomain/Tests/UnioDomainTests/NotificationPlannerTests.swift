import Foundation
import Testing
@testable import UnioDomain

@Suite("Notification planner")
struct NotificationPlannerTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return calendar
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func schedule(_ meetings: [ClassMeeting]) -> SemesterSchedule {
        let section = CourseSection(sessionID: "CS1011", course: Course(code: CourseCode("CS101"), title: "Programming", creditHours: 3),
                                    instructor: nil)
        return SemesterSchedule(semester: Semester(id: 1, title: "Test"), sections: [section], meetings: meetings)
    }

    func meeting(_ day: Weekday, _ start: TimeOfDay, online: URL? = nil, isOnline: Bool = false) -> ClassMeeting {
        var meeting = ClassMeeting(sessionID: "CS1011", courseCode: CourseCode("CS101"), weekday: day, start: start,
                                   end: TimeOfDay(minutes: start.minutes + 75), room: "A101", instructor: nil)
        if isOnline { meeting.mode = .online(url: online) }
        return meeting
    }

    @Test func lectureReminderFiresLeadMinutesBeforeAndGroupsByCourse() {
        let planner = NotificationPlanner(preferences: .init(lectureLeadMinutes: 15), calendar: calendar)
        let planned = planner.lectureReminders(for: schedule([meeting(.monday, TimeOfDay(hour: 8, minute: 0))]))
        #expect(planned.count == 1)
        #expect(planned[0].trigger == .weekly(.monday, TimeOfDay(hour: 7, minute: 45)))
        #expect(planned[0].threadID == "course-CS101")
        #expect(planned[0].title == "Programming")
    }

    @Test func leadCrossingMidnightMovesToPreviousDay() {
        let planner = NotificationPlanner(preferences: .init(lectureLeadMinutes: 30), calendar: calendar)
        let planned = planner.lectureReminders(for: schedule([meeting(.sunday, TimeOfDay(hour: 0, minute: 10))]))
        #expect(planned.first?.trigger == .weekly(.saturday, TimeOfDay(hour: 23, minute: 40)))
    }

    @Test func onlineClassCarriesJoinLinkAndUsesItsOwnLead() {
        let url = URL(string: "https://meet.google.com/abc-defg-hij")!
        let planner = NotificationPlanner(preferences: .init(lectureLeadMinutes: 15, onlineLeadMinutes: 5), calendar: calendar)
        let planned = planner.lectureReminders(for: schedule([meeting(.tuesday, TimeOfDay(hour: 10, minute: 0), online: url, isOnline: true)]))
        #expect(planned.first?.kind == .onlineClass)
        #expect(planned.first?.info["join"] == url.absoluteString)
        #expect(planned.first?.trigger == .weekly(.tuesday, TimeOfDay(hour: 9, minute: 55)))
    }

    @Test func disabledKindProducesNothing() {
        var prefs = NotificationPreferences()
        prefs.enabled.remove(.lecture)
        let planner = NotificationPlanner(preferences: prefs, calendar: calendar)
        #expect(planner.lectureReminders(for: schedule([meeting(.monday, TimeOfDay(hour: 8, minute: 0))])).isEmpty)
    }

    @Test func examRemindersSkipThePast() {
        let planner = NotificationPlanner(preferences: .init(examLeadHours: [20, 2]), calendar: calendar)
        let exam = Exam(courseCode: CourseCode("CS101"), date: DateComponents(year: 2026, month: 12, day: 20),
                        start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 11, minute: 0), room: "H1", source: .manual)
        let early = planner.examReminders(for: [exam], now: date(2026, 12, 10))
        #expect(early.count == 2)
        #expect(early.map(\.trigger) == [.at(date(2026, 12, 19, 13)), .at(date(2026, 12, 20, 7))])
        #expect(early.last?.urgency == .timeSensitive)
        let late = planner.examReminders(for: [exam], now: date(2026, 12, 20, 6))
        #expect(late.count == 1)
    }

    @Test func assignmentReminderOnlyForOpenWork() {
        let planner = NotificationPlanner(preferences: .init(assignmentLeadHours: 24), calendar: calendar)
        let due = date(2026, 12, 15, 23, 59)
        let open = Assignment(id: "a1", courseCode: CourseCode("CS101"), title: "HW1", dueDate: due, state: .assigned, link: nil)
        let done = Assignment(id: "a2", courseCode: CourseCode("CS101"), title: "HW2", dueDate: due, state: .turnedIn, link: nil)
        let planned = planner.assignmentReminders(for: [open, done], now: date(2026, 12, 10))
        #expect(planned.map(\.id) == ["assignment-a1"])
        #expect(planned.first?.trigger == .at(date(2026, 12, 14, 23, 59)))
    }

    @Test func quietHoursWrapPastMidnight() {
        let quiet = QuietHours.night
        #expect(quiet.contains(TimeOfDay(hour: 23, minute: 30)))
        #expect(quiet.contains(TimeOfDay(hour: 3, minute: 0)))
        #expect(!quiet.contains(TimeOfDay(hour: 7, minute: 0)))
        #expect(!quiet.contains(TimeOfDay(hour: 12, minute: 0)))
    }

    @Test func quietHoursSilenceNonEssentialAlerts() {
        let planner = NotificationPlanner(preferences: .init(), calendar: calendar)
        let section = CourseSection(sessionID: "CS1011", course: Course(code: CourseCode("CS101"), title: "P", creditHours: 3), instructor: nil)
        let grade = Grade(semesterTitle: "T", course: section.course, letter: nil)
        let night = date(2026, 12, 10, 2)
        let planned = planner.changeAlerts(for: [.gradePosted(grade),
                                                 .roomChanged(course: CourseCode("CS101"), weekday: .monday, from: "A", to: "B")],
                                           now: night)
        #expect(planned.count == 2)
        #expect(planned[0].urgency == .passive && !planned[0].playsSound)
        // Nothing is dropped at night: a room change still lands in Notification Center, just silently.
        #expect(planned[1].kind == .scheduleChange && planned[1].urgency == .passive)
    }

    @Test func announcementsAreCappedAndOnlyImportantUnread() {
        let planner = NotificationPlanner(preferences: .init(quietHours: nil), calendar: calendar)
        let items = (0..<8).map { index in
            Announcement(id: "\(index)", source: .email, sender: nil, title: "T\(index)", body: "",
                         receivedAt: date(2026, 12, 1, index), priority: index == 0 ? .normal : .important)
        }
        let planned = planner.announcementAlerts(for: items, now: date(2026, 12, 9, 12))
        #expect(planned.count == 5)
        #expect(planned.first?.id == "ann-7")
        #expect(!planned.contains { $0.id == "ann-0" })
    }

    @Test func budgetKeepsWeeklyThenSoonest() {
        let weekly = (0..<3).map { PlannedNotification(id: "w\($0)", kind: .lecture, title: "", body: "", threadID: "t",
                                                        trigger: .weekly(.monday, TimeOfDay(minutes: $0)), route: .schedule) }
        let dated = (0..<10).reversed().map { PlannedNotification(id: "d\($0)", kind: .exam, title: "", body: "", threadID: "t",
                                                                   trigger: .at(date(2026, 12, 10 + $0)), route: .exams) }
        let kept = NotificationPlanner.budget(weekly + dated, limit: 6)
        #expect(kept.map(\.id) == ["w0", "w1", "w2", "d0", "d1", "d2"])
    }

    @Test func weeklyRecapFiresThursdayEveningAndCountsNextWeek() {
        let planner = NotificationPlanner(preferences: .init(), calendar: calendar)
        // Wednesday 9 Dec 2026, noon.
        let now = date(2026, 12, 9, 12)
        let exam = Exam(courseCode: CourseCode("CS101"), date: DateComponents(year: 2026, month: 12, day: 20),
                        start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 11, minute: 0), source: .manual)
        let due = Assignment(id: "a", courseCode: nil, title: "HW", dueDate: date(2026, 12, 15, 23), state: .assigned, link: nil)
        let recap = planner.weeklyRecap(schedule: schedule([meeting(.monday, TimeOfDay(hour: 8, minute: 0))]),
                                        exams: [exam], assignments: [due], now: now)
        #expect(recap?.trigger == .at(date(2026, 12, 10, 20)))
        #expect(recap?.body.contains("1 محاضرة") == true)
        #expect(recap?.body.contains("1 تسليم") == true)
        #expect(recap?.body.contains("1 اختبار") == true)
        #expect(recap?.urgency == .passive)
    }

    @Test func weeklyRecapSkipsEmptyWeeksAndRespectsSwitch() {
        let planner = NotificationPlanner(preferences: .init(), calendar: calendar)
        #expect(planner.weeklyRecap(schedule: nil, exams: [], assignments: [], now: date(2026, 12, 9)) == nil)
        var prefs = NotificationPreferences()
        prefs.enabled.remove(.weeklyRecap)
        let off = NotificationPlanner(preferences: prefs, calendar: calendar)
        #expect(off.weeklyRecap(schedule: schedule([meeting(.monday, TimeOfDay(hour: 8, minute: 0))]), exams: [], assignments: [],
                                now: date(2026, 12, 9)) == nil)
    }
}
