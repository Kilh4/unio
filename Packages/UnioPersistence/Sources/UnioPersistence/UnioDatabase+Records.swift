import Foundation
import GRDB
import UnioDomain

extension UnioDatabase {
    public func save(attendance entry: AttendanceEntry) async throws {
        let data = try Self.encoder.encode(entry)
        try await writer.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO attendance(id, courseCode, json) VALUES (?, ?, ?)",
                           arguments: [entry.id, entry.courseCode.rawValue, data])
        }
    }

    public func attendance(for course: CourseCode) async throws -> [AttendanceEntry] {
        try await writer.read { db in
            try Data.fetchAll(db, sql: "SELECT json FROM attendance WHERE courseCode = ?", arguments: [course.rawValue])
                .map { try Self.decoder.decode(AttendanceEntry.self, from: $0) }
        }
    }

    public func upsert(announcements: [Announcement]) async throws {
        let rows = try announcements.map { ($0.id, $0.receivedAt.timeIntervalSince1970, $0.isRead, try Self.encoder.encode($0)) }
        try await writer.write { db in
            for row in rows {
                // Preserve the user's read state when the same announcement arrives again (dedupe by id).
                try db.execute(sql: """
                    INSERT INTO announcement(id, receivedAt, isRead, json) VALUES (?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET json = excluded.json, receivedAt = excluded.receivedAt
                    """, arguments: [row.0, row.1, row.2, row.3])
            }
        }
    }

    public func announcements() async throws -> [Announcement] {
        try await writer.read { db in
            try Row.fetchAll(db, sql: "SELECT json, isRead FROM announcement ORDER BY receivedAt DESC").map { row in
                var item = try Self.decoder.decode(Announcement.self, from: row["json"] as Data)
                item.isRead = row["isRead"]
                return item
            }
        }
    }

    public func announcementIDs() async throws -> Set<String> {
        try await writer.read { db in Set(try String.fetchAll(db, sql: "SELECT id FROM announcement")) }
    }

    public func observeAnnouncements() -> AsyncStream<[Announcement]> {
        let observation = ValueObservation.tracking { db in
            try Row.fetchAll(db, sql: "SELECT json, isRead FROM announcement ORDER BY receivedAt DESC LIMIT 300").map { row in
                var item = try Self.decoder.decode(Announcement.self, from: row["json"] as Data)
                item.isRead = row["isRead"]
                return item
            }
        }
        let writer = self.writer
        return AsyncStream { continuation in
            let task = Task {
                do { for try await value in observation.values(in: writer) { continuation.yield(value) } } catch {}
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Keeps the table bounded: drops read items older than `cutoff`.
    public func pruneAnnouncements(readBefore cutoff: Date) async throws {
        try await writer.write { db in
            try db.execute(sql: "DELETE FROM announcement WHERE isRead = 1 AND receivedAt < ?", arguments: [cutoff.timeIntervalSince1970])
        }
    }

    public func markAnnouncementRead(id: String) async throws {
        try await writer.write { db in
            try db.execute(sql: "UPDATE announcement SET isRead = 1 WHERE id = ?", arguments: [id])
        }
    }
}
