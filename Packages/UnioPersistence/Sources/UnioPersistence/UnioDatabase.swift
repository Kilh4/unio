import Foundation
import GRDB
import UnioDomain

/// The single source of truth on device. UI reads from here; sync writes here.
public final class UnioDatabase: Sendable {
    let writer: any DatabaseWriter

    /// On-disk database inside the App Group container (shared with widgets and the share extension).
    ///
    /// File protection: `.completeUntilFirstUserAuthentication` so background refresh can write while the
    /// phone is locked (see ADR 0003); the app itself is additionally gated by Face ID.
    public static func onDisk(at url: URL) throws -> UnioDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var configuration = Configuration()
        configuration.label = "unio"
        let pool = try DatabasePool(path: url.path, configuration: configuration)
        #if os(iOS)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                               ofItemAtPath: url.path)
        #endif
        return try UnioDatabase(writer: pool)
    }

    public static func inMemory() throws -> UnioDatabase { try UnioDatabase(writer: DatabaseQueue()) }

    init(writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "resource") { t in
                t.primaryKey("key", .text)
                t.column("json", .blob).notNull()
                t.column("updatedAt", .double).notNull()
            }
            try db.create(table: "attendance") { t in
                t.primaryKey("id", .text)
                t.column("courseCode", .text).notNull().indexed()
                t.column("json", .blob).notNull()
            }
            try db.create(table: "announcement") { t in
                t.primaryKey("id", .text)
                t.column("receivedAt", .double).notNull().indexed()
                t.column("isRead", .boolean).notNull().defaults(to: false)
                t.column("json", .blob).notNull()
            }
        }
        return migrator
    }

    /// Wipes everything (logout).
    public func eraseAll() async throws {
        try await writer.write { db in
            try db.execute(sql: "DELETE FROM resource; DELETE FROM attendance; DELETE FROM announcement;")
        }
    }
}

/// Keys of single-document resources stored as JSON.
public enum ResourceKey: String, Sendable, CaseIterable {
    case schedule, transcript, student, exams, semesters, assignments, feed, finance, calendar, attendanceWarnings
}

public struct StoredResource<Value: Codable & Sendable>: Sendable {
    public let value: Value
    public let updatedAt: Date
}

extension UnioDatabase {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    public func save<Value: Codable & Sendable>(_ value: Value, as key: ResourceKey, at date: Date) async throws {
        let data = try Self.encoder.encode(value)
        try await writer.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO resource(key, json, updatedAt) VALUES (?, ?, ?)",
                           arguments: [key.rawValue, data, date.timeIntervalSince1970])
        }
    }

    public func load<Value: Codable & Sendable>(_ type: Value.Type, key: ResourceKey) async throws -> StoredResource<Value>? {
        try await writer.read { db in try Self.fetch(type, key: key, db: db) }
    }

    /// Emits the stored value now and whenever it changes.
    public func observe<Value: Codable & Sendable>(_ type: Value.Type, key: ResourceKey) -> AsyncStream<StoredResource<Value>?> {
        let observation = ValueObservation.tracking { db in try Self.fetch(type, key: key, db: db) }
        let writer = self.writer
        return AsyncStream { continuation in
            let task = Task {
                do {
                    for try await value in observation.values(in: writer) { continuation.yield(value) }
                } catch {}
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func fetch<Value: Codable & Sendable>(_ type: Value.Type, key: ResourceKey, db: Database) throws -> StoredResource<Value>? {
        guard let row = try Row.fetchOne(db, sql: "SELECT json, updatedAt FROM resource WHERE key = ?", arguments: [key.rawValue]) else {
            return nil
        }
        let data: Data = row["json"]
        let updatedAt: Double = row["updatedAt"]
        return StoredResource(value: try decoder.decode(type, from: data), updatedAt: Date(timeIntervalSince1970: updatedAt))
    }

    public func lastUpdated(_ key: ResourceKey) async throws -> Date? {
        try await writer.read { db in
            try Double.fetchOne(db, sql: "SELECT updatedAt FROM resource WHERE key = ?", arguments: [key.rawValue])
                .map(Date.init(timeIntervalSince1970:))
        }
    }
}
