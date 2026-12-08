#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioCore
import UnioDesignSystem
import UnioDomain
import UnioPreviewSupport

public struct ScheduleView: View {
    @State private var model: ScheduleViewModel
    @Namespace private var dayNamespace

    public init(model: ScheduleViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        VStack(spacing: UnioSpacing.sm) {
            Picker(selection: $model.mode) {
                Text("يومي", bundle: .module).tag(ScheduleViewModel.Mode.day)
                Text("أسبوعي", bundle: .module).tag(ScheduleViewModel.Mode.week)
            } label: { EmptyView() }
            .pickerStyle(.segmented)
            .padding(.horizontal, UnioSpacing.md)

            HStack {
                Chip(String(localized: "\(model.totalCreditHours) ساعة", bundle: .module), symbol: .booksVerticalFill)
                if !model.clashes.isEmpty {
                    Chip(String(localized: "تعارض في الجدول", bundle: .module), symbol: .exclamationmarkTriangleFill, tint: UnioColor.danger)
                }
                Spacer()
            }
            .padding(.horizontal, UnioSpacing.md)

            if model.isStale {
                StatusBanner(.stale, text: String(localized: "الجدول قد يكون قديماً", bundle: .module)).padding(.horizontal, UnioSpacing.md)
            }

            Group {
                if model.isLoading {
                    VStack { ForEach(0..<4, id: \.self) { _ in SkeletonBlock() } }.padding(UnioSpacing.md)
                } else if model.schedule == nil {
                    EmptyStateView("ما فيه جدول بعد", message: "سجّل دخول SIS عشان نجيب جدولك", symbol: .calendarBadgeExclamationmark, bundle: .module)
                } else {
                    switch model.mode {
                    case .day: dayView
                    case .week: WeekGridView(model: model)
                    }
                }
            }
            .animation(UnioMotion.smooth, value: model.mode)
        }
        .background(UnioBackground())
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    private var dayView: some View {
        VStack(spacing: UnioSpacing.sm) {
            HStack(spacing: 6) {
                ForEach(model.visibleDays, id: \.self) { day in
                    let selected = day == model.selectedDay
                    Button {
                        withAnimation(UnioMotion.snappy) { model.selectedDay = day }
                    } label: {
                        Text(day.shortName)
                            .font(UnioFont.caption.bold())
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? .white : UnioColor.textPrimary)
                            .background {
                                if selected {
                                    Capsule().fill(UnioColor.brand).matchedGeometryEffect(id: "day", in: dayNamespace)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: model.selectedDay)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(4)
            .unioGlass(cornerRadius: 28)
            .padding(.horizontal, UnioSpacing.md)

            ScrollView {
                let meetings = model.meetings(on: model.selectedDay)
                if meetings.isEmpty {
                    EmptyStateView("يوم فاضي", message: "ما عندك محاضرات هذا اليوم", symbol: .cupAndSaucerFill, bundle: .module)
                } else {
                    VStack(spacing: UnioSpacing.sm) {
                        ForEach(meetings) { meeting in
                            MeetingRow(meeting: meeting, section: model.section(for: meeting.courseCode))
                                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                        }
                    }
                    .padding(UnioSpacing.md)
                }
            }
        }
    }
}

struct MeetingRow: View {
    let meeting: ClassMeeting
    let section: UnioDomain.Section?

    var body: some View {
        HStack(alignment: .top, spacing: UnioSpacing.md) {
            VStack(alignment: .leading) {
                Text(meeting.start.description).font(UnioFont.headline.monospacedDigit())
                Text(meeting.end.description).font(UnioFont.caption.monospacedDigit()).foregroundStyle(UnioColor.textSecondary)
            }
            .frame(width: 56, alignment: .leading)
            RoundedRectangle(cornerRadius: 2).fill(UnioColor.course(meeting.courseCode.rawValue)).frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(section?.course.title ?? meeting.courseCode.rawValue).font(UnioFont.headline)
                Text(meeting.courseCode.rawValue + (section?.sectionNumber.map { " · ش \($0)" } ?? ""))
                    .font(UnioFont.caption.monospaced()).foregroundStyle(UnioColor.textSecondary)
                HStack(spacing: UnioSpacing.sm) {
                    if case .online = meeting.mode {
                        Chip(String(localized: "أونلاين", bundle: .module), symbol: .videoFill, tint: UnioColor.violet)
                    } else if let room = meeting.room {
                        Chip(room, symbol: .mappinAndEllipse)
                    }
                    if let instructor = meeting.instructor {
                        Text(instructor).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(UnioSpacing.md)
        .unioGlass(cornerRadius: UnioRadius.lg)
        .accessibilityElement(children: .combine)
    }
}

/// Weekly time grid. Columns follow the layout direction (Sunday on the right in Arabic).
struct WeekGridView: View {
    let model: ScheduleViewModel
    private let hourHeight: CGFloat = 56

    var body: some View {
        ScrollView([.vertical]) {
            HStack(alignment: .top, spacing: 2) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 28)
                    ForEach(Array(model.gridHours), id: \.self) { hour in
                        Text(String(format: "%02d", hour)).font(.caption2.monospacedDigit())
                            .foregroundStyle(UnioColor.textSecondary)
                            .frame(width: 24, height: hourHeight, alignment: .top)
                    }
                }
                ForEach(model.visibleDays, id: \.self) { day in
                    VStack(spacing: 0) {
                        Text(day.shortName).font(UnioFont.caption.bold()).frame(height: 28)
                        ZStack(alignment: .top) {
                            VStack(spacing: 0) {
                                ForEach(Array(model.gridHours), id: \.self) { _ in
                                    Rectangle().fill(UnioColor.textSecondary.opacity(0.08)).frame(height: 1)
                                    Spacer().frame(height: hourHeight - 1)
                                }
                            }
                            ForEach(model.meetings(on: day)) { meeting in
                                block(meeting)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(UnioSpacing.sm)
        }
    }

    private func block(_ meeting: ClassMeeting) -> some View {
        let startOffset = CGFloat(meeting.start.minutes - model.gridHours.lowerBound * 60) / 60 * hourHeight
        let height = max(CGFloat(meeting.end.minutes - meeting.start.minutes) / 60 * hourHeight - 2, 24)
        let color = UnioColor.course(meeting.courseCode.rawValue)
        return VStack(alignment: .leading, spacing: 2) {
            Text(meeting.courseCode.rawValue).font(.caption2.bold())
            if case .online = meeting.mode { Image(systemSymbol: .videoFill).font(.caption2) }
            else { Text(meeting.room ?? "").font(.caption2).lineLimit(1) }
        }
        .padding(4)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .offset(y: startOffset)
        .accessibilityElement(children: .combine)
    }
}

extension Weekday {
    var shortName: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.current
        return calendar.shortWeekdaySymbols[rawValue - 1]
    }
}

@MainActor
private func previewModel(mode: ScheduleViewModel.Mode) -> ScheduleViewModel {
    let calendar = UniversityCalendar.gregorian
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
    let model = ScheduleViewModel(repository: MockScheduleRepository(), clock: FixedDateProvider(now), calendar: calendar)
    model.mode = mode
    return model
}

#Preview("الجدول — يومي") {
    ScheduleView(model: previewModel(mode: .day)).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar"))
}

#Preview("الجدول — أسبوعي داكن") {
    ScheduleView(model: previewModel(mode: .week)).preferredColorScheme(.dark).environment(\.layoutDirection, .rightToLeft)
}
#endif
