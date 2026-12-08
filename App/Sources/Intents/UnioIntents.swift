import AppIntents
import Foundation
import UnioCore
import UnioDomain
import UnioPersistence

// Siri & Shortcuts. Everything is answered from the local database: no network, nothing leaves the phone.

enum IntentData {
    @MainActor static func container() throws -> AppContainer { try AppContainer.shared() }

    static func time(_ t: TimeOfDay) -> String { t.description }
}

struct NextLectureIntent: AppIntent {
    static let title: LocalizedStringResource = "المحاضرة الجاية"
    static let description = IntentDescription("وش محاضرتك الجاية ومتى وفين.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = try IntentData.container()
        guard let schedule = await c.scheduleRepository.schedule().value,
              let next = NextLectureFinder(calendar: c.calendar).next(in: schedule.meetings, after: c.clock.now) else {
            return .result(dialog: "ما لقيت محاضرات جاية في جدولك.")
        }
        let m = next.meeting
        let title = schedule.section(for: m.courseCode)?.course.title ?? m.courseCode.rawValue
        let place: String = if case .online = m.mode { "أونلاين" } else { "في \(m.room ?? "القاعة")" }
        if next.isOngoing {
            return .result(dialog: "\(title) شغالة الحين \(place)، تخلص الساعة \(IntentData.time(m.end)).")
        }
        let day = c.calendar.isDateInToday(next.startDate) ? "اليوم" : c.calendar.isDateInTomorrow(next.startDate) ? "بكرة" : m.weekday.arabicName
        return .result(dialog: "\(title) \(day) الساعة \(IntentData.time(m.start)) \(place).")
    }
}

struct TodayScheduleIntent: AppIntent {
    static let title: LocalizedStringResource = "جدول اليوم"
    static let description = IntentDescription("محاضرات اليوم بالترتيب.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = try IntentData.container()
        let meetings = await NextLectureFinder(calendar: c.calendar)
            .meetings(on: c.clock.now, from: c.scheduleRepository.schedule().value?.meetings ?? [])
        guard !meetings.isEmpty else { return .result(dialog: "ما عندك محاضرات اليوم. استانس!") }
        let list = meetings.map { "\($0.courseCode.rawValue) \(IntentData.time($0.start))" }.joined(separator: "، ")
        return .result(dialog: "عندك \(meetings.count) محاضرات: \(list).")
    }
}

struct GPAIntent: AppIntent {
    static let title: LocalizedStringResource = "معدلي"
    static let description = IntentDescription("المعدل التراكمي من كشف الدرجات.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = try IntentData.container()
        guard let gpa = await c.transcriptRepository.transcript().value?.cumulativeGPA else {
            return .result(dialog: "ما عندي كشف درجات محفوظ للحين.")
        }
        return .result(dialog: "معدلك التراكمي \(String(format: "%.2f", gpa)) من 4.")
    }
}

struct NextExamIntent: AppIntent {
    static let title: LocalizedStringResource = "الاختبار الجاي"
    static let description = IntentDescription("أقرب اختبار في جدول اختباراتك.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = try IntentData.container()
        let today = c.calendar.startOfDay(for: c.clock.now)
        let upcoming = await c.examRepository.exams()
            .compactMap { exam in c.calendar.date(from: exam.date).map { (exam, $0) } }
            .filter { $0.1 >= today }
            .sorted { $0.1 < $1.1 }
        guard let first = upcoming.first else { return .result(dialog: "ما فيه اختبارات جاية محفوظة.") }
        let (exam, date) = first
        let days = c.calendar.dateComponents([.day], from: today, to: date).day ?? 0
        let when = days == 0 ? "اليوم" : days == 1 ? "بكرة" : "بعد \(days) يوم"
        return .result(dialog: "اختبار \(exam.courseCode.rawValue) \(when) الساعة \(IntentData.time(exam.start))\(exam.room.map { " في \($0)" } ?? "").")
    }
}

