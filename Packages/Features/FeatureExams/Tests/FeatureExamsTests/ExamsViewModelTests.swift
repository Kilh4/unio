import Foundation
import Testing
import UnioCore
import UnioDomain
import UnioPreviewSupport
@testable import FeatureExams

@MainActor
struct ExamsViewModelTests {
    @Test func groupsUpcomingAndFindsNext() async {
        let calendar = UniversityCalendar.gregorian
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 21))!
        let model = ExamsViewModel(exams: MockExamRepository(value: SampleData.exams(relativeTo: now, calendar: calendar)),
                                   schedule: MockScheduleRepository(), clock: FixedDateProvider(now), calendar: calendar)
        await model.start()
        model.stop()
        #expect(model.next?.courseCode == CourseCode("ENGL201"))
        #expect(model.upcoming.count == 3)
        #expect(model.rescheduledCount == 1)
        #expect(model.title(for: CourseCode("PHYS102")) == "Physics II")
        #expect(model.upcoming.allSatisfy { !model.hasConflict(on: $0) })
    }

    @Test func allDoneAfterLastExam() async {
        let calendar = UniversityCalendar.gregorian
        let base = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 9))!
        let later = base.addingTimeInterval(30 * 86400)
        let model = ExamsViewModel(exams: MockExamRepository(value: SampleData.exams(relativeTo: base, calendar: calendar)),
                                   schedule: MockScheduleRepository(), clock: FixedDateProvider(later), calendar: calendar)
        await model.start()
        model.stop()
        #expect(model.isAllDone)
        #expect(model.next == nil)
    }
}
