#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioCore
import UnioDesignSystem
import UnioDomain
import UnioPreviewSupport

public struct ExamsView: View {
    @State private var model: ExamsViewModel
    private let onImportPDF: () -> Void

    public init(model: ExamsViewModel, onImportPDF: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.onImportPDF = onImportPDF
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                if let next = model.next, let start = model.nextStart {
                    HeroCard {
                        VStack(alignment: .leading, spacing: UnioSpacing.sm) {
                            Text("الاختبار الجاي", bundle: .module).font(UnioFont.caption).opacity(0.85)
                            Text(model.title(for: next.courseCode)).font(UnioFont.title)
                            CountdownText(to: start).font(UnioFont.number)
                            HStack {
                                Label { Text(start, format: .dateTime.weekday(.wide).day().month()) } icon: { Image(systemSymbol: .calendar) }
                                Label("\(next.start.description)", systemSymbol: .clock)
                                if let room = next.room { Label(room, systemSymbol: .mappinAndEllipse) }
                            }
                            .font(UnioFont.caption)
                        }
                    }
                }
                if model.rescheduledCount > 0 {
                    StatusBanner(.info, text: String(localized: "طبّقنا جدول التعارضات على \(model.rescheduledCount) مقرر", bundle: .module))
                }
                if model.upcoming.isEmpty {
                    if model.isAllDone {
                        EmptyStateView("خلصت اختباراتك 🎉", message: "بالتوفيق في النتائج", symbol: .partyPopperFill, bundle: .module)
                    } else {
                        EmptyStateView("ما فيه جدول اختبارات", message: "أول ما يوصل جدول الاختبارات على إيميلك نحلله، أو استورد ملف PDF الآن",
                                       symbol: .docTextMagnifyingglass, bundle: .module)
                        Button(action: onImportPDF) {
                            Label { Text("استيراد PDF", bundle: .module) } icon: { Image(systemSymbol: .squareAndArrowDown) }
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent).tint(UnioColor.brand)
                    }
                }
                ForEach(model.upcoming) { group in
                    VStack(alignment: .leading, spacing: UnioSpacing.sm) {
                        HStack {
                            Text(group.date, format: .dateTime.weekday(.wide).day().month(.wide)).font(UnioFont.headline)
                            if model.hasConflict(on: group) {
                                Chip(String(localized: "تعارض", bundle: .module), symbol: .exclamationmarkTriangleFill, tint: UnioColor.danger)
                            }
                        }
                        ForEach(group.exams) { exam in ExamRow(exam: exam, title: model.title(for: exam.courseCode)) }
                    }
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .task { await model.start() }
        .onDisappear { model.stop() }
    }
}

struct ExamRow: View {
    let exam: Exam
    let title: String

    var body: some View {
        HStack(spacing: UnioSpacing.md) {
            RoundedRectangle(cornerRadius: 2).fill(UnioColor.course(exam.courseCode.rawValue)).frame(width: 4, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(UnioFont.headline)
                Text("\(exam.start.description) – \(exam.end.description)\(exam.room.map { " · \($0)" } ?? "")")
                    .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
            }
            Spacer()
            if exam.isRescheduled {
                Chip(String(localized: "مُعاد جدولته", bundle: .module), symbol: .arrowTriangle2Circlepath, tint: UnioColor.warning)
            }
        }
        .padding(UnioSpacing.md)
        .unioGlass(cornerRadius: UnioRadius.lg)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private func previewModel(empty: Bool = false) -> ExamsViewModel {
    let calendar = UniversityCalendar.gregorian
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 21))!
    return ExamsViewModel(exams: MockExamRepository(value: empty ? [] : SampleData.exams(relativeTo: now, calendar: calendar)),
                          schedule: MockScheduleRepository(), clock: FixedDateProvider(now), calendar: calendar)
}

#Preview("الاختبارات") {
    ExamsView(model: previewModel()).environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar"))
}

#Preview("الاختبارات — فاضي داكن") {
    ExamsView(model: previewModel(empty: true)).preferredColorScheme(.dark).environment(\.layoutDirection, .rightToLeft)
}
#endif
