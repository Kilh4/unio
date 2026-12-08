import Foundation

/// Gregorian weekday, 1 = Sunday … 7 = Saturday (matches `Calendar.component(.weekday)`).
public enum Weekday: Int, CaseIterable, Sendable, Codable, Comparable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public init?(englishName: String) {
        let name = englishName.lowercased().trimmingCharacters(in: .whitespaces)
        guard let match = Self.allCases.first(where: { "\($0)".hasPrefix(name.prefix(3)) && name.count >= 3 }) else { return nil }
        self = match
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Arabic day name (used by Siri answers and notifications).
    public var arabicName: String {
        ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"][rawValue - 1]
    }
}

/// Wall-clock time of day in minutes since midnight.
public struct TimeOfDay: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public let minutes: Int

    public init(hour: Int, minute: Int) { self.minutes = hour * 60 + minute }
    public init(minutes: Int) { self.minutes = minutes }

    /// Parses `08.00`, `8:00`, `13.30`, `1:30 PM`.
    public init?(parsing text: String) {
        let upper = text.uppercased().trimmingCharacters(in: .whitespaces)
        let isPM = upper.hasSuffix("PM")
        let isAM = upper.hasSuffix("AM")
        let core = upper.replacingOccurrences(of: "AM", with: "").replacingOccurrences(of: "PM", with: "")
            .trimmingCharacters(in: .whitespaces)
        let parts = core.split(whereSeparator: { $0 == "." || $0 == ":" })
        guard parts.count == 2, var hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        if isPM, hour < 12 { hour += 12 }
        if isAM, hour == 12 { hour = 0 }
        self.init(hour: hour, minute: minute)
    }

    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }
    public var description: String { String(format: "%02d:%02d", hour, minute) }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.minutes < rhs.minutes }
}

public enum DeliveryMode: Hashable, Sendable, Codable {
    case inPerson
    /// Online meeting; `url` is nil while waiting for the lecturer to post the link.
    case online(url: URL?)
}

/// One weekly meeting of a section.
public struct ClassMeeting: Hashable, Sendable, Codable, Identifiable {
    public let sessionID: String
    public let courseCode: CourseCode
    public let weekday: Weekday
    public let start: TimeOfDay
    public let end: TimeOfDay
    public let room: String?
    public let instructor: String?
    public var mode: DeliveryMode

    public var id: String { "\(sessionID)-\(weekday.rawValue)-\(start.minutes)" }

    public init(sessionID: String, courseCode: CourseCode, weekday: Weekday, start: TimeOfDay, end: TimeOfDay,
                room: String?, instructor: String?, mode: DeliveryMode = .inPerson) {
        self.sessionID = sessionID
        self.courseCode = courseCode
        self.weekday = weekday
        self.start = start
        self.end = end
        self.room = room
        self.instructor = instructor
        self.mode = mode
    }

    public func overlaps(_ other: ClassMeeting) -> Bool {
        weekday == other.weekday && start < other.end && other.start < end
    }
}

/// The student's registered schedule for one semester.
public struct SemesterSchedule: Hashable, Sendable, Codable {
    public let semester: Semester
    public let sections: [CourseSection]
    public let meetings: [ClassMeeting]

    public init(semester: Semester, sections: [CourseSection], meetings: [ClassMeeting]) {
        self.semester = semester
        self.sections = sections
        self.meetings = meetings.sorted { ($0.weekday, $0.start) < ($1.weekday, $1.start) }
    }

    public var totalCreditHours: Int { sections.reduce(0) { $0 + $1.course.creditHours } }

    public func section(for code: CourseCode) -> CourseSection? { sections.first { $0.course.code == code } }
}
