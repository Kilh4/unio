#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain
import UnioPreviewSupport
import UnioCore

public struct TodayView: View {
    @State private var model: TodayViewModel
    private let onJoin: (URL) -> Void
    private let onLogin: () -> Void
    @Environment(\.openURL) private var openURL

    public init(model: TodayViewModel, onJoin: @escaping (URL) -> Void = { _ in }, onLogin: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.onJoin = onJoin
        self.onLogin = onLogin
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                header
                if let message = model.errorMessage {
                    StatusBanner(.error, text: message, actionTitle: model.needsLogin ? String(localized: "دخول", bundle: .module) : nil,
                                 action: model.needsLogin ? onLogin : nil)
                } else if model.isStale {
                    StatusBanner(.stale, text: String(localized: "البيانات قد تكون قديمة", bundle: .module),
                                 actionTitle: String(localized: "تحديث", bundle: .module)) { Task { await model.refresh() } }
                }
                if model.isLoading {
                    SkeletonBlock(height: 180)
                    SkeletonBlock(height: 100)
                } else {
                    nextLectureCard
                    stats
                    todayStrip
                    examCard
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .refreshable { await model.refresh() }
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.now, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
            (greetingText + Text(verbatim: model.firstName.map { "، \($0)" } ?? ""))
                .font(UnioFont.hero)
        }
        .foregroundStyle(UnioColor.textPrimary)
        .accessibilityElement(children: .combine)
    }

    private var greetingText: Text {
        switch model.greeting {
        case .morning: Text("صباح الخير", bundle: .module)
        case .evening: Text("مساء الخير", bundle: .module)
        }
    }

    @ViewBuilder
    private var nextLectureCard: some View {
        if let next = model.nextLecture {
            HeroCard {
                VStack(alignment: .leading, spacing: UnioSpacing.sm) {
                    HStack {
                        Text(next.isOngoing ? "المحاضرة الحالية" : "المحاضرة الجاية", bundle: .module)
                            .font(UnioFont.caption).opacity(0.85)
                        Spacer()
                        CountdownText(to: next.isOngoing ? next.endDate : next.startDate)
                            .font(UnioFont.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(.white.opacity(0.18), in: Capsule())
                    }
                    Text(model.title(for: next.meeting.courseCode)).font(UnioFont.title).lineLimit(2)
                    Text(next.meeting.courseCode.rawValue).font(UnioFont.caption.monospaced()).opacity(0.8)
                    HStack(spacing: UnioSpacing.md) {
                        Label("\(next.meeting.start.description) – \(next.meeting.end.description)", systemSymbol: .clock)
                        if case .inPerson = next.meeting.mode, let room = next.meeting.room {
                            Label(room, systemSymbol: .mappinAndEllipse).font(UnioFont.headline)
                        }
                    }
                    .font(UnioFont.caption)
                    if let instructor = next.meeting.instructor {
                        Label(instructor, systemSymbol: .personFill).font(UnioFont.caption).opacity(0.9)
                    }
                    if case .online(let url) = next.meeting.mode {
                        if let url {
                            JoinButton("انضم الآن", bundle: .module) { onJoin(url) }
                        } else {
                            Chip(String(localized: "بانتظار الرابط من المحاضر", bundle: .module), symbol: .hourglass, tint: .white)
                        }
                    }
                }
            }
            .transition(.scale(scale: 0.96).combined(with: .opacity))
        } else {
            UnioCard {
                EmptyStateView("ما عندك محاضرات قريبة", message: "استمتع بوقتك ✨", symbol: .sunMaxFill, bundle: .module)
            }
        }
    }

    private var stats: some View {
        HStack(spacing: UnioSpacing.sm) {
            StatTile(value: model.cumulativeGPA.map { String(format: "%.2f", $0) } ?? "—",
                     caption: String(localized: "المعدل التراكمي", bundle: .module), symbol: .graduationcapFill)
            StatTile(value: "\(model.creditHours)", caption: String(localized: "ساعة مسجلة", bundle: .module),
                     symbol: .booksVerticalFill, tint: UnioColor.violet)
            StatTile(value: model.daysToNextExam.map { "\($0)" } ?? "—",
                     caption: String(localized: "يوم للاختبار", bundle: .module), symbol: .pencilAndListClipboard, tint: UnioColor.accent)
        }
    }

    @ViewBuilder
    private var todayStrip: some View {
        if !model.todaysMeetings.isEmpty {
            VStack(alignment: .leading, spacing: UnioSpacing.sm) {
                SectionHeader("محاضرات اليوم", symbol: .calendar, bundle: .module)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: UnioSpacing.sm) {
                        ForEach(model.todaysMeetings) { meeting in
                            MeetingPill(meeting: meeting, title: model.title(for: meeting.courseCode))
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder
    private var examCard: some View {
        if let exam = model.nextExam {
            UnioCard {
                HStack(spacing: UnioSpacing.md) {
                    Image(systemSymbol: .pencilAndListClipboard).font(.title2).foregroundStyle(UnioColor.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("أقرب اختبار", bundle: .module).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                        Text(model.title(for: exam.courseCode)).font(UnioFont.headline)
                        Text("\(exam.start.description) · \(exam.room ?? "")").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                    }
                    Spacer()
                    if exam.isRescheduled { Chip(String(localized: "مُعاد جدولته", bundle: .module), symbol: .arrowTriangle2Circlepath, tint: UnioColor.warning) }
                }
            }
        }
    }
}

struct MeetingPill: View {
    let meeting: ClassMeeting
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule().fill(UnioColor.course(meeting.courseCode.rawValue)).frame(width: 28, height: 4)
            Text(meeting.start.description).font(UnioFont.headline.monospacedDigit())
            Text(title).font(UnioFont.caption).lineLimit(1)
            HStack(spacing: 4) {
                if case .online = meeting.mode {
                    Image(systemSymbol: .videoFill)
                    Text("أونلاين", bundle: .module)
                } else {
                    Image(systemSymbol: .mappinAndEllipse)
                    Text(meeting.room ?? "—")
                }
            }
            .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
        }
        .padding(UnioSpacing.sm)
        .frame(width: 140, alignment: .leading)
        .unioGlass(cornerRadius: UnioRadius.md)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Previews

@MainActor
private func previewModel(hour: Int) -> TodayViewModel {
    let calendar = UniversityCalendar.gregorian
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: hour, minute: 40))!
    return TodayViewModel(dependencies: .init(
        schedule: MockScheduleRepository(), transcript: MockTranscriptRepository(), student: MockStudentRepository(),
        exams: MockExamRepository(value: SampleData.exams(relativeTo: now, calendar: calendar)), sync: MockSyncService(),
        clock: FixedDateProvider(now), calendar: calendar))
}

#Preview("اليوم — فاتح") {
    TodayView(model: previewModel(hour: 7)).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar"))
}

#Preview("اليوم — داكن") {
    TodayView(model: previewModel(hour: 13)).preferredColorScheme(.dark).environment(\.layoutDirection, .rightToLeft)
}

#Preview("Today — English, XL") {
    TodayView(model: previewModel(hour: 9)).environment(\.locale, Locale(identifier: "en")).dynamicTypeSize(.xxxLarge)
}
#endif
