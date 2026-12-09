import Foundation
import UnioDomain
import UnioPersistence

/// Offline-first sync: remote -> local DB only. Coalesces concurrent refreshes of the same resource,
/// honours per-resource TTLs, and emits real differences for notifications.
public actor SyncEngine: SyncService {
    public struct Report: Sendable {
        public var refreshed: [ResourceKey] = []
        public var skipped: [ResourceKey] = []
        public var errors: [UnioError] = []
        public var changes: [SemesterChange] = []
        public var warnings: [String] = []

        public init() {}
    }

    private let remote: any SISDataSource
    private let finance: (any SISFinanceDataSource)?
    private let database: UnioDatabase
    private let policy: FreshnessPolicy
    private let now: @Sendable () -> Date
    private var running: Task<Report, Never>?
    private var changeContinuations: [UUID: AsyncStream<[SemesterChange]>.Continuation] = [:]

    public init(remote: any SISDataSource, finance: (any SISFinanceDataSource)? = nil, database: UnioDatabase,
                policy: FreshnessPolicy = .standard, now: @escaping @Sendable () -> Date) {
        self.remote = remote
        self.finance = finance
        self.database = database
        self.policy = policy
        self.now = now
    }

    /// Stream of non-empty change sets after each sync (drives local notifications + widget reloads).
    public func changes() -> AsyncStream<[SemesterChange]> {
        let id = UUID()
        return AsyncStream { continuation in
            changeContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in Task { await self?.removeContinuation(id) } }
        }
    }

    private func removeContinuation(_ id: UUID) { changeContinuations[id] = nil }

    public func refreshAll(force: Bool) async -> [UnioError] { await sync(force: force).errors }

    /// Runs one sync. A second call while one is in flight joins the first instead of hitting the server again.
    public func sync(force: Bool = false) async -> Report {
        if let running { return await running.value }
        let task = Task { await self.performSync(force: force) }
        running = task
        let report = await task.value
        running = nil
        if !report.changes.isEmpty { changeContinuations.values.forEach { $0.yield(report.changes) } }
        return report
    }

    private func needsRefresh(_ key: ResourceKey, force: Bool) async -> Bool {
        if force { return true }
        let updated = try? await database.lastUpdated(key)
        return policy.isStale(key, updatedAt: updated, now: now())
    }

    private func performSync(force: Bool) async -> Report {
        var report = Report()

        // 1. Semesters (needed to know which schedule to fetch).
        var current = try? await database.load([Semester].self, key: .semesters)?.value.last
        if await needsRefresh(.semesters, force: force) {
            do {
                let result = try await remote.fetchSemesters()
                report.warnings += result.warnings
                if let selected = result.value.current {
                    current = selected
                    // Store current last so `.last` is the active semester.
                    try await database.save(result.value.all.filter { $0.id != selected.id } + [selected], as: .semesters, at: now())
                }
                report.refreshed.append(.semesters)
            } catch { report.errors.append(Self.map(error)) }
        } else { report.skipped.append(.semesters) }

        if report.errors.contains(.sessionExpired) { return report }

        // 2. Schedule.
        if let semester = current, await needsRefresh(.schedule, force: force) {
            do {
                let old = try? await database.load(SemesterSchedule.self, key: .schedule)?.value
                let result = try await remote.fetchSchedule(semester: semester)
                report.warnings += result.warnings
                report.changes += ChangeDetector.diff(old: old?.semester.id == semester.id ? old : nil, new: result.value)
                try await database.save(result.value, as: .schedule, at: now())
                report.refreshed.append(.schedule)
            } catch { report.errors.append(Self.map(error)) }
        } else { report.skipped.append(.schedule) }

        // 3. Transcript (+ student header from the same page).
        if await needsRefresh(.transcript, force: force) {
            do {
                let old = try? await database.load(Transcript.self, key: .transcript)?.value
                let result = try await remote.fetchTranscript()
                report.warnings += result.warnings
                report.changes += ChangeDetector.diff(old: old, new: result.value)
                try await database.save(result.value, as: .transcript, at: now())
                report.refreshed.append(.transcript)
            } catch { report.errors.append(Self.map(error)) }
        } else { report.skipped.append(.transcript) }

        if await needsRefresh(.student, force: force) {
            if let student = try? await remote.fetchStudent().value {
                try? await database.save(student, as: .student, at: now())
                report.refreshed.append(.student)
            }
        }

        // 4. Finance (statement + current fee), once a day.
        if let finance, await needsRefresh(.finance, force: force) {
            do {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
                let to = calendar.dateComponents([.year, .month, .day], from: now().addingTimeInterval(366 * 86_400))
                let result = try await finance.fetchFinance(from: DateComponents(year: 2015, month: 1, day: 1), to: to)
                report.warnings += result.warnings
                try await database.save(result.value, as: .finance, at: now())
                report.refreshed.append(.finance)
            } catch { report.errors.append(Self.map(error)) }
        }
        return report
    }

    static func map(_ error: any Error) -> UnioError {
        (error as? UnioError) ?? .unknown(message: "\(type(of: error))")
    }
}
