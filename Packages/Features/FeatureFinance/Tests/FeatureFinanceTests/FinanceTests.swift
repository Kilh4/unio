import Foundation
import Testing
@testable import FeatureFinance
import UnioDomain

struct StubFinance: FinanceRepository {
    let value: FinanceSummary?
    func finance() async -> Snapshot<FinanceSummary> { Snapshot(value: value, lastUpdated: nil, isStale: false) }
    func financeUpdates() -> AsyncStream<Snapshot<FinanceSummary>> { AsyncStream { $0.finish() } }
}

@MainActor
@Suite struct FinanceTests {
    @Test func groupsAndStatus() async {
        let d = Date(timeIntervalSince1970: 1_796_900_000)
        let summary = FinanceSummary(fee: nil, transactions: [
            FinancialTransaction(id: "1", date: d, description: "Tuition Fee", debit: 12000, credit: 0, balance: -12000, intake: "First - 2025"),
            FinancialTransaction(id: "2", date: d, description: "Deposit", debit: 0, credit: 7000, balance: -5000, intake: "First - 2025"),
            FinancialTransaction(id: "3", date: d, description: "Tuition Fee", debit: 1500.5, credit: 0, balance: -6500.5, intake: "Second - 2025"),
        ], openingBalance: 0, closingBalance: -6500.5)
        let model = FinanceViewModel(repository: StubFinance(value: summary))
        await model.start()
        #expect(model.groups.map(\.intake) == ["Second - 2025", "First - 2025"])
        #expect(model.groups[1].credit == 7000)
        #expect(model.statusText == "عليك 6,500.50 ر.س")
    }
}
