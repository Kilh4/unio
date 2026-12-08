import Foundation
import Testing
import UnioCore
import UnioDomain
import UnioPreviewSupport
@testable import FeatureSchedule

@MainActor
struct ScheduleViewModelTests {
    func make(day: Int) -> ScheduleViewModel {
        let calendar = UniversityCalendar.gregorian
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 9))!
        return ScheduleViewModel(repository: MockScheduleRepository(), clock: FixedDateProvider(now), calendar: calendar)
    }

    @Test func selectsTodayOrSundayOnWeekend() {
        #expect(make(day: 8).selectedDay == .tuesday)
        #expect(make(day: 11).selectedDay == .sunday) // Friday -> Sunday
    }

    @Test func groupsMeetingsAndComputesGrid() async {
        let model = make(day: 6)
        await model.start()
        model.stop()
        #expect(model.meetings(on: .sunday).map(\.courseCode.rawValue) == ["ENGL201", "MATH202"])
        #expect(model.totalCreditHours == 14)
        #expect(model.clashes.isEmpty)
        #expect(model.gridHours == 8...19)
        #expect(model.visibleDays.count == 5)
    }
}
