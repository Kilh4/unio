import Foundation
import Testing
import UnioDomain
@testable import UnioPDF

@Suite("Exam schedule + conflict rule")
struct ExamTests {
    func exam(_ code: String, day: Int, _ start: Int, _ end: Int, source: Exam.Source = .finalSchedulePDF) -> Exam {
        Exam(courseCode: CourseCode(code), date: DateComponents(year: 2026, month: 12, day: day),
             start: TimeOfDay(hour: start, minute: 0), end: TimeOfDay(hour: end, minute: 0), source: source)
    }

    @Test func detectsThreeOnSameDay() {
        let exams = [exam("ENGL201", day: 20, 8, 10), exam("MATH202", day: 20, 11, 13), exam("PHYS102", day: 20, 14, 16),
                     exam("EE210", day: 21, 8, 10)]
        let conflicts = ExamConflictEngine.detect(exams)
        #expect(conflicts.count == 1)
        #expect(conflicts.first?.reason == .threeOnSameDay)
    }

    @Test func detectsSameTime() {
        let conflicts = ExamConflictEngine.detect([exam("ENGL201", day: 20, 8, 10), exam("MATH202", day: 20, 9, 11)])
        #expect(conflicts.map(\.reason) == [.sameTime])
    }

    @Test func noConflictForTwoSeparateExamsSameDay() {
        #expect(ExamConflictEngine.detect([exam("ENGL201", day: 20, 8, 10), exam("MATH202", day: 20, 11, 13)]).isEmpty)
    }

    @Test func appliesAlternativeOnlyForConflictedCourses() {
        let exams = [exam("ENGL201", day: 20, 8, 10), exam("MATH202", day: 20, 11, 13), exam("PHYS102", day: 20, 14, 16),
                     exam("EE210", day: 22, 8, 10)]
        let alternatives = [exam("PHYS102", day: 23, 11, 13, source: .conflictSchedulePDF),
                            exam("EE210", day: 24, 8, 10, source: .conflictSchedulePDF)] // EE210 is not in conflict
        let resolution = ExamConflictEngine.resolve(exams: exams, alternatives: alternatives)
        #expect(resolution.rescheduled == [CourseCode("PHYS102")])
        #expect(resolution.unresolved.isEmpty)
        let physics = resolution.exams.first { $0.courseCode == CourseCode("PHYS102") }
        #expect(physics?.date.day == 23)
        #expect(physics?.isRescheduled == true)
        #expect(resolution.exams.first { $0.courseCode == CourseCode("EE210") }?.date.day == 22)
    }

    @Test func conflictWithoutAlternativeIsReportedNotGuessed() {
        let exams = [exam("ENGL201", day: 20, 8, 10), exam("MATH202", day: 20, 9, 11)]
        let resolution = ExamConflictEngine.resolve(exams: exams, alternatives: [])
        #expect(resolution.rescheduled.isEmpty)
        #expect(resolution.unresolved.count == 1)
    }

    @Test func parsesTextLayerAndFiltersToMyCourses() {
        let text = """
        Final Examination Schedule - First Semester 2026
        Course Code | Course Title | Date | Time | Hall
        ENGL 201 Academic Writing Sunday 20/12/2026 08:00 - 10:00 Hall 101
        MATH202 Calculus III الأحد ٢٠/١٢/٢٠٢٦ 11:00 - 1:00 Hall B204
        CHEM101 General Chemistry 21/12/2026 08:00 - 10:00 Hall 105
        PHYS102 Physics II 2026-12-22 1:00 PM - 3:00 PM Room 210
        """
        let parsed = ExamScheduleTextParser(source: .finalSchedulePDF)
            .parse(text: text, registered: [CourseCode("ENGL201"), CourseCode("MATH202"), CourseCode("PHYS102")])
        #expect(parsed.value.map(\.courseCode.rawValue) == ["ENGL201", "MATH202", "PHYS102"])
        let math = parsed.value[1]
        #expect(math.date.day == 20)
        #expect(math.start == TimeOfDay(hour: 11, minute: 0))
        #expect(math.end == TimeOfDay(hour: 13, minute: 0))
        #expect(math.room == "B204")
        #expect(parsed.value[2].start == TimeOfDay(hour: 13, minute: 0))
        #expect(parsed.value[0].room == "101")
    }
}
