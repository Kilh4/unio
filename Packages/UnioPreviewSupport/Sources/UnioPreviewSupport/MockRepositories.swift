import Foundation
import UnioDomain

public struct MockScheduleRepository: ScheduleRepository {
    public var value: SemesterSchedule?
    public var isStale: Bool
    public init(value: SemesterSchedule? = SampleData.schedule, isStale: Bool = false) {
        self.value = value
        self.isStale = isStale
    }
    public func schedule() async -> Snapshot<SemesterSchedule> { Snapshot(value: value, lastUpdated: Date(), isStale: isStale) }
    public func scheduleUpdates() -> AsyncStream<Snapshot<SemesterSchedule>> {
        let snapshot = Snapshot(value: value, lastUpdated: Date(), isStale: isStale)
        return AsyncStream { $0.yield(snapshot) }
    }
}

public struct MockTranscriptRepository: TranscriptRepository {
    public var value: Transcript?
    public init(value: Transcript? = SampleData.transcript) { self.value = value }
    public func transcript() async -> Snapshot<Transcript> { Snapshot(value: value, lastUpdated: Date(), isStale: false) }
    public func transcriptUpdates() -> AsyncStream<Snapshot<Transcript>> {
        let snapshot = Snapshot(value: value, lastUpdated: Date(), isStale: false)
        return AsyncStream { $0.yield(snapshot) }
    }
}

public struct MockStudentRepository: StudentRepository {
    public init() {}
    public func student() async -> Student? { SampleData.student }
}

public struct MockExamRepository: ExamRepository {
    public var value: [Exam]
    public init(value: [Exam]) { self.value = value }
    public func exams() async -> [Exam] { value }
    public func examUpdates() -> AsyncStream<[Exam]> {
        let value = value
        return AsyncStream { $0.yield(value) }
    }
    public func save(exams: [Exam]) async throws {}
}

public final class MockAttendanceRepository: AttendanceRepository, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [AttendanceEntry] = []
    public init() {}
    public func entries(for course: CourseCode) async -> [AttendanceEntry] { lock.withLock { stored.filter { $0.courseCode == course } } }
    public func log(_ entry: AttendanceEntry) async throws { lock.withLock { stored.removeAll { $0.id == entry.id }; stored.append(entry) } }
}

public struct MockSyncService: SyncService {
    public init() {}
    public func refreshAll(force: Bool) async -> [UnioError] { [] }
}
