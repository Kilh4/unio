import SwiftUI
import WidgetKit
import UnioCore
import UnioDesignSystem
import UnioDomain
import UnioPersistence

@main
struct UnioWidgetBundle: WidgetBundle {
    var body: some Widget {
        NextLectureWidget()
        ExamCountdownWidget()
        LectureLiveActivity()
    }
}

// MARK: - Data

struct LectureEntry: TimelineEntry {
    let date: Date
    let next: NextLectureFinder.Result?
    let title: String?
}

enum WidgetData {
    static func database() -> UnioDatabase? {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.unio.ios") else { return nil }
        return try? UnioDatabase.onDisk(at: url.appendingPathComponent("Unio/unio.sqlite"))
    }
}

struct LectureProvider: TimelineProvider {
    func placeholder(in context: Context) -> LectureEntry { LectureEntry(date: .now, next: nil, title: "—") }

    func getSnapshot(in context: Context, completion: @escaping (LectureEntry) -> Void) {
        // WidgetKit's completion handlers are not Sendable; they are safe to call from any thread.
        nonisolated(unsafe) let done = completion
        let fallback = placeholder(in: context)
        Task { done(await entries(from: .now).first ?? fallback) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LectureEntry>) -> Void) {
        nonisolated(unsafe) let done = completion
        Task {
            let list = await entries(from: .now)
            done(Timeline(entries: list, policy: .after(list.last?.date.addingTimeInterval(60) ?? .now.addingTimeInterval(1800))))
        }
    }

    /// One entry now and one at the end of each upcoming meeting today, so the widget advances on its own.
    private func entries(from now: Date) async -> [LectureEntry] {
        guard let schedule = try? await WidgetData.database()?.load(SemesterSchedule.self, key: .schedule)?.value else {
            return [LectureEntry(date: now, next: nil, title: nil)]
        }
        let finder = NextLectureFinder(calendar: UniversityCalendar.gregorian)
        var result: [LectureEntry] = []
        var cursor = now
        for _ in 0..<6 {
            guard let next = finder.next(in: schedule.meetings, after: cursor) else { break }
            result.append(LectureEntry(date: cursor, next: next, title: schedule.section(for: next.meeting.courseCode)?.course.title))
            cursor = next.endDate
        }
        return result.isEmpty ? [LectureEntry(date: now, next: nil, title: nil)] : result
    }
}

// MARK: - Next lecture

struct NextLectureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextLecture", provider: LectureProvider()) { entry in
            NextLectureView(entry: entry).containerBackground(for: .widget) { UnioColor.heroGradient }
        }
        .configurationDisplayName("المحاضرة الجاية")
        .description("الوقت والقاعة أو زر الانضمام")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct NextLectureView: View {
    let entry: LectureEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let next = entry.next {
            switch family {
            case .accessoryInline:
                Text("\(next.meeting.courseCode.rawValue) · \(next.meeting.start.description) · \(next.meeting.room ?? "")")
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Text(entry.title ?? next.meeting.courseCode.rawValue).font(.headline).lineLimit(1)
                    Text(next.startDate, style: .relative)
                    Text(next.meeting.room ?? "").font(.caption)
                }
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Text(next.isOngoing ? "الحالية" : "الجاية").font(.caption2).opacity(0.8)
                    Text(entry.title ?? next.meeting.courseCode.rawValue).font(.headline).lineLimit(2)
                    Spacer(minLength: 0)
                    Text(next.startDate, style: .relative).font(.caption.monospacedDigit())
                    if case .online(let url) = next.meeting.mode, let url {
                        Link(destination: url) {
                            Label("انضم", systemImage: "video.fill").font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 4).background(.white.opacity(0.25), in: Capsule())
                        }
                    } else {
                        Label(next.meeting.room ?? "—", systemImage: "mappin.and.ellipse").font(.title3.bold())
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Text("ما فيه محاضرات قريبة ✨").font(.caption).foregroundStyle(.white)
        }
    }
}

// MARK: - Exam countdown

struct ExamEntry: TimelineEntry {
    let date: Date
    let exam: Exam?
    let start: Date?
}

struct ExamProvider: TimelineProvider {
    func placeholder(in context: Context) -> ExamEntry { ExamEntry(date: .now, exam: nil, start: nil) }

    func getSnapshot(in context: Context, completion: @escaping (ExamEntry) -> Void) {
        nonisolated(unsafe) let done = completion
        Task { done(await entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ExamEntry>) -> Void) {
        nonisolated(unsafe) let done = completion
        Task {
            let entry = await entry()
            done(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
        }
    }

    private func entry() async -> ExamEntry {
        let calendar = UniversityCalendar.gregorian
        let exams = (try? await WidgetData.database()?.load([Exam].self, key: .exams)?.value) ?? []
        let upcoming = exams.compactMap { exam -> (Exam, Date)? in
            guard let day = calendar.date(from: exam.date) else { return nil }
            return (exam, day.addingTimeInterval(TimeInterval(exam.start.minutes * 60)))
        }.filter { $0.1 > .now }.min { $0.1 < $1.1 }
        return ExamEntry(date: .now, exam: upcoming?.0, start: upcoming?.1)
    }
}

struct ExamCountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ExamCountdown", provider: ExamProvider()) { entry in
            VStack(alignment: .leading, spacing: 4) {
                if let exam = entry.exam, let start = entry.start {
                    Text("الاختبار الجاي").font(.caption2).opacity(0.8)
                    Text(exam.courseCode.rawValue).font(.headline)
                    Text(start, style: .relative).font(.title3.bold().monospacedDigit())
                    if let room = exam.room { Text(room).font(.caption) }
                } else {
                    Text("ما فيه اختبارات قريبة").font(.caption)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { LinearGradient(colors: [UnioColor.violet, UnioColor.brandDeep], startPoint: .topLeading, endPoint: .bottomTrailing) }
        }
        .configurationDisplayName("العد التنازلي للاختبار")
        .description("كم باقي على اختبارك الجاي")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}
