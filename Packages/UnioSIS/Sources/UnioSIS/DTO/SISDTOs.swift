import Foundation

/// Raw values exactly as read from HTML, before any domain interpretation (anti-corruption layer).
public struct ScheduleDTO: Sendable, Equatable {
    public struct Meeting: Sendable, Equatable {
        public var day: String
        public var code: String
        public var time: String
        public var room: String
        public var instructor: String
    }

    public struct Listing: Sendable, Equatable {
        public var code: String
        public var title: String
        public var creditHours: String
        public var sessionID: String
    }

    public var studentInfo: [String: String]
    public var meetings: [Meeting]
    public var listings: [Listing]
    public var totalCreditHours: String?
}

public struct TranscriptDTO: Sendable, Equatable {
    public struct Row: Sendable, Equatable {
        public var semester: String
        public var code: String
        public var title: String
        public var credits: String
        public var letter: String
        public var points: String
    }

    public struct Summary: Sendable, Equatable {
        public var semester: String
        public var semesterValues: [String]
        public var cumulativeValues: [String]
        public var standing: String?
    }

    public var studentInfo: [String: String]
    public var rows: [Row]
    public var summaries: [Summary]
}

public struct SemesterOptionDTO: Sendable, Equatable {
    public var value: String
    public var title: String
    public var isSelected: Bool
}

/// Parser output: partial data plus warnings, never a crash on a missing field.
public struct ParseResult<Value: Sendable>: Sendable {
    public var value: Value
    public var warnings: [String]
}

public enum SISParseError: Error, Sendable, Equatable {
    /// The page was the login form.
    case loginPage
    /// Essential structure missing; the site probably changed.
    case structureChanged(page: String, missing: String)
}
