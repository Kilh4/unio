import Foundation

/// GPA maths on the 4.00 scale. Pure and deterministic.
public enum GPACalculator {
    public struct Item: Hashable, Sendable {
        public let creditHours: Int
        public let letter: LetterGrade
        public init(creditHours: Int, letter: LetterGrade) {
            self.creditHours = creditHours
            self.letter = letter
        }
    }

    /// Semester GPA for the given items. Non-GPA marks are ignored. Returns nil when no gradable hours.
    public static func gpa(of items: [Item]) -> Double? {
        let gradable = items.compactMap { item in item.letter.points.map { (Double(item.creditHours), $0) } }
        let hours = gradable.reduce(0) { $0 + $1.0 }
        guard hours > 0 else { return nil }
        return round2(gradable.reduce(0) { $0 + $1.0 * $1.1 } / hours)
    }

    /// Projected cumulative GPA if `items` were added to the existing quality hours/points.
    public static func projectedCumulative(currentQualityHours: Double, currentQualityPoints: Double,
                                           adding items: [Item]) -> Double? {
        let gradable = items.compactMap { item in item.letter.points.map { (Double(item.creditHours), $0) } }
        let hours = currentQualityHours + gradable.reduce(0) { $0 + $1.0 }
        guard hours > 0 else { return nil }
        let points = currentQualityPoints + gradable.reduce(0) { $0 + $1.0 * $1.1 }
        return round2(points / hours)
    }

    /// Minimum uniform grade needed across `items` hours to reach `target` cumulative GPA, if any.
    public static func requiredUniformGrade(currentQualityHours: Double, currentQualityPoints: Double,
                                            plannedHours: Int, target: Double) -> LetterGrade? {
        LetterGrade.gradable.reversed().first { letter in
            let projected = projectedCumulative(
                currentQualityHours: currentQualityHours, currentQualityPoints: currentQualityPoints,
                adding: [Item(creditHours: plannedHours, letter: letter)])
            return (projected ?? 0) >= target
        }
    }

    static func round2(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}
