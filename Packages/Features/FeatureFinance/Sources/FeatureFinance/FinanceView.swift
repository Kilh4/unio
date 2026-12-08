#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain

public struct FinanceView: View {
    @State private var model: FinanceViewModel
    @Environment(\.openURL) private var openURL

    public init(model: FinanceViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                if model.isStale, let date = model.lastUpdated {
                    StatusBanner(.stale, text: "آخر تحديث \(date.formatted(.relative(presentation: .named)))")
                }
                HeroCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("الحساب المالي", systemSymbol: .creditcardFill).font(UnioFont.caption).opacity(0.85)
                        Text(model.statusText).font(UnioFont.title).contentTransition(.numericText())
                        if (model.summary?.amountDue ?? 0) > 0 {
                            Button { openURL(FinanceViewModel.payOnlineURL) } label: {
                                Label("الدفع من موقع الجامعة", systemSymbol: .arrowUpRightSquare)
                            }
                            .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(UnioColor.brand)
                        }
                    }
                }
                if let fee = model.summary?.fee {
                    UnioCard {
                        SectionHeader("رسوم الفصل الحالي", symbol: .graduationcapFill, bundle: .module)
                        if let tuition = fee.tuition { row("الرسوم الدراسية", FinanceViewModel.format(tuition, currency: fee.currency)) }
                        if let name = fee.scholarship, !name.isEmpty { row("المنحة", name) }
                        if let percent = fee.scholarshipPercent { row("نسبة المنحة", String(format: "%.0f%%", percent)) }
                        if let after = fee.afterScholarship { row("بعد المنحة", FinanceViewModel.format(after, currency: fee.currency)).bold() }
                    }
                }
                ForEach(model.groups) { group in
                    UnioCard {
                        HStack {
                            Text(group.intake).font(UnioFont.headline)
                            Spacer()
                            Text("−\(FinanceViewModel.format(group.debit))").font(UnioFont.caption).foregroundStyle(UnioColor.danger)
                            Text("+\(FinanceViewModel.format(group.credit))").font(UnioFont.caption).foregroundStyle(UnioColor.success)
                        }
                        ForEach(group.items) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.description).font(UnioFont.body)
                                    Text(item.date, format: .dateTime.day().month().year()).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                                }
                                Spacer()
                                if item.debit > 0 {
                                    Text("−\(FinanceViewModel.format(item.debit))").foregroundStyle(UnioColor.danger).monospacedDigit()
                                } else if item.credit > 0 {
                                    Text("+\(FinanceViewModel.format(item.credit))").foregroundStyle(UnioColor.success).monospacedDigit()
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if model.summary == nil {
                    EmptyStateView("ما فيه بيانات مالية", message: "بتظهر هنا بعد أول مزامنة مع موقع الجامعة.", symbol: .creditcard, bundle: .module)
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .task { await model.start() }
        .task { await model.observe() }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack { Text(label).foregroundStyle(UnioColor.textSecondary); Spacer(); Text(value).monospacedDigit() }
            .font(UnioFont.body)
    }
}
#endif
