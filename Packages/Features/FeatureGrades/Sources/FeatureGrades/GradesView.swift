#if canImport(SwiftUI)
import Charts
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain
import UnioPreviewSupport

public struct GradesView: View {
    @State private var model: GradesViewModel
    @State private var showCalculator = false

    public init(model: GradesViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                HeroCard {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading) {
                            Text("المعدل التراكمي", bundle: .module).font(UnioFont.caption).opacity(0.85)
                            Text(model.cumulativeGPA.map { String(format: "%.2f", $0) } ?? "—")
                                .font(.system(size: 56, weight: .heavy, design: .rounded)).contentTransition(.numericText())
                            Text("من 4.00", bundle: .module).font(UnioFont.caption).opacity(0.8)
                        }
                        Spacer()
                        if let grade = model.latestGrade {
                            VStack(alignment: .trailing) {
                                Text("آخر درجة", bundle: .module).font(UnioFont.caption).opacity(0.85)
                                Text(grade.letter?.rawValue ?? "").font(UnioFont.title)
                                Text(grade.course.code.rawValue).font(UnioFont.caption.monospaced())
                            }
                        }
                    }
                }
                if model.isNearWarning {
                    StatusBanner(.info, text: String(localized: "معدلك قريب من حد الإنذار — الإرشاد الأكاديمي يقدر يساعدك، وتقدر ترفعه هذا الفصل 💪", bundle: .module))
                }
                if model.history.count > 1 { chart }
                calculatorCard
                ForEach(model.semesters, id: \.title) { semester in
                    VStack(alignment: .leading, spacing: UnioSpacing.xs) {
                        SectionHeader(LocalizedStringKey(semester.title))
                        ForEach(semester.grades) { grade in
                            HStack {
                                Text(grade.course.title).font(UnioFont.body)
                                Spacer()
                                Text("\(grade.course.creditHours)").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                                Text(grade.letter?.rawValue ?? "—").font(UnioFont.headline).frame(width: 36)
                            }
                            .padding(.vertical, 6)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(UnioSpacing.md)
                    .unioGlass(cornerRadius: UnioRadius.lg)
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .task { await model.start() }
    }

    private var chart: some View {
        UnioCard {
            SectionHeader("تطوّر المعدل", symbol: .chartLineUptrendXyaxis, bundle: .module)
            Chart(model.history) { record in
                LineMark(x: .value("Semester", record.semesterTitle), y: .value("Cumulative", record.cumulative.gpa))
                    .foregroundStyle(UnioColor.brand).interpolationMethod(.catmullRom).symbol(.circle)
                BarMark(x: .value("Semester", record.semesterTitle), y: .value("Semester GPA", record.semester.gpa))
                    .foregroundStyle(UnioColor.violet.opacity(0.25))
            }
            .chartYScale(domain: 0...4)
            .frame(height: 180)
        }
    }

    private var calculatorCard: some View {
        UnioCard {
            DisclosureGroup(isExpanded: $showCalculator.animation(UnioMotion.smooth)) {
                VStack(spacing: UnioSpacing.sm) {
                    ForEach(model.planned) { course in
                        HStack {
                            Text(course.title).font(UnioFont.body).lineLimit(1)
                            Spacer()
                            Picker(selection: Binding(get: { course.letter }, set: { model.setLetter($0, for: course.code) })) {
                                ForEach(LetterGrade.gradable, id: \.self) { Text($0.rawValue).tag($0) }
                            } label: { Text(course.code.rawValue) }
                            .pickerStyle(.menu)
                        }
                    }
                    Divider()
                    HStack {
                        Text("الفصلي المتوقع", bundle: .module)
                        Spacer()
                        Text(model.projectedSemesterGPA.map { String(format: "%.2f", $0) } ?? "—").font(UnioFont.headline)
                    }
                    HStack {
                        Text("التراكمي المتوقع", bundle: .module)
                        Spacer()
                        Text(model.projectedCumulativeGPA.map { String(format: "%.2f", $0) } ?? "—")
                            .font(UnioFont.headline).foregroundStyle(UnioColor.brand).contentTransition(.numericText())
                    }
                    Stepper(value: $model.targetGPA, in: 1...4, step: 0.05) {
                        Text("هدفي: \(String(format: "%.2f", model.targetGPA)) — يحتاج \(model.requiredGradeForTarget?.rawValue ?? "غير ممكن")", bundle: .module)
                            .font(UnioFont.caption)
                    }
                }
                .padding(.top, UnioSpacing.sm)
            } label: {
                Label { Text("حاسبة المعدل: لو جبت كذا…", bundle: .module).font(UnioFont.headline) } icon: { Image(systemSymbol: .function) }
            }
        }
    }
}

#Preview("الدرجات") {
    GradesView(model: GradesViewModel(transcript: MockTranscriptRepository(), schedule: MockScheduleRepository()))
        .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar"))
}
#endif
