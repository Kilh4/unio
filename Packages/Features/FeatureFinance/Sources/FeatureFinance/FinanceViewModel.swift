import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class FinanceViewModel {
    public struct Group: Identifiable, Sendable, Equatable {
        public let intake: String
        public let items: [FinancialTransaction]
        public var id: String { intake }
        public var debit: Decimal { items.reduce(0) { $0 + $1.debit } }
        public var credit: Decimal { items.reduce(0) { $0 + $1.credit } }
    }

    public private(set) var summary: FinanceSummary?
    public private(set) var lastUpdated: Date?
    public private(set) var isStale = false

    /// The SIS online payment page. The app never handles payment details; it just opens the university page.
    public static let payOnlineURL = URL(string: "https://sis.alasala.edu.sa/sis/students/onlinepayment")!

    private let repository: any FinanceRepository

    public init(repository: any FinanceRepository) { self.repository = repository }

    public func start() async { apply(await repository.finance()) }

    public func observe() async {
        for await snapshot in repository.financeUpdates() { apply(snapshot) }
    }

    private func apply(_ snapshot: Snapshot<FinanceSummary>) {
        summary = snapshot.value
        lastUpdated = snapshot.lastUpdated
        isStale = snapshot.isStale
    }

    /// Newest intake first; inside each, newest transaction first.
    public var groups: [Group] {
        guard let summary else { return [] }
        var order: [String] = []
        var buckets: [String: [FinancialTransaction]] = [:]
        for t in summary.transactions {
            let key = t.intake ?? "أخرى"
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(t)
        }
        return order.reversed().map { Group(intake: $0, items: buckets[$0]!.reversed()) }
    }

    public var statusText: String {
        guard let summary else { return "ما فيه بيانات مالية بعد" }
        if summary.amountDue > 0 { return "عليك \(Self.format(summary.amountDue))" }
        if summary.creditBalance > 0 { return "لك رصيد \(Self.format(summary.creditBalance))" }
        return "حسابك مسدّد"
    }

    public static func format(_ value: Decimal, currency: String = "SAR") -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = true
        formatter.groupingSize = 3
        let number = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
        return currency == "SAR" ? "\(number) ر.س" : "\(number) \(currency)"
    }
}
