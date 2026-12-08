import Foundation
import Testing
@testable import UnioDomain

@Suite("Schedule use cases")
struct ScheduleTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return calendar
    }()

    func meeting(_ code: String, _ day: Weekday, _ start: String, _ end: String, room: String = "A101") -> ClassMeeting {
        ClassMeeting(sessionID: code + "1", courseCode: CourseCode(code), weekday: day,
                     start: TimeOfDay(parsing: start)!, end: TimeOfDay(parsing: end)!, room: room, instructor: "Dr. X")
    }

    @Test func timeParsing() {
        #expect(TimeOfDay(parsing: "08.00")?.minutes == 480)
        #expect(TimeOfDay(parsing: "1:30 PM")?.minutes == 13 * 60 + 30)
        #expect(TimeOfDay(parsing: "12:15 AM")?.minutes == 15)
        #expect(TimeOfDay(parsing: "25.00") == nil)
    }

    @Test func courseCodeNormalisation() {
        #expect(CourseCode("engl 201.").rawValue == "ENGL201")
        #expect(CourseCode("PHYS102").subject == "PHYS")
        #expect(CourseCode("PHYS102").number == "102")
    }

    @Test func nextLectureFindsOngoingThenNext() throws {
        // 2026-12-08 is a Tuesday.
        let meetings = [meeting("ENGL201", .tuesday, "08.00", "09.15"), meeting("MATH101", .tuesday, "10.00", "11.15"),
                        meeting("PHYS102", .wednesday, "08.00", "09.15")]
        let finder = NextLectureFinder(calendar: calendar)
        let at0830 = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 8, minute: 30)))
        let ongoing = try #require(finder.next(in: meetings, after: at0830))
        #expect(ongoing.meeting.courseCode == CourseCode("ENGL201"))
        #expect(ongoing.isOngoing)

        let at1200 = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12)))
        let tomorrow = try #require(finder.next(in: meetings, after: at1200))
        #expect(tomorrow.meeting.courseCode == CourseCode("PHYS102"))
        #expect(!tomorrow.isOngoing)
    }

    @Test func clashDetection() {
        let meetings = [meeting("ENGL201", .sunday, "08.00", "09.15"), meeting("MATH101", .sunday, "09.00", "10.15"),
                        meeting("PHYS102", .sunday, "10.15", "11.30")]
        let clashes = ScheduleClashDetector.clashes(in: meetings)
        #expect(clashes.count == 1)
        #expect(clashes.first?.1.courseCode == CourseCode("MATH101"))
    }

    @Test func sectionNumberFromSessionID() {
        let section = CourseSection(sessionID: "ENGL201202610006",
                              course: Course(code: CourseCode("ENGL201"), title: "English", creditHours: 3), instructor: nil)
        #expect(section.sectionNumber == "6")
    }

    @Test func changeDetectionOnlyReportsRealDifferences() {
        let semester = Semester(id: 27, title: "First 2026")
        let section = CourseSection(sessionID: "ENGL2011", course: Course(code: CourseCode("ENGL201"), title: "E", creditHours: 3), instructor: nil)
        let old = SemesterSchedule(semester: semester, sections: [section], meetings: [meeting("ENGL201", .sunday, "08.00", "09.15", room: "A101")])
        let same = SemesterSchedule(semester: semester, sections: [section], meetings: [meeting("ENGL201", .sunday, "08.00", "09.15", room: "A101")])
        let moved = SemesterSchedule(semester: semester, sections: [section], meetings: [meeting("ENGL201", .sunday, "08.00", "09.15", room: "B202")])
        #expect(ChangeDetector.diff(old: old, new: same).isEmpty)
        #expect(ChangeDetector.diff(old: old, new: moved) == [.roomChanged(course: CourseCode("ENGL201"), weekday: .sunday, from: "A101", to: "B202")])
        #expect(ChangeDetector.diff(old: nil, new: moved).isEmpty)
    }

    @Test func attendancePercentage() {
        let entries = [AttendanceEntry(courseCode: CourseCode("X100"), date: DateComponents(year: 2026, month: 9, day: 1), status: .absent),
                       AttendanceEntry(courseCode: CourseCode("X100"), date: DateComponents(year: 2026, month: 9, day: 3), status: .late)]
        #expect(AttendanceCalculator.absencePercentage(entries: entries, meetingsPerWeek: 2, weeks: 15) == 5.0)
    }
}
