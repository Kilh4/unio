import Foundation
import Testing
@testable import UnioSync
import UnioDomain
import UnioPersistence

struct StubFeed: FeedSource {
    let name = "stub"
    let items: [Announcement]
    var isEnabled: Bool { get async { true } }
    func pull(knownIDs: Set<String>, courses: [CourseCode]) async throws -> FeedPull {
        FeedPull(announcements: items.filter { !knownIDs.contains($0.id) },
                 assignments: [Assignment(id: "a1", courseCode: nil, title: "HW", dueDate: nil, state: .assigned, link: nil)])
    }
}

struct FailingFeed: FeedSource {
    let name = "broken"
    var isEnabled: Bool { get async { true } }
    func pull(knownIDs: Set<String>, courses: [CourseCode]) async throws -> FeedPull { throw UnioError.offline }
}

@Suite struct FeedSyncTests {
    let t0 = Date(timeIntervalSince1970: 1_796_900_000)

    @Test func storesClassifiedItemsAndRespectsTTL() async throws {
        let db = try UnioDatabase.inMemory()
        let feed = StubFeed(items: [
            Announcement(id: "gmail-1", source: .email, sender: "x", title: "إنذار غياب ENGL201",
                         body: "نسبة الغياب 15%", receivedAt: t0),
        ])
        let engine = FeedSyncEngine(sources: [feed, FailingFeed()], database: db, now: { [t0] in t0 })
        let first = await engine.sync()
        #expect(first.newItems.map(\.category) == [.academicWarning])
        #expect(first.errors.keys.contains("broken"))
        #expect(try await db.announcements().count == 1)
        #expect(try await db.load([Assignment].self, key: .assignments)?.value.count == 1)
        let state = try #require(try await db.load(FeedState.self, key: .feed)?.value)
        #expect(state.attendanceWarnings["ENGL201"]?.percent == 15)

        let second = await engine.sync()
        #expect(second.skipped)
        let forced = await engine.sync(force: true)
        #expect(forced.newItems.isEmpty) // already known
    }

    @Test func failureDoesNotMarkFresh() async throws {
        let db = try UnioDatabase.inMemory()
        let engine = FeedSyncEngine(sources: [FailingFeed()], database: db, now: { [t0] in t0 })
        _ = await engine.sync()
        #expect(try await db.lastUpdated(.feed) == nil)
    }
}
