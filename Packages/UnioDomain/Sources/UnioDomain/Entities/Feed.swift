import Foundation

public struct Assignment: Hashable, Sendable, Codable, Identifiable {
    public enum State: String, Sendable, Codable { case assigned, turnedIn, late, missing }
    public let id: String
    public let courseCode: CourseCode?
    public let title: String
    public let dueDate: Date?
    public let state: State
    public let link: URL?

    public init(id: String, courseCode: CourseCode?, title: String, dueDate: Date?, state: State, link: URL?) {
        self.id = id
        self.courseCode = courseCode
        self.title = title
        self.dueDate = dueDate
        self.state = state
        self.link = link
    }
}

public enum AnnouncementCategory: String, CaseIterable, Sendable, Codable {
    case exam, grade, assignment, onlineClass, roomOrTimeChange, cancellation, registration, finance,
         academicWarning, remoteStudy, event, general
}

public enum AnnouncementPriority: Int, Sendable, Codable, Comparable {
    case normal = 0, important = 1, urgent = 2
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct Announcement: Hashable, Sendable, Codable, Identifiable {
    public enum Source: String, Sendable, Codable { case sis, email, classroom, calendar, manual }
    public let id: String
    public let source: Source
    public let sender: String?
    public let title: String
    public let body: String
    public let receivedAt: Date
    public var courseCode: CourseCode?
    public var category: AnnouncementCategory
    public var priority: AnnouncementPriority
    public var summary: String?
    public var isRead: Bool
    public let originalLink: URL?

    public init(id: String, source: Source, sender: String?, title: String, body: String, receivedAt: Date,
                courseCode: CourseCode? = nil, category: AnnouncementCategory = .general,
                priority: AnnouncementPriority = .normal, summary: String? = nil, isRead: Bool = false,
                originalLink: URL? = nil) {
        self.id = id
        self.source = source
        self.sender = sender
        self.title = title
        self.body = body
        self.receivedAt = receivedAt
        self.courseCode = courseCode
        self.category = category
        self.priority = priority
        self.summary = summary
        self.isRead = isRead
        self.originalLink = originalLink
    }
}

/// Manually logged attendance (SIS exposes no attendance page).
public struct AttendanceEntry: Hashable, Sendable, Codable, Identifiable {
    public enum Status: String, Sendable, Codable { case present, absent, late, excused }
    public let courseCode: CourseCode
    public let date: DateComponents
    public let status: Status
    public var id: String { "\(courseCode)-\(date.year ?? 0)-\(date.month ?? 0)-\(date.day ?? 0)" }

    public init(courseCode: CourseCode, date: DateComponents, status: Status) {
        self.courseCode = courseCode
        self.date = DateComponents(year: date.year, month: date.month, day: date.day)
        self.status = status
    }
}

public struct FinancialTransaction: Hashable, Sendable, Codable, Identifiable {
    public let id: String
    public let date: Date
    public let description: String
    public let debit: Decimal
    public let credit: Decimal
    /// Running balance after this line (SIS convention: balance = previous − debit + credit; negative = owed).
    public let balance: Decimal?
    /// Intake/semester label such as "First - 2026".
    public let intake: String?

    public init(id: String, date: Date, description: String, debit: Decimal, credit: Decimal,
                balance: Decimal? = nil, intake: String? = nil) {
        self.id = id
        self.date = date
        self.description = description
        self.debit = debit
        self.credit = credit
        self.balance = balance
        self.intake = intake
    }
}

public struct SemesterFee: Hashable, Sendable, Codable {
    public let tuition: Decimal?
    public let scholarship: String?
    public let scholarshipPercent: Double?
    public let afterScholarship: Decimal?
    public let currency: String

    public init(tuition: Decimal?, scholarship: String?, scholarshipPercent: Double?, afterScholarship: Decimal?, currency: String = "SAR") {
        self.tuition = tuition
        self.scholarship = scholarship
        self.scholarshipPercent = scholarshipPercent
        self.afterScholarship = afterScholarship
        self.currency = currency
    }
}

public struct FinanceSummary: Hashable, Sendable, Codable {
    public let fee: SemesterFee?
    public let transactions: [FinancialTransaction]
    public let openingBalance: Decimal
    public let closingBalance: Decimal?

    public init(fee: SemesterFee?, transactions: [FinancialTransaction], openingBalance: Decimal, closingBalance: Decimal?) {
        self.fee = fee
        self.transactions = transactions
        self.openingBalance = openingBalance
        self.closingBalance = closingBalance
    }

    /// Positive amount the student owes (closing balance below zero), else 0.
    public var amountDue: Decimal { max(0, -(closingBalance ?? transactions.last?.balance ?? openingBalance)) }
    /// Positive credit in the student's favour, else 0.
    public var creditBalance: Decimal { max(0, closingBalance ?? transactions.last?.balance ?? openingBalance) }
}

public struct AcademicEvent: Hashable, Sendable, Codable, Identifiable {
    public enum Kind: String, Sendable, Codable { case registration, dropDeadline, holiday, exams, semesterStart, semesterEnd, other }
    public let id: String
    public let title: String
    public let kind: Kind
    public let start: Date
    public let end: Date?

    public init(id: String, title: String, kind: Kind, start: Date, end: Date? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.start = start
        self.end = end
    }
}
