import Foundation
import SwiftSoup
import UnioDomain

/// Selectors for the finance pages (verified against the live markup on 2026-12-09, counts only).
public struct SISFinanceSelectors: Sendable {
    /// GET with `from_date` / `to_date` as dd-mm-yyyy. Same data the page's own "Print" button loads.
    public let statementPrintPath: String
    public let feePath: String
    public let statementRows: String
    public let feeTerms: String

    public static let v1 = SISFinanceSelectors(
        statementPrintPath: "/sis/students/printstatement/",
        feePath: "/sis/students/cursemesterfee",
        statementRows: "table.listing tr",
        feeTerms: "dl.list-side-by-side > dt")
}

public struct StatementDTO: Sendable, Equatable {
    public struct Row: Sendable, Equatable {
        public let date: String, intake: String, remarks: String, debit: String, credit: String, balance: String
    }
    public var opening: String?
    public var rows: [Row] = []
    public var closing: String?
}

public struct FinanceParser: Sendable {
    let selectors: SISFinanceSelectors
    let sis: SISSelectors

    public init(selectors: SISFinanceSelectors = .v1, sis: SISSelectors = .current) {
        self.selectors = selectors
        self.sis = sis
    }

    public func parseStatement(html: String) throws -> ParseResult<StatementDTO> {
        let document = try SwiftSoup.parse(html)
        try HealthCheck.ensureNotLogin(document, selectors: sis)
        var dto = StatementDTO()
        var warnings: [String] = []
        let rows = try document.select(selectors.statementRows).array()
        for row in rows {
            let cells = try row.children().array().filter { $0.tagName() == "td" }.map { try $0.text().trimmed }
            if cells.count == 6 {
                if cells[0].isEmpty && cells[3].isEmpty && cells[4].isEmpty {
                    dto.opening = cells[5]
                } else {
                    dto.rows.append(.init(date: cells[0], intake: cells[1], remarks: cells[2], debit: cells[3], credit: cells[4], balance: cells[5]))
                }
            } else if cells.count >= 2, let last = cells.last, cells.dropLast().contains(where: { $0.hasSuffix(":") }) {
                dto.closing = last
            } else if !cells.isEmpty {
                warnings.append("statement: unexpected row with \(cells.count) cells")
            }
        }
        if rows.isEmpty, try document.select("table.listing").isEmpty() {
            // An empty date range has no listing at all; only treat as a change if the print table is missing too.
            if try document.select("table.print-table").isEmpty() {
                throw SISParseError.structureChanged(page: "financial statement", missing: selectors.statementRows)
            }
        }
        return ParseResult(value: dto, warnings: warnings)
    }

    public func parseFee(html: String) throws -> ParseResult<[String: String]> {
        let document = try SwiftSoup.parse(html)
        try HealthCheck.ensureNotLogin(document, selectors: sis)
        var info: [String: String] = [:]
        for term in try document.select(selectors.feeTerms).array() {
            guard let value = try term.nextElementSibling(), value.tagName() == "dd" else { continue }
            info[try term.text().trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ":"))] = try value.text().trimmed
        }
        return ParseResult(value: info, warnings: info["Tuition Fee"] == nil ? ["fee: Tuition Fee not found"] : [])
    }
}

public enum FinanceMapper {
    static let posix = Locale(identifier: "en_US_POSIX")

    /// "1,234.50" / "-12,000.00" / "SAR 1,234.50" → Decimal.
    public static func amount(_ raw: String) -> Decimal? {
        let cleaned = raw.replacingOccurrences(of: ",", with: "")
            .components(separatedBy: CharacterSet(charactersIn: "-0123456789.").inverted).joined()
        guard !cleaned.isEmpty, cleaned != "-" else { return nil }
        return Decimal(string: cleaned, locale: posix)
    }

    public static func summary(statement: StatementDTO, fee: [String: String]?, calendar: Calendar) -> Partial<FinanceSummary> {
        var warnings: [String] = []
        let transactions: [FinancialTransaction] = statement.rows.enumerated().compactMap { index, row in
            let parts = row.date.split(separator: "/").compactMap { Int($0) }
            guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[2], month: parts[1], day: parts[0])) else {
                warnings.append("statement: bad date in row \(index)")
                return nil
            }
            let kind = row.remarks.split(separator: "|").first.map { String($0).trimmed } ?? row.remarks
            return FinancialTransaction(id: "\(row.date)-\(index)", date: date, description: kind,
                                        debit: amount(row.debit) ?? 0, credit: amount(row.credit) ?? 0,
                                        balance: amount(row.balance), intake: row.intake.isEmpty ? nil : row.intake)
        }
        var semesterFee: SemesterFee?
        if let fee {
            let tuitionRaw = fee["Tuition Fee"] ?? ""
            let currency = tuitionRaw.split(separator: " ").first.map(String.init).flatMap { $0.allSatisfy(\.isLetter) ? $0 : nil } ?? "SAR"
            semesterFee = SemesterFee(
                tuition: amount(tuitionRaw), scholarship: fee["Student Scholarship"],
                scholarshipPercent: fee["Scholarship Percentage"].flatMap { Double($0.replacingOccurrences(of: "%", with: "").trimmed) },
                afterScholarship: fee["After Scholarship"].flatMap(amount), currency: currency)
        }
        return Partial(value: FinanceSummary(fee: semesterFee, transactions: transactions,
                                             openingBalance: statement.opening.flatMap(amount) ?? 0,
                                             closingBalance: statement.closing.flatMap(amount)),
                       warnings: warnings)
    }
}
