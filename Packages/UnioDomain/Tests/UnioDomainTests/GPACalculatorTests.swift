import Testing
@testable import UnioDomain

@Suite("GPA calculator (4.00 scale)")
struct GPACalculatorTests {
    @Test func scaleMatchesSIS() {
        // Values verified against /sis/studentsajx/gpacalculator.
        #expect(GPACalculator.gpa(of: [.init(creditHours: 3, letter: .aPlus)]) == 4.0)
        #expect(GPACalculator.gpa(of: [.init(creditHours: 3, letter: .a)]) == 3.75)
        #expect(LetterGrade.bPlus.points == 3.5)
        #expect(LetterGrade.f.points == 0)
    }

    @Test func weightedAverageIgnoresNonGPAMarks() {
        let items: [GPACalculator.Item] = [
            .init(creditHours: 3, letter: .a), .init(creditHours: 4, letter: .b),
            .init(creditHours: 2, letter: .w), .init(creditHours: 1, letter: .np),
        ]
        // (3*3.75 + 4*3) / 7 = 3.32
        #expect(GPACalculator.gpa(of: items) == 3.32)
        #expect(GPACalculator.gpa(of: [.init(creditHours: 3, letter: .ip)]) == nil)
    }

    @Test func projectedCumulative() {
        let gpa = GPACalculator.projectedCumulative(currentQualityHours: 60, currentQualityPoints: 180,
                                                    adding: [.init(creditHours: 15, letter: .aPlus)])
        #expect(gpa == 3.2) // (180 + 60) / 75
    }

    @Test func requiredUniformGrade() {
        let letter = GPACalculator.requiredUniformGrade(currentQualityHours: 60, currentQualityPoints: 150,
                                                        plannedHours: 15, target: 2.75)
        // (150 + 15p) / 75 >= 2.75  =>  p >= 3.75  =>  A
        #expect(letter == .a)
    }
}
