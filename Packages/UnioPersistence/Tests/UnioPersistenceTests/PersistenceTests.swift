import Foundation
import Testing
import UnioDomain
@testable import UnioPersistence

struct PersistenceTests {
    let semester = Semester(id: 27, title: "First 2026")

    func schedule(room: String) -> SemesterSchedule {
        SemesterSchedule(semester: semester,
                         sections: [CourseSection(sessionID: "ENGL2011", course: Course(code: CourseCode("ENGL201"), title: "E", creditHours: 3), instructor: nil)],
                         meetings: [ClassMeeting(sessionID: "ENGL2011", courseCode: CourseCode("ENGL201"), weekday: .sunday,
                                                 start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 9, minute: 15),
                                                 room: room, instructor: nil)])
    }

    @Test func roundTripAndStaleness() async throws {
        let db = try UnioDatabase.inMemory()
        let saved = Date(timeIntervalSince1970: 1_000_000)
        try await db.save(schedule(room: "A1"), as: .schedule, at: saved)

        let fresh = LocalScheduleRepository(database: db, now: { saved.addingTimeInterval(3600) })
        let snapshot = await fresh.schedule()
        #expect(snapshot.value?.meetings.first?.room == "A1")
        #expect(snapshot.isStale == false)

        let later = LocalScheduleRepository(database: db, now: { saved.addingTimeInterval(13 * 3600) })
        #expect(await later.schedule().isStale)
    }

    @Test func observationEmitsUpdates() async throws {
        let db = try UnioDatabase.inMemory()
        let repo = LocalScheduleRepository(database: db, now: { Date() })
        var iterator = repo.scheduleUpdates().makeAsyncIterator()
        let first = await iterator.next()
        #expect(first?.value == nil)
        try await db.save(schedule(room: "B2"), as: .schedule, at: Date())
        let second = await iterator.next()
        #expect(second?.value?.meetings.first?.room == "B2")
    }

    @Test func announcementsKeepReadStateOnRefetch() async throws {
        let db = try UnioDatabase.inMemory()
        let item = Announcement(id: "mail-1", source: .email, sender: "x", title: "T", body: "B", receivedAt: Date())
        try await db.upsert(announcements: [item])
        try await db.markAnnouncementRead(id: "mail-1")
        try await db.upsert(announcements: [item])
        let all = try await db.announcements()
        #expect(all.count == 1)
        #expect(all.first?.isRead == true)
    }

    @Test func attendanceAndErase() async throws {
        let db = try UnioDatabase.inMemory()
        let repo = LocalAttendanceRepository(database: db)
        try await repo.log(AttendanceEntry(courseCode: CourseCode("ENGL201"), date: DateComponents(year: 2026, month: 12, day: 6), status: .absent))
        #expect(await repo.entries(for: CourseCode("ENGL201")).count == 1)
        try await db.eraseAll()
        #expect(await repo.entries(for: CourseCode("ENGL201")).isEmpty)
    }
}
