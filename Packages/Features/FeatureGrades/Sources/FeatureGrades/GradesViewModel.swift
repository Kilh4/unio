import Foundation
import Observation
import UnioDomain

@MainActor
@Observable
public final class GradesViewModel {
    public struct PlannedCourse: Identifiable, Sendable, Equatable {
        public let code: CourseCode
        public let title: String
        public let creditHours: Int
        public var letter: LetterGrade
        public var id: CourseCode { code }
    }

    public private(set) var transcript: Transcript?
    public var planned: [PlannedCourse] = []
    public var targetGPA: Double = 3.0
    /// Academic warning threshold on the 4.00 scale.
    public let warningThreshold: Double = 2.0

    private let transcriptRepository: any TranscriptRepository
    private let scheduleRepository: any ScheduleRepository

    public init(transcript: any TranscriptRepository, schedule: any ScheduleRepository) {
        self.transcriptRepository = transcript
        self.scheduleRepository = schedule
    }

    public func start() async {
        transcript = await transcriptRepository.transcript().value
        if planned.isEmpty, let schedule = await scheduleRepository.schedule().value {
            planned = schedule.sections.map {
                PlannedCourse(code: $0.course.code, title: $0.course.title, creditHours: $0.course.creditHours, letter: .b)
            }
        }
    }

    public var cumulativeGPA: Double? { transcript?.cumulativeGPA }
    public var history: [GPARecord] { transcript?.records.filter { $0.semester.qualityHours > 0 } ?? [] }

    public var semesters: [(title: String, grades: [Grade])] {
        let grouped = Dictionary(grouping: transcript?.grades ?? [], by: \.semesterTitle)
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0]!) }
    }

    public var latestGrade: Grade? { transcript?.grades.last { $0.letter?.points != nil } }

    public var projectedSemesterGPA: Double? {
        GPACalculator.gpa(of: planned.map { .init(creditHours: $0.creditHours, letter: $0.letter) })
    }

    public var projectedCumulativeGPA: Double? {
        GPACalculator.projectedCumulative(currentQualityHours: transcript?.cumulativeQualityHours ?? 0,
                                          currentQualityPoints: transcript?.cumulativeQualityPoints ?? 0,
                                          adding: planned.map { .init(creditHours: $0.creditHours, letter: $0.letter) })
    }

    /// Lowest uniform grade across this semester's courses that reaches `targetGPA`.
    public var requiredGradeForTarget: LetterGrade? {
        GPACalculator.requiredUniformGrade(currentQualityHours: transcript?.cumulativeQualityHours ?? 0,
                                           currentQualityPoints: transcript?.cumulativeQualityPoints ?? 0,
                                           plannedHours: planned.reduce(0) { $0 + $1.creditHours }, target: targetGPA)
    }

    /// Gentle nudge when the cumulative GPA is within 0.25 of the warning threshold.
    public var isNearWarning: Bool {
        guard let gpa = cumulativeGPA else { return false }
        return gpa < warningThreshold + 0.25
    }

    public func setLetter(_ letter: LetterGrade, for code: CourseCode) {
        guard let index = planned.firstIndex(where: { $0.code == code }) else { return }
        planned[index].letter = letter
    }
}
