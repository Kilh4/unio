import Testing
import UnioDomain
import UnioPreviewSupport
@testable import FeatureGrades

@MainActor
struct GradesViewModelTests {
    @Test func projectionAndTarget() async {
        let model = GradesViewModel(transcript: MockTranscriptRepository(), schedule: MockScheduleRepository())
        await model.start()
        #expect(model.cumulativeGPA == 3.34)
        #expect(model.planned.count == 5)
        #expect(model.projectedSemesterGPA == 3.0) // all B
        model.planned.indices.forEach { model.planned[$0].letter = .aPlus }
        #expect(model.projectedSemesterGPA == 4.0)
        // (106.75 + 14*4) / 46 = 3.54
        #expect(model.projectedCumulativeGPA == 3.54)
        model.targetGPA = 3.4
        // (106.75 + 14p) / 46 >= 3.4  =>  p >= 3.55  =>  A
        #expect(model.requiredGradeForTarget == .a)
        #expect(!model.isNearWarning)
        #expect(model.semesters.first?.title == "2025 Second")
    }
}
