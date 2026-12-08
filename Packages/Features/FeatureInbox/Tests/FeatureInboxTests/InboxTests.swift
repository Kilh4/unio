import Foundation
import Testing
@testable import FeatureInbox
import UnioCore
import UnioDomain
import UnioPreviewSupport

@MainActor
@Suite struct InboxTests {
    @Test func filtersAndMarksRead() async {
        let now = Date(timeIntervalSince1970: 1_796_900_000)
        let model = InboxViewModel(announcements: MockAnnouncementRepository(items: SampleData.announcements(relativeTo: now)),
                                   assignments: MockAssignmentRepository(value: SampleData.assignments(relativeTo: now)),
                                   clock: FixedDateProvider(now), isGoogleConnected: true)
        await model.start()
        #expect(model.unreadCount == 2)
        model.filter = .urgent
        #expect(model.visible.map(\.id) == ["s1"])
        model.filter = .course
        model.selectedCourse = CourseCode("PHYS102")
        #expect(model.visible.map(\.id) == ["s2"])
        await model.markAllRead()
        #expect(model.unreadCount == 0)
        #expect(model.pendingAssignments.map(\.id) == ["w1"])
        #expect(model.isOverdue(model.pendingAssignments[0]) == false)
    }
}
