import Foundation
import Testing
import UnioDomain
@testable import UnioPreviewSupport

struct SampleDataTests {
    @Test func sampleScheduleIsConsistent() {
        #expect(SampleData.schedule.totalCreditHours == 14)
        #expect(ScheduleClashDetector.clashes(in: SampleData.meetings).isEmpty)
    }
}