struct AmountDueIntent: AppIntent {
    static let title: LocalizedStringResource = "المبلغ المستحق"
    static let description = IntentDescription("رصيدك في كشف الحساب المالي.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = try IntentData.container()
        guard let summary = await c.financeRepository.finance().value else {
            return .result(dialog: "ما عندي كشف حساب محفوظ للحين.")
        }
        if summary.amountDue > 0 { return .result(dialog: "عليك \(summary.amountDue.formatted()) ريال.") }
        if summary.creditBalance > 0 { return .result(dialog: "لك رصيد \(summary.creditBalance.formatted()) ريال.") }
        return .result(dialog: "حسابك مسدّد.")
    }
}

// MARK: - Course entity + absence logging

struct CourseEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "مقرر"
    static let defaultQuery = CourseQuery()
    let id: String
    let title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)", subtitle: "\(id)") }
}

struct CourseQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [CourseEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [CourseEntity] {
        let c = try IntentData.container()
        return (await c.scheduleRepository.schedule().value?.sections ?? [])
            .map { CourseEntity(id: $0.course.code.rawValue, title: $0.course.title) }
    }
}

struct LogAbsenceIntent: AppIntent {
    static let title: LocalizedStringResource = "سجّل غياب"
    static let description = IntentDescription("يسجل غياب اليوم في مقرر ويحسب نسبتك.")

    @Parameter(title: "المقرر") var course: CourseEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = try IntentData.container()
        let code = CourseCode(course.id)
        let today = c.calendar.dateComponents([.year, .month, .day], from: c.clock.now)
        try await c.attendanceRepository.log(AttendanceEntry(courseCode: code, date: today, status: .absent))
        let perWeek = max(1, await c.scheduleRepository.schedule().value?.meetings.filter { $0.courseCode == code }.count ?? 1)
        let percent = AttendanceCalculator.absencePercentage(entries: await c.attendanceRepository.entries(for: code), meetingsPerWeek: perWeek)
        let warning = percent >= 25 ? " تنبيه: وصلت حد الحرمان!" : percent >= 15 ? " انتبه، قربت من الحرمان." : ""
        return .result(dialog: "سجلت غياب في \(course.title). نسبتك الحين \(String(format: "%.0f", percent))%.\(warning)")
    }
}

// MARK: - Shortcuts (phrases must contain the app name)

struct UnioShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextLectureIntent(), phrases: [
            "وش محاضرتي الجاية في \(.applicationName)", "What's my next class in \(.applicationName)",
        ], shortTitle: "المحاضرة الجاية", systemImageName: "clock.fill")
        AppShortcut(intent: TodayScheduleIntent(), phrases: [
            "جدولي اليوم في \(.applicationName)", "Today's schedule in \(.applicationName)",
        ], shortTitle: "جدول اليوم", systemImageName: "calendar")
        AppShortcut(intent: NextExamIntent(), phrases: [
            "متى اختباري الجاي في \(.applicationName)", "Next exam in \(.applicationName)",
        ], shortTitle: "الاختبار الجاي", systemImageName: "pencil.and.list.clipboard")
        AppShortcut(intent: GPAIntent(), phrases: [
            "كم معدلي في \(.applicationName)", "My GPA in \(.applicationName)",
        ], shortTitle: "معدلي", systemImageName: "chart.bar.fill")
        AppShortcut(intent: LogAbsenceIntent(), phrases: [
            "سجل غياب في \(.applicationName)", "Log an absence in \(.applicationName)",
        ], shortTitle: "سجّل غياب", systemImageName: "person.fill.xmark")
        AppShortcut(intent: AmountDueIntent(), phrases: [
            "كم علي رسوم في \(.applicationName)", "Amount due in \(.applicationName)",
        ], shortTitle: "المبلغ المستحق", systemImageName: "creditcard.fill")
    }
}
