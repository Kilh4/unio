import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class ExamsViewModel {
    public struct DayGroup: Identifiable, Sendable, Equatable {
        public let date: Date
        public let exams: [Exam]
        public var id: Date { date }
    }

    public private(set) var upcoming: [DayGroup] = []
    public private(set) var past: [Exam] = []
    public private(set) var next: Exam?
    public private(set) var nextStart: Date?
    public private(set) var courseTitles: [CourseCode: String] = [:]

    private let exams: any ExamRepository
    private let schedule: any ScheduleRepository
    private let clock: any DateProvider
    private let calendar: Calendar
    private var observer: Task<Void, Never>?

    public init(exams: any ExamRepository, schedule: any ScheduleRepository, clock: any DateProvider, calendar: Calendar) {
        self.exams = exams
        self.schedule = schedule
        self.clock = clock
        self.calendar = calendar
    }

    public func start() async {
        if let value = await schedule.schedule().value {
            courseTitles = Dictionary(value.sections.map { ($0.course.code, $0.course.title) }, uniquingKeysWith: { a, _ in a })
        }
        apply(await exams.exams())
        guard observer == nil else { return }
        let exams = exams
        observer = Task { [weak self] in for await list in exams.examUpdates() { self?.apply(list) } }
    }

    public func stop() { observer?.cancel(); observer = nil }

    public func title(for code: CourseCode) -> String { courseTitles[code] ?? code.rawValue }

    public var isAllDone: Bool { upcoming.isEmpty && !past.isEmpty }

    public var rescheduledCount: Int { upcoming.flatMap(\.exams).filter(\.isRescheduled).count }

    func startDate(of exam: Exam) -> Date? {
        calendar.date(from: exam.date).map { $0.addingTimeInterval(TimeInterval(exam.start.minutes * 60)) }
    }

    func apply(_ list: [Exam]) {
        let now = clock.now
        let withDates = list.compactMap { exam in startDate(of: exam).map { (exam, $0) } }.sorted { $0.1 < $1.1 }
        let future = withDates.filter { $0.1.addingTimeInterval(TimeInterval(($0.0.end.minutes - $0.0.start.minutes) * 60)) > now }
        past = withDates.filter { pair in !future.contains { $0.0.id == pair.0.id } }.map(\.0)
        next = future.first?.0
        nextStart = future.first?.1
        let grouped = Dictionary(grouping: future) { calendar.startOfDay(for: $0.1) }
        upcoming = grouped.keys.sorted().map { DayGroup(date: $0, exams: grouped[$0]!.map(\.0)) }
    }

    /// Days with 3+ exams or overlapping times (should have been resolved by the conflict schedule).
    public func hasConflict(on group: DayGroup) -> Bool {
        if group.exams.count >= 3 { return true }
        for (index, exam) in group.exams.enumerated() where group.exams[(index + 1)...].contains(where: exam.overlaps) {
            return true
        }
        return false
    }
}
