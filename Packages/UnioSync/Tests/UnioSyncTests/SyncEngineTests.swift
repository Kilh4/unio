import Foundation
import Testing
import UnioDomain
import UnioPersistence
@testable import UnioSync

final class FakeSIS: SISDataSource, @unchecked Sendable {
    private let lock = NSLock()
    var room = "A101"
    var calls = 0
    var expired = false

    func fetchSemesters() async throws -> Partial<(all: [Semester], current: Semester?)> {
        try bump()
        let semester = Semester(id: 27, title: "First 2026")
        return Partial(value: ([semester], semester))
    }

    func fetchSchedule(semester: Semester) async throws -> Partial<SemesterSchedule> {
        try bump()
        try await Task.sleep(for: .milliseconds(20))
        let section = CourseSection(sessionID: "ENGL2011", course: Course(code: CourseCode("ENGL201"), title: "E", creditHours: 3), instructor: nil)
        let meeting = ClassMeeting(sessionID: "ENGL2011", courseCode: CourseCode("ENGL201"), weekday: .sunday,
                                   start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 9, minute: 0),
                                   room: lock.withLock { room }, instructor: nil)
        return Partial(value: SemesterSchedule(semester: semester, sections: [section], meetings: [meeting]))
    }

    func fetchTranscript() async throws -> Partial<Transcript> {
        try bump()
        return Partial(value: Transcript(grades: [], records: [], academicStanding: "Good"))
    }

    func fetchStudent() async throws -> Partial<Student> {
        try bump()
        return Partial(value: Student(studentID: "1", fullName: "Test Student"))
    }

    private func bump() throws {
        try lock.withLock {
            if expired { throw UnioError.sessionExpired }
            calls += 1
        }
    }
}

struct SyncEngineTests {
    @Test func firstSyncFillsDatabaseThenRespectsTTL() async throws {
        let db = try UnioDatabase.inMemory()
        let sis = FakeSIS()
        let engine = SyncEngine(remote: sis, database: db, now: { Date() })
        let first = await engine.sync()
        #expect(first.errors.isEmpty)
        #expect(Set(first.refreshed) == [.semesters, .schedule, .transcript, .student])
        let callsAfterFirst = sis.calls
        let second = await engine.sync()
        #expect(second.refreshed.isEmpty)
        #expect(sis.calls == callsAfterFirst)
    }

    @Test func concurrentSyncsAreCoalesced() async throws {
        let db = try UnioDatabase.inMemory()
        let sis = FakeSIS()
        let engine = SyncEngine(remote: sis, database: db, now: { Date() })
        async let a = engine.sync(force: true)
        async let b = engine.sync(force: true)
        _ = await (a, b)
        #expect(sis.calls == 4)
    }

    @Test func roomChangeIsEmittedAsChange() async throws {
        let db = try UnioDatabase.inMemory()
        let sis = FakeSIS()
        let engine = SyncEngine(remote: sis, database: db, now: { Date() })
        _ = await engine.sync()
        sis.room = "B202"
        let report = await engine.sync(force: true)
        #expect(report.changes == [.roomChanged(course: CourseCode("ENGL201"), weekday: .sunday, from: "A101", to: "B202")])
    }

    @Test func expiredSessionStopsEarlyAndKeepsCache() async throws {
        let db = try UnioDatabase.inMemory()
        let sis = FakeSIS()
        let engine = SyncEngine(remote: sis, database: db, now: { Date() })
        _ = await engine.sync()
        sis.expired = true
        let report = await engine.sync(force: true)
        #expect(report.errors == [.sessionExpired])
        let cached = await LocalScheduleRepository(database: db, now: { Date() }).schedule()
        #expect(cached.value != nil)
    }
}
