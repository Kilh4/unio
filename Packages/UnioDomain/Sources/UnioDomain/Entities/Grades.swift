import Foundation

/// Letter grades on Al-Asala's 4.00 scale (verified against the SIS GPA calculator, 2026-12).
public enum LetterGrade: String, CaseIterable, Sendable, Codable {
    case aPlus = "A+", a = "A", bPlus = "B+", b = "B", cPlus = "C+", c = "C", dPlus = "D+", d = "D", f = "F"
    /// Non-GPA marks (withdrawn, in progress, no-pass, denied, pass, incomplete).
    case w = "W", ip = "IP", np = "NP", dn = "DN", p = "P", i = "I"

    /// Quality points, or nil when the mark does not count towards GPA.
    public var points: Double? {
        switch self {
        case .aPlus: 4.0
        case .a: 3.75
        case .bPlus: 3.5
        case .b: 3.0
        case .cPlus: 2.5
        case .c: 2.0
        case .dPlus: 1.5
        case .d: 1.0
        case .f: 0.0
        case .w, .ip, .np, .dn, .p, .i: nil
        }
    }

    public static let gradable: [LetterGrade] = [.aPlus, .a, .bPlus, .b, .cPlus, .c, .dPlus, .d, .f]
}

public struct Grade: Hashable, Sendable, Codable, Identifiable {
    public let semesterTitle: String
    public let course: Course
    public let letter: LetterGrade?
    public var id: String { "\(semesterTitle)-\(course.code)" }

    public init(semesterTitle: String, course: Course, letter: LetterGrade?) {
        self.semesterTitle = semesterTitle
        self.course = course
        self.letter = letter
    }
}

/// GPA summary row for one semester as reported by SIS.
public struct GPARecord: Hashable, Sendable, Codable, Identifiable {
    public let semesterTitle: String
    /// Earned hours, quality hours, quality points, GPA.
    public let semester: Totals
    public let cumulative: Totals
    public var id: String { semesterTitle }

    public struct Totals: Hashable, Sendable, Codable {
        public let earnedHours: Double
        public let qualityHours: Double
        public let qualityPoints: Double
        public let gpa: Double

        public init(earnedHours: Double, qualityHours: Double, qualityPoints: Double, gpa: Double) {
            self.earnedHours = earnedHours
            self.qualityHours = qualityHours
            self.qualityPoints = qualityPoints
            self.gpa = gpa
        }
    }

    public init(semesterTitle: String, semester: Totals, cumulative: Totals) {
        self.semesterTitle = semesterTitle
        self.semester = semester
        self.cumulative = cumulative
    }
}

public struct Transcript: Hashable, Sendable, Codable {
    public let grades: [Grade]
    public let records: [GPARecord]
    public let academicStanding: String?

    public init(grades: [Grade], records: [GPARecord], academicStanding: String?) {
        self.grades = grades
        self.records = records
        self.academicStanding = academicStanding
    }

    public var cumulativeGPA: Double? { records.last?.cumulative.gpa }
    public var cumulativeQualityHours: Double { records.last?.cumulative.qualityHours ?? 0 }
    public var cumulativeQualityPoints: Double { records.last?.cumulative.qualityPoints ?? 0 }
}
