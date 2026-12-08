import Foundation

/// A course code such as `ENGL201` or `PHYS102`. Normalised to upper case without spaces or trailing dots.
public struct CourseCode: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public let rawValue: String

    public init(_ raw: String) {
        let cleaned = raw.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".-"))
        self.rawValue = cleaned
    }

    /// Alphabetic prefix, e.g. `ENGL`.
    public var subject: String { String(rawValue.prefix { $0.isLetter }) }
    /// Numeric part, e.g. `201`.
    public var number: String { String(rawValue.drop { $0.isLetter }) }
    public var description: String { rawValue }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct Semester: Hashable, Sendable, Codable, Identifiable {
    public enum Term: String, Sendable, Codable { case first, second, summer, unknown }
    public let id: Int
    public let title: String
    public let year: Int?
    public let term: Term

    public init(id: Int, title: String, year: Int? = nil, term: Term = .unknown) {
        self.id = id
        self.title = title
        self.year = year
        self.term = term
    }
}

public struct Student: Hashable, Sendable, Codable {
    public let studentID: String
    public let fullName: String
    public let major: String?

    public init(studentID: String, fullName: String, major: String? = nil) {
        self.studentID = studentID
        self.fullName = fullName
        self.major = major
    }

    public var firstName: String { fullName.split(separator: " ").first.map(String.init) ?? fullName }
}

public struct Course: Hashable, Sendable, Codable {
    public let code: CourseCode
    public let title: String
    public let creditHours: Int

    public init(code: CourseCode, title: String, creditHours: Int) {
        self.code = code
        self.title = title
        self.creditHours = creditHours
    }
}

/// A registered section of a course in a semester.
public struct CourseSection: Hashable, Sendable, Codable, Identifiable {
    /// SIS "Session ID", e.g. `ENGL201202610006`.
    public let sessionID: String
    public let course: Course
    public let instructor: String?
    public var id: String { sessionID }

    public init(sessionID: String, course: Course, instructor: String?) {
        self.sessionID = sessionID
        self.course = course
        self.instructor = instructor
    }

    /// Best-effort section number: trailing digits after the course number and a 4-digit year + term.
    public var sectionNumber: String? {
        let digits = sessionID.drop { $0.isLetter }
        let afterCourse = digits.dropFirst(course.code.number.count)
        guard afterCourse.count > 5 else { return nil }
        let section = afterCourse.dropFirst(5).drop { $0 == "0" }
        return section.isEmpty ? nil : String(section)
    }
}
