import Foundation
import Testing
@testable import UnioCore

struct CoreTests {
    @Test func fixedClockAdvances() {
        let clock = FixedDateProvider(Date(timeIntervalSince1970: 0))
        clock.advance(by: 60)
        #expect(clock.now.timeIntervalSince1970 == 60)
    }

    @Test func universityCalendarUsesRiyadh() {
        #expect(UniversityCalendar.gregorian.timeZone.identifier == "Asia/Riyadh")
    }

    @Test func phaseOneFlagsAreSISOnly() {
        #expect(FeatureFlags.phaseOne.googleIntegration == false)
        #expect(FeatureFlags.phaseOne.sharedCourseHub == false)
    }
}
