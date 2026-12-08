import Foundation

/// Result of a fetch that may be partially successful (parsers never crash on a missing field).
public struct Partial<Value: Sendable>: Sendable {
    public let value: Value
    public let warnings: [String]

    public init(value: Value, warnings: [String] = []) {
        self.value = value
        self.warnings = warnings
    }
}

/// Cached-first view of a resource.
public struct Snapshot<Value: Sendable>: Sendable {
    public let value: Value?
    public let lastUpdated: Date?
    public let isStale: Bool

    public init(value: Value?, lastUpdated: Date?, isStale: Bool) {
        self.value = value
        self.lastUpdated = lastUpdated
        self.isStale = isStale
    }

    public static var empty: Snapshot { Snapshot(value: nil, lastUpdated: nil, isStale: true) }
}

/// Remote source of SIS data (implemented in UnioSIS).
public protocol SISDataSource: Sendable {
    func fetchSemesters() async throws -> Partial<(all: [Semester], current: Semester?)>
    func fetchSchedule(semester: Semester) async throws -> Partial<SemesterSchedule>
    func fetchTranscript() async throws -> Partial<Transcript>
    func fetchStudent() async throws -> Partial<Student>
}

/// Read side used by presentation: always reads from local storage.
public protocol ScheduleRepository: Sendable {
    func schedule() async -> Snapshot<SemesterSchedule>
    func scheduleUpdates() -> AsyncStream<Snapshot<SemesterSchedule>>
}

public protocol TranscriptRepository: Sendable {
    func transcript() async -> Snapshot<Transcript>
    func transcriptUpdates() -> AsyncStream<Snapshot<Transcript>>
}

public protocol StudentRepository: Sendable {
    func student() async -> Student?
}

public protocol ExamRepository: Sendable {
    func exams() async -> [Exam]
    func examUpdates() -> AsyncStream<[Exam]>
    func save(exams: [Exam]) async throws
}

public protocol AttendanceRepository: Sendable {
    func entries(for course: CourseCode) async -> [AttendanceEntry]
    func log(_ entry: AttendanceEntry) async throws
}

public protocol AnnouncementRepository: Sendable {
    func announcements() async -> [Announcement]
    func announcementUpdates() -> AsyncStream<[Announcement]>
    func markRead(id: String) async throws
}

/// Triggers a refresh of remote data into local storage.
public protocol SyncService: Sendable {
    func refreshAll(force: Bool) async -> [UnioError]
}

public protocol AssignmentRepository: Sendable {
    func assignments() async -> [Assignment]
    func assignmentUpdates() -> AsyncStream<[Assignment]>
}

/// Everything a non-SIS feed (Gmail, Classroom) can provide in one pull.
public struct FeedPull: Sendable {
    public var announcements: [Announcement]
    public var assignments: [Assignment]?

    public init(announcements: [Announcement], assignments: [Assignment]? = nil) {
        self.announcements = announcements
        self.assignments = assignments
    }
}

/// A remote feed. `knownIDs` lets the source skip items already stored.
public protocol FeedSource: Sendable {
    var name: String { get }
    var isEnabled: Bool { get async }
    func pull(knownIDs: Set<String>, courses: [CourseCode]) async throws -> FeedPull
}

/// Read-only finance pages of the SIS (statement + current semester fee).
public protocol SISFinanceDataSource: Sendable {
    func fetchFinance(from: DateComponents, to: DateComponents) async throws -> Partial<FinanceSummary>
}

public protocol FinanceRepository: Sendable {
    func finance() async -> Snapshot<FinanceSummary>
    func financeUpdates() -> AsyncStream<Snapshot<FinanceSummary>>
}
