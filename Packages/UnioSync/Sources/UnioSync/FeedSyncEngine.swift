import Foundation
import UnioAnnouncements
import UnioDomain
import UnioPersistence

/// Persisted feed side-state: Meet links seen per course and the latest attendance warnings.
public struct FeedState: Codable, Sendable, Equatable {
    public var onlineLinks: [String: URL]
    public var attendanceWarnings: [String: AttendanceWarning]

    public init(onlineLinks: [String: URL] = [:], attendanceWarnings: [String: AttendanceWarning] = [:]) {
        self.onlineLinks = onlineLinks
        self.attendanceWarnings = attendanceWarnings
    }
}

/// Pulls Gmail / Classroom (or any FeedSource), runs the on-device announcement engine, stores the result.
public actor FeedSyncEngine {
    public struct Report: Sendable {
        public var newItems: [Announcement] = []
        public var errors: [String: String] = [:]
        public var skipped = false
    }

    private let sources: [any FeedSource]
    private let database: UnioDatabase
    private let engine: AnnouncementEngine
    private let policy: FreshnessPolicy
    private let now: @Sendable () -> Date
    private var running: Task<Report, Never>?

    public init(sources: [any FeedSource], database: UnioDatabase, engine: AnnouncementEngine = .init(),
                policy: FreshnessPolicy = .standard, now: @escaping @Sendable () -> Date) {
        self.sources = sources
        self.database = database
        self.engine = engine
        self.policy = policy
        self.now = now
    }

    public func sync(force: Bool = false) async -> Report {
        if let running { return await running.value }
        let task = Task { await self.perform(force: force) }
        running = task
        let report = await task.value
        running = nil
        return report
    }

    private func perform(force: Bool) async -> Report {
        var report = Report()
        let updated = try? await database.lastUpdated(.feed)
        guard force || policy.isStale(.feed, updatedAt: updated, now: now()) else {
            report.skipped = true
            return report
        }
        let courses = (try? await database.load(SemesterSchedule.self, key: .schedule)?.value)
            .map { $0.sections.map(\.course.code) } ?? []
        var known = (try? await database.announcementIDs()) ?? []
        var state = (try? await database.load(FeedState.self, key: .feed)?.value) ?? FeedState()
        var assignments: [Assignment] = []
        var assignmentsPulled = false
        var anySuccess = false

        for source in sources where await source.isEnabled {
            do {
                let pull = try await source.pull(knownIDs: known, courses: courses)
                let fresh = pull.announcements.filter { !known.contains($0.id) }
                let output = await engine.process(fresh, knownCourses: courses)
                try await database.upsert(announcements: output.announcements)
                known.formUnion(output.announcements.map(\.id))
                report.newItems += output.announcements.filter { !$0.isRead }
                for (code, link) in output.onlineLinks { state.onlineLinks[code.rawValue] = link }
                for warning in output.attendanceWarnings {
                    state.attendanceWarnings[warning.courseCode?.rawValue ?? "?"] = warning
                }
                anySuccess = true
                if let items = pull.assignments {
                    assignments += items
                    assignmentsPulled = true
                }
            } catch {
                report.errors[source.name] = "\(error)"
            }
        }
        if assignmentsPulled { try? await database.save(assignments, as: .assignments, at: now()) }
        // Only mark the feed fresh if something worked, so a failure retries on the next refresh.
        if anySuccess { try? await database.save(state, as: .feed, at: now()) }
        try? await database.pruneAnnouncements(readBefore: now().addingTimeInterval(-60 * 86_400))
        return report
    }
}
