import Foundation
import UnioDomain

/// Freshness policy (TTL) per resource. A snapshot older than its TTL is flagged stale.
public struct FreshnessPolicy: Sendable {
    public var ttl: [ResourceKey: TimeInterval]

    public init(ttl: [ResourceKey: TimeInterval]) { self.ttl = ttl }

    static let hour: TimeInterval = 3600

    public static let standard = FreshnessPolicy(ttl: [
        .schedule: 12 * hour, .semesters: 24 * hour, .student: 7 * 24 * hour,
        .transcript: 6 * hour, .exams: 12 * hour,
        .feed: 0.5 * hour, .assignments: 1 * hour, .finance: 24 * hour, .calendar: 7 * 24 * hour,
    ])

    public func isStale(_ key: ResourceKey, updatedAt: Date?, now: Date) -> Bool {
        guard let updatedAt else { return true }
        return now.timeIntervalSince(updatedAt) > (ttl[key] ?? 3600)
    }
}

public struct LocalScheduleRepository: ScheduleRepository {
    let database: UnioDatabase
    let policy: FreshnessPolicy
    let now: @Sendable () -> Date

    public init(database: UnioDatabase, policy: FreshnessPolicy = .standard, now: @escaping @Sendable () -> Date) {
        self.database = database
        self.policy = policy
        self.now = now
    }

    public func schedule() async -> Snapshot<SemesterSchedule> {
        let stored = try? await database.load(SemesterSchedule.self, key: .schedule)
        return snapshot(stored)
    }

    public func scheduleUpdates() -> AsyncStream<Snapshot<SemesterSchedule>> {
        let policy = policy, now = now
        return database.observe(SemesterSchedule.self, key: .schedule).mapStream { stored in
            Snapshot(value: stored?.value, lastUpdated: stored?.updatedAt,
                     isStale: policy.isStale(.schedule, updatedAt: stored?.updatedAt, now: now()))
        }
    }

    func snapshot(_ stored: StoredResource<SemesterSchedule>?) -> Snapshot<SemesterSchedule> {
        Snapshot(value: stored?.value, lastUpdated: stored?.updatedAt,
                 isStale: policy.isStale(.schedule, updatedAt: stored?.updatedAt, now: now()))
    }
}

public struct LocalTranscriptRepository: TranscriptRepository {
    let database: UnioDatabase
    let policy: FreshnessPolicy
    let now: @Sendable () -> Date

    public init(database: UnioDatabase, policy: FreshnessPolicy = .standard, now: @escaping @Sendable () -> Date) {
        self.database = database
        self.policy = policy
        self.now = now
    }

    public func transcript() async -> Snapshot<Transcript> {
        let stored = try? await database.load(Transcript.self, key: .transcript)
        return Snapshot(value: stored?.value, lastUpdated: stored?.updatedAt,
                        isStale: policy.isStale(.transcript, updatedAt: stored?.updatedAt, now: now()))
    }

    public func transcriptUpdates() -> AsyncStream<Snapshot<Transcript>> {
        let policy = policy, now = now
        return database.observe(Transcript.self, key: .transcript).mapStream { stored in
            Snapshot(value: stored?.value, lastUpdated: stored?.updatedAt,
                     isStale: policy.isStale(.transcript, updatedAt: stored?.updatedAt, now: now()))
        }
    }
}

public struct LocalStudentRepository: StudentRepository {
    let database: UnioDatabase
    public init(database: UnioDatabase) { self.database = database }
    public func student() async -> Student? { try? await database.load(Student.self, key: .student)?.value }
}

public struct LocalExamRepository: ExamRepository {
    let database: UnioDatabase
    let now: @Sendable () -> Date

    public init(database: UnioDatabase, now: @escaping @Sendable () -> Date) {
        self.database = database
        self.now = now
    }

    public func exams() async -> [Exam] { (try? await database.load([Exam].self, key: .exams)?.value) ?? [] }

    public func examUpdates() -> AsyncStream<[Exam]> {
        database.observe([Exam].self, key: .exams).mapStream { $0?.value ?? [] }
    }

    public func save(exams: [Exam]) async throws { try await database.save(exams, as: .exams, at: now()) }
}

public struct LocalAttendanceRepository: AttendanceRepository {
    let database: UnioDatabase
    public init(database: UnioDatabase) { self.database = database }

    public func entries(for course: CourseCode) async -> [AttendanceEntry] {
        (try? await database.attendance(for: course)) ?? []
    }

    public func log(_ entry: AttendanceEntry) async throws { try await database.save(attendance: entry) }
}

public struct LocalFinanceRepository: FinanceRepository {
    let database: UnioDatabase
    let policy: FreshnessPolicy
    let now: @Sendable () -> Date

    public init(database: UnioDatabase, policy: FreshnessPolicy = .standard, now: @escaping @Sendable () -> Date) {
        self.database = database
        self.policy = policy
        self.now = now
    }

    public func finance() async -> Snapshot<FinanceSummary> {
        let stored = try? await database.load(FinanceSummary.self, key: .finance)
        return Snapshot(value: stored?.value, lastUpdated: stored?.updatedAt,
                        isStale: policy.isStale(.finance, updatedAt: stored?.updatedAt, now: now()))
    }

    public func financeUpdates() -> AsyncStream<Snapshot<FinanceSummary>> {
        let policy = self.policy, now = self.now
        return database.observe(FinanceSummary.self, key: .finance).mapStream { stored in
            Snapshot(value: stored?.value, lastUpdated: stored?.updatedAt,
                     isStale: policy.isStale(.finance, updatedAt: stored?.updatedAt, now: now()))
        }
    }
}

public struct LocalAnnouncementRepository: AnnouncementRepository {
    let database: UnioDatabase
    public init(database: UnioDatabase) { self.database = database }

    public func announcements() async -> [Announcement] { (try? await database.announcements()) ?? [] }
    public func announcementUpdates() -> AsyncStream<[Announcement]> { database.observeAnnouncements() }
    public func markRead(id: String) async throws { try await database.markAnnouncementRead(id: id) }
}

public struct LocalAssignmentRepository: AssignmentRepository {
    let database: UnioDatabase
    public init(database: UnioDatabase) { self.database = database }

    public func assignments() async -> [Assignment] {
        (try? await database.load([Assignment].self, key: .assignments)?.value) ?? []
    }

    public func assignmentUpdates() -> AsyncStream<[Assignment]> {
        database.observe([Assignment].self, key: .assignments).mapStream { $0?.value ?? [] }
    }
}

extension AsyncStream where Element: Sendable {
    func mapStream<T: Sendable>(_ transform: @escaping @Sendable (Element) -> T) -> AsyncStream<T> {
        AsyncStream<T> { continuation in
            let task = Task {
                for await element in self { continuation.yield(transform(element)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
