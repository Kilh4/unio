import Foundation
import Testing
import UnioCore
import UnioDomain
import UnioPreviewSupport
@testable import FeatureToday

@MainActor
struct TodayViewModelTests {
    func model(day: Int, hour: Int, minute: Int = 0) -> TodayViewModel {
        let calendar = UniversityCalendar.gregorian
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        return TodayViewModel(dependencies: .init(
            schedule: MockScheduleRepository(), transcript: MockTranscriptRepository(), student: MockStudentRepository(),
            exams: MockExamRepository(value: SampleData.exams(relativeTo: now, calendar: calendar)), sync: MockSyncService(),
            clock: FixedDateProvider(now), calendar: calendar))
    }

    @Test func sundayMorningShowsFirstLectureAndStats() async {
        let model = model(day: 6, hour: 7) // 2026-12-06 is a Sunday
        await model.start()
        model.stop()
        #expect(model.greeting == .morning)
        #expect(model.firstName == "فيصل")
        #expect(model.nextLecture?.meeting.courseCode == CourseCode("ENGL201"))
        #expect(model.nextLecture?.isOngoing == false)
        #expect(model.todaysMeetings.count == 2)
        #expect(model.cumulativeGPA == 3.34)
        #expect(model.creditHours == 14)
        #expect(model.daysToNextExam == 3)
        #expect(model.title(for: CourseCode("MATH202")) == "Calculus III")
    }

    @Test func mondayAfternoonNextIsOnline() async {
        let model = model(day: 7, hour: 13)
        await model.start()
        model.stop()
        #expect(model.greeting == .evening)
        guard case .online(let url) = model.nextLecture?.meeting.mode else {
            Issue.record("expected online meeting"); return
        }
        #expect(url?.host == "meet.google.com")
    }

    @Test func errorCopyIsActionable() {
        #expect(TodayViewModel.message(for: .sessionExpired).contains("Face ID"))
    }
}
