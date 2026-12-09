import Foundation
import Testing
@testable import UnioDomain

@Suite("Attendance streak")
struct AttendanceStreakTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return calendar
    }()

    // Classes on Sunday and Tuesday. 2026-12-06 is a Sunday.
    let meetings = [
        ClassMeeting(sessionID: "A1", courseCode: CourseCode("CS101"), weekday: .sunday, start: TimeOfDay(hour: 8, minute: 0),
                     end: TimeOfDay(hour: 9, minute: 0), room: nil, instructor: nil),
        ClassMeeting(sessionID: "B1", courseCode: CourseCode("MATH101"), weekday: .tuesday, start: TimeOfDay(hour: 10, minute: 0),
                     end: TimeOfDay(hour: 11, minute: 0), room: nil, instructor: nil),
    ]

    func day(_ d: Int) -> DateComponents { DateComponents(year: 2026, month: 12, day: d) }
    func date(_ d: Int, _ h: Int = 12) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))! }

    @Test func countsConsecutiveClassDays() {
        let entries = [
            AttendanceEntry(courseCode: CourseCode("CS101"), date: day(6), status: .present),
            AttendanceEntry(courseCode: CourseCode("MATH101"), date: day(8), status: .late),
            AttendanceEntry(courseCode: CourseCode("CS101"), date: day(13), status: .excused),
        ]
        // Wednesday 16th: classes on 6, 8, 13 and 15; 15 (Tuesday) is not logged, so the streak stops there.
        #expect(AttendanceStreak.days(entries: entries, meetings: meetings, today: date(16), calendar: calendar) == 0)
        // Monday 14th: 13, 8, 6 are all logged.
        #expect(AttendanceStreak.days(entries: entries, meetings: meetings, today: date(14), calendar: calendar) == 3)
    }

    @Test func unloggedTodayDoesNotBreakButAbsenceDoes() {
        let entries = [AttendanceEntry(courseCode: CourseCode("CS101"), date: day(6), status: .present)]
        // Tuesday 8th, MATH101 not logged yet today: streak is still Sunday's 1.
        #expect(AttendanceStreak.days(entries: entries, meetings: meetings, today: date(8), calendar: calendar) == 1)
        let absent = entries + [AttendanceEntry(courseCode: CourseCode("MATH101"), date: day(8), status: .absent)]
        #expect(AttendanceStreak.days(entries: absent, meetings: meetings, today: date(8), calendar: calendar) == 0)
    }
}
