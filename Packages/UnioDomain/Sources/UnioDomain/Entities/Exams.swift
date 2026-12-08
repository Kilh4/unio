import Foundation

public struct Exam: Hashable, Sendable, Codable, Identifiable {
    public enum Kind: String, Sendable, Codable { case final, midterm, quiz }
    public enum Source: String, Sendable, Codable { case finalSchedulePDF, conflictSchedulePDF, manual, announcement }

    public let courseCode: CourseCode
    public let section: String?
    public let kind: Kind
    /// Calendar date (start of day in the university time zone).
    public let date: DateComponents
    public let start: TimeOfDay
    public let end: TimeOfDay
    public let room: String?
    public let source: Source
    public let isRescheduled: Bool

    public var id: String { "\(courseCode)-\(kind.rawValue)-\(date.year ?? 0)-\(date.month ?? 0)-\(date.day ?? 0)-\(start.minutes)" }

    public init(courseCode: CourseCode, section: String? = nil, kind: Kind = .final, date: DateComponents,
                start: TimeOfDay, end: TimeOfDay, room: String? = nil, source: Source, isRescheduled: Bool = false) {
        self.courseCode = courseCode
        self.section = section
        self.kind = kind
        self.date = DateComponents(year: date.year, month: date.month, day: date.day)
        self.start = start
        self.end = end
        self.room = room
        self.source = source
        self.isRescheduled = isRescheduled
    }

    public func isSameDay(as other: Exam) -> Bool {
        date.year == other.date.year && date.month == other.date.month && date.day == other.date.day
    }

    public func overlaps(_ other: Exam) -> Bool {
        isSameDay(as: other) && start < other.end && other.start < end
    }

    public func rescheduled(to alternative: Exam) -> Exam {
        Exam(courseCode: courseCode, section: section, kind: kind, date: alternative.date, start: alternative.start,
             end: alternative.end, room: alternative.room ?? room, source: .conflictSchedulePDF, isRescheduled: true)
    }
}

public struct ExamConflict: Hashable, Sendable, Codable {
    public enum Reason: Hashable, Sendable, Codable {
        /// Three or more exams on the same day.
        case threeOnSameDay
        /// Two or more exams at overlapping times.
        case sameTime
    }

    public let reason: Reason
    public let exams: [Exam]

    public init(reason: Reason, exams: [Exam]) {
        self.reason = reason
        self.exams = exams
    }
}
