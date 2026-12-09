import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class CoursesViewModel {
    public struct Item: Identifiable, Sendable, Equatable {
        public let section: CourseSection
        public let meetings: [ClassMeeting]
        public var absencePercent: Double
        public var id: String { section.id }
        public var isOnline: Bool { meetings.contains { if case .online = $0.mode { true } else { false } } }
    }

    public private(set) var items: [Item] = []
    /// Consecutive class days attended (see `AttendanceStreak`).
    public private(set) var streak = 0
    /// Al-Asala denial threshold (DN) is commonly 25%; we warn from 15%.
    public let warnAt: Double = 15
    public let denialAt: Double = 25

    private let schedule: any ScheduleRepository
    private let attendance: any AttendanceRepository
    private let clock: any DateProvider
    private let calendar: Calendar

    public init(schedule: any ScheduleRepository, attendance: any AttendanceRepository, clock: any DateProvider, calendar: Calendar) {
        self.schedule = schedule
        self.attendance = attendance
        self.clock = clock
        self.calendar = calendar
    }

    public func start() async {
        guard let value = await schedule.schedule().value else { return }
        var result: [Item] = []
        var allEntries: [AttendanceEntry] = []
        for section in value.sections {
            let meetings = value.meetings.filter { $0.courseCode == section.course.code }
            let entries = await attendance.entries(for: section.course.code)
            allEntries += entries
            result.append(Item(section: section, meetings: meetings,
                               absencePercent: AttendanceCalculator.absencePercentage(entries: entries, meetingsPerWeek: max(meetings.count, 1))))
        }
        items = result
        streak = AttendanceStreak.days(entries: allEntries, meetings: value.meetings, today: clock.now, calendar: calendar)
    }

    /// One-tap logging from the course page or a notification action.
    public func log(_ status: AttendanceEntry.Status, for code: CourseCode) async {
        let today = calendar.dateComponents([.year, .month, .day], from: clock.now)
        try? await attendance.log(AttendanceEntry(courseCode: code, date: today, status: status))
        await start()
    }
}
