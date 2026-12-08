#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioCore
import UnioDesignSystem
import UnioDomain
import UnioPreviewSupport

public struct CoursesView: View {
    @State private var model: CoursesViewModel

    public init(model: CoursesViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: UnioSpacing.sm) {
                ForEach(model.items) { item in
                    NavigationLink(value: item.section.course.code) {
                        CourseRow(item: item, warnAt: model.warnAt, denialAt: model.denialAt)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .navigationDestination(for: CourseCode.self) { code in
            if let item = model.items.first(where: { $0.section.course.code == code }) {
                CourseDetailView(item: item, model: model)
            }
        }
        .task { await model.start() }
    }
}

struct CourseRow: View {
    let item: CoursesViewModel.Item
    let warnAt: Double
    let denialAt: Double

    var body: some View {
        HStack(spacing: UnioSpacing.md) {
            Text(item.section.course.code.subject)
                .font(UnioFont.caption.bold()).foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(UnioColor.course(item.section.course.code.rawValue).gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.section.course.title).font(UnioFont.headline)
                Text("\(item.section.course.code.rawValue) · \(item.section.course.creditHours) س\(item.section.sectionNumber.map { " · ش \($0)" } ?? "")")
                    .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                if let instructor = item.section.instructor { Text(instructor).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if item.isOnline { Image(systemSymbol: .videoFill).foregroundStyle(UnioColor.violet) }
                if item.absencePercent > 0 {
                    Chip("\(String(format: "%.0f", item.absencePercent))%", symbol: .personFillXmark,
                         tint: item.absencePercent >= denialAt ? UnioColor.danger : item.absencePercent >= warnAt ? UnioColor.warning : UnioColor.success)
                }
            }
        }
        .padding(UnioSpacing.md)
        .unioGlass(cornerRadius: UnioRadius.lg)
        .accessibilityElement(children: .combine)
    }
}

struct CourseDetailView: View {
    let item: CoursesViewModel.Item
    let model: CoursesViewModel
    @State private var logged = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                HeroCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.section.course.code.rawValue).font(UnioFont.caption.monospaced()).opacity(0.85)
                        Text(item.section.course.title).font(UnioFont.title)
                        if let instructor = item.section.instructor { Label(instructor, systemSymbol: .personFill).font(UnioFont.caption) }
                    }
                }
                UnioCard {
                    SectionHeader("المواعيد", symbol: .clock, bundle: .module)
                    ForEach(item.meetings) { meeting in
                        HStack {
                            Text(meeting.weekday.localizedName)
                            Spacer()
                            Text("\(meeting.start.description) – \(meeting.end.description)").monospacedDigit()
                            Text(meeting.room ?? "").foregroundStyle(UnioColor.textSecondary)
                        }
                        .font(UnioFont.body)
                    }
                }
                UnioCard {
                    SectionHeader("سجّل حضورك اليوم", symbol: .checklist, bundle: .module)
                    HStack {
                        attendanceButton(.present, "حاضر", .checkmarkCircleFill, UnioColor.success)
                        attendanceButton(.late, "متأخر", .clockBadgeExclamationmark, UnioColor.warning)
                        attendanceButton(.absent, "غائب", .xmarkCircleFill, UnioColor.danger)
                    }
                    Text("نسبة الغياب التقديرية: \(String(format: "%.1f", item.absencePercent))٪ — المرجع الرسمي هو إنذار الجامعة", bundle: .module)
                        .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .navigationTitle(item.section.course.code.rawValue)
        .sensoryFeedback(.success, trigger: logged)
    }

    private func attendanceButton(_ status: AttendanceEntry.Status, _ title: LocalizedStringKey, _ symbol: SFSymbol, _ tint: Color) -> some View {
        Button {
            Task { await model.log(status, for: item.section.course.code); logged += 1 }
        } label: {
            Label { Text(title, bundle: .module) } icon: { Image(systemSymbol: symbol) }
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered).tint(tint)
    }
}

extension Weekday {
    var localizedName: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        return calendar.weekdaySymbols[rawValue - 1]
    }
}

#Preview("مقرراتي") {
    let calendar = UniversityCalendar.gregorian
    return NavigationStack {
        CoursesView(model: CoursesViewModel(schedule: MockScheduleRepository(), attendance: MockAttendanceRepository(),
                                            clock: FixedDateProvider(Date()), calendar: calendar))
    }
    .environment(\.layoutDirection, .rightToLeft)
}
#endif
