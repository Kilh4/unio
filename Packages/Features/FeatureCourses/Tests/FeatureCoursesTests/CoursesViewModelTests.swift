import Foundation
import Testing
import UnioCore
import UnioDomain
import UnioPreviewSupport
@testable import FeatureCourses

@MainActor
struct CoursesViewModelTests {
    @Test func attendanceLoggingUpdatesPercentage() async {
        let model = CoursesViewModel(schedule: MockScheduleRepository(), attendance: MockAttendanceRepository(),
                                     clock: FixedDateProvider(Date(timeIntervalSince1970: 1_796_000_000)), calendar: UniversityCalendar.gregorian)
        await model.start()
        #expect(model.items.count == 5)
        #expect(model.items.first { $0.section.course.code == CourseCode("PHYS102") }?.isOnline == true)
        await model.log(.absent, for: CourseCode("ENGL201"))
        let english = model.items.first { $0.section.course.code == CourseCode("ENGL201") }
        #expect(english?.absencePercent == 3.3) // 1 of 2/week * 15 weeks
        #expect(model.streak == 0) // an absence ends the streak
    }
}
