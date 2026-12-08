import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class ScheduleViewModel {
    public enum Mode: String, CaseIterable, Sendable { case day, week }

    public var mode: Mode = .day
    public var selectedDay: Weekday
    public private(set) var schedule: SemesterSchedule?
    public private(set) var isStale = false
    public private(set) var isLoading = true

    /// University week (Sunday–Thursday), plus any extra day that actually has classes.
    public var visibleDays: [Weekday] {
        let base: [Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday]
        let extra = Set(schedule?.meetings.map(\.weekday) ?? []).subtracting(base).sorted()
        return base + extra
    }

    private let repository: any ScheduleRepository
    private var observer: Task<Void, Never>?

    public init(repository: any ScheduleRepository, clock: any DateProvider, calendar: Calendar) {
        self.repository = repository
        let today = Weekday(rawValue: calendar.component(.weekday, from: clock.now)) ?? .sunday
        self.selectedDay = [.friday, .saturday].contains(today) ? .sunday : today
    }

    public func start() async {
        apply(await repository.schedule())
        isLoading = false
        guard observer == nil else { return }
        let repository = repository
        observer = Task { [weak self] in
            for await snapshot in repository.scheduleUpdates() { self?.apply(snapshot) }
        }
    }

    public func stop() { observer?.cancel(); observer = nil }

    func apply(_ snapshot: Snapshot<SemesterSchedule>) {
        schedule = snapshot.value ?? schedule
        isStale = snapshot.isStale && snapshot.value != nil
    }

    public func meetings(on day: Weekday) -> [ClassMeeting] {
        (schedule?.meetings ?? []).filter { $0.weekday == day }.sorted { $0.start < $1.start }
    }

    public var totalCreditHours: Int { schedule?.totalCreditHours ?? 0 }

    public var clashes: [(ClassMeeting, ClassMeeting)] { ScheduleClashDetector.clashes(in: schedule?.meetings ?? []) }

    public func section(for code: CourseCode) -> CourseSection? { schedule?.section(for: code) }

    /// Hour range for the week grid (rounded out to whole hours).
    public var gridHours: ClosedRange<Int> {
        let meetings = schedule?.meetings ?? []
        let first = meetings.map(\.start.hour).min() ?? 8
        let last = meetings.map { $0.end.minute > 0 ? $0.end.hour + 1 : $0.end.hour }.max() ?? 16
        return min(first, 8)...max(last, first + 1)
    }
}
