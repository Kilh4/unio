import Foundation
import UnioDomain

/// Applies the university rule: a student with **3 exams on the same day** or **2 exams at the same time**
/// takes the affected course at the alternative slot published in the conflict schedule.
public enum ExamConflictEngine {
    public static func detect(_ exams: [Exam]) -> [ExamConflict] {
        var conflicts: [ExamConflict] = []
        let byDay = Dictionary(grouping: exams) { "\($0.date.year ?? 0)-\($0.date.month ?? 0)-\($0.date.day ?? 0)" }
        for dayExams in byDay.values {
            let sorted = dayExams.sorted { $0.start < $1.start }
            if sorted.count >= 3 { conflicts.append(ExamConflict(reason: .threeOnSameDay, exams: sorted)) }
            var seen = Set<String>()
            for (index, lhs) in sorted.enumerated() {
                let overlapping = sorted[(index + 1)...].filter { lhs.overlaps($0) }
                guard !overlapping.isEmpty, !seen.contains(lhs.id) else { continue }
                let group = [lhs] + overlapping
                group.forEach { seen.insert($0.id) }
                conflicts.append(ExamConflict(reason: .sameTime, exams: group))
            }
        }
        return conflicts.sorted { ($0.exams.first?.id ?? "") < ($1.exams.first?.id ?? "") }
    }

    public struct Resolution: Sendable, Equatable {
        public let exams: [Exam]
        public let rescheduled: [CourseCode]
        /// Conflicts with no matching entry in the conflict schedule: shown to the student, never guessed.
        public let unresolved: [ExamConflict]
    }

    /// Replaces only courses that are actually in conflict **and** listed in the conflict schedule.
    public static func resolve(exams: [Exam], alternatives: [Exam]) -> Resolution {
        var result = exams
        var rescheduled: [CourseCode] = []
        var unresolved: [ExamConflict] = []
        for conflict in detect(exams) {
            let involved = Set(conflict.exams.map(\.courseCode))
            let matching = alternatives.filter { alt in
                involved.contains(alt.courseCode) && (alt.section == nil || conflict.exams.contains { $0.courseCode == alt.courseCode && ($0.section == nil || $0.section == alt.section) })
            }
            guard !matching.isEmpty else { unresolved.append(conflict); continue }
            for alternative in matching {
                guard let index = result.firstIndex(where: { $0.courseCode == alternative.courseCode && !$0.isRescheduled }) else { continue }
                result[index] = result[index].rescheduled(to: alternative)
                rescheduled.append(alternative.courseCode)
            }
        }
        // Re-check: the alternative slot itself must not create a new clash.
        let remaining = detect(result).filter { conflict in conflict.exams.contains { $0.isRescheduled } }
        return Resolution(exams: result.sorted(by: Self.chronological), rescheduled: rescheduled, unresolved: unresolved + remaining)
    }

    static func chronological(_ lhs: Exam, _ rhs: Exam) -> Bool {
        let l = (lhs.date.year ?? 0, lhs.date.month ?? 0, lhs.date.day ?? 0, lhs.start.minutes)
        let r = (rhs.date.year ?? 0, rhs.date.month ?? 0, rhs.date.day ?? 0, rhs.start.minutes)
        return l < r
    }
}
