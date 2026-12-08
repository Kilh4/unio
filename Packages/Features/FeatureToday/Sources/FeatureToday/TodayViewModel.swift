import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class TodayViewModel {
    public struct Dependencies: Sendable {
        public let schedule: any ScheduleRepository
        public let transcript: any TranscriptRepository
        public let student: any StudentRepository
        public let exams: any ExamRepository
        public let sync: any SyncService
        public let clock: any DateProvider
        public let calendar: Calendar

        public init(schedule: any ScheduleRepository, transcript: any TranscriptRepository, student: any StudentRepository,
                    exams: any ExamRepository, sync: any SyncService, clock: any DateProvider, calendar: Calendar) {
            self.schedule = schedule
            self.transcript = transcript
            self.student = student
            self.exams = exams
            self.sync = sync
            self.clock = clock
            self.calendar = calendar
        }
    }

    public enum Greeting: Equatable, Sendable { case morning, evening }

    public private(set) var firstName: String?
    public private(set) var nextLecture: NextLectureFinder.Result?
    public private(set) var todaysMeetings: [ClassMeeting] = []
    public private(set) var sections: [CourseCode: CourseSection] = [:]
    public private(set) var cumulativeGPA: Double?
    public private(set) var creditHours: Int = 0
    public private(set) var nextExam: Exam?
    public private(set) var isStale = false
    public private(set) var isLoading = true
    public private(set) var isRefreshing = false
    public private(set) var errorMessage: String?
    public private(set) var needsLogin = false

    private let deps: Dependencies
    private var observers: [Task<Void, Never>] = []

    public init(dependencies: Dependencies) { self.deps = dependencies }

    public var greeting: Greeting {
        deps.calendar.component(.hour, from: deps.clock.now) < 12 ? .morning : .evening
    }

    public var now: Date { deps.clock.now }

    public func title(for code: CourseCode) -> String { sections[code]?.course.title ?? code.rawValue }

    /// Days until the next exam (0 = today).
    public var daysToNextExam: Int? {
        guard let exam = nextExam, let date = deps.calendar.date(from: exam.date) else { return nil }
        return deps.calendar.dateComponents([.day], from: deps.calendar.startOfDay(for: deps.clock.now), to: date).day
    }

    public func start() async {
        firstName = await deps.student.student()?.firstName
        apply(schedule: await deps.schedule.schedule())
        apply(transcript: await deps.transcript.transcript())
        apply(exams: await deps.exams.exams())
        isLoading = false
        observe()
        await refresh(force: false)
    }

    public func refresh(force: Bool = true) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let errors = await deps.sync.refreshAll(force: force)
        needsLogin = errors.contains(.sessionExpired)
        errorMessage = errors.first.map(Self.message(for:))
        firstName = await deps.student.student()?.firstName ?? firstName
    }

    public func stop() { observers.forEach { $0.cancel() }; observers.removeAll() }

    private func observe() {
        guard observers.isEmpty else { return }
        let schedule = deps.schedule, transcript = deps.transcript, exams = deps.exams
        observers.append(Task { [weak self] in
            for await snapshot in schedule.scheduleUpdates() { self?.apply(schedule: snapshot) }
        })
        observers.append(Task { [weak self] in
            for await snapshot in transcript.transcriptUpdates() { self?.apply(transcript: snapshot) }
        })
        observers.append(Task { [weak self] in
            for await list in exams.examUpdates() { self?.apply(exams: list) }
        })
    }

    func apply(schedule snapshot: Snapshot<SemesterSchedule>) {
        isStale = snapshot.isStale && snapshot.value != nil
        guard let value = snapshot.value else { return }
        let finder = NextLectureFinder(calendar: deps.calendar)
        nextLecture = finder.next(in: value.meetings, after: deps.clock.now)
        todaysMeetings = finder.meetings(on: deps.clock.now, from: value.meetings)
        sections = Dictionary(value.sections.map { ($0.course.code, $0) }, uniquingKeysWith: { first, _ in first })
        creditHours = value.totalCreditHours
    }

    func apply(transcript snapshot: Snapshot<Transcript>) {
        cumulativeGPA = snapshot.value?.cumulativeGPA
    }

    func apply(exams list: [Exam]) {
        let today = deps.calendar.startOfDay(for: deps.clock.now)
        nextExam = list
            .filter { (deps.calendar.date(from: $0.date) ?? .distantPast) >= today }
            .min { (deps.calendar.date(from: $0.date) ?? .distantFuture, $0.start) < (deps.calendar.date(from: $1.date) ?? .distantFuture, $1.start) }
    }

    /// Human, solution-oriented Arabic error copy.
    public static func message(for error: UnioError) -> String {
        switch error {
        case .sessionExpired: "انتهت جلسة SIS — سجّل دخول بـ Face ID"
        case .offline: "ما فيه اتصال، نعرض آخر بيانات محفوظة"
        case .serverChanged: "موقع الجامعة تغيّر — البيانات المعروضة قد تكون قديمة"
        case .rateLimited: "الخادم مشغول، بنحاول بعد شوي"
        case .unauthorized: "ما عندك صلاحية لهذي الصفحة"
        case .parsing: "صار خطأ في قراءة البيانات — نعرض آخر نسخة"
        case .notConfigured: "سجّل دخول SIS أول"
        case .unknown: "صار خطأ غير متوقع، حاول مرة ثانية"
        }
    }
}
