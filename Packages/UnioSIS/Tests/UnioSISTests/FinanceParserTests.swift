import Foundation
import Testing
import UnioDomain
@testable import UnioSIS

@Suite("SIS finance v1")
struct FinanceParserTests {
    @Test func statementAndFeeMapToSummary() throws {
        let statement = try FinanceParser().parseStatement(html: ParserContractTests.fixture("statement_v1"))
        #expect(statement.warnings.isEmpty)
        #expect(statement.value.rows.count == 4)
        #expect(statement.value.opening == "0.00")
        #expect(statement.value.closing == "-5,000.00")

        let fee = try FinanceParser().parseFee(html: ParserContractTests.fixture("semesterfee_v1"))
        #expect(fee.value["Tuition Fee"] == "SAR 12,000.00")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let summary = FinanceMapper.summary(statement: statement.value, fee: fee.value, calendar: calendar)
        #expect(summary.warnings.isEmpty)
        let value = summary.value
        #expect(value.transactions.first?.description == "Deposit")
        #expect(value.transactions[1].debit == 12000)
        #expect(value.amountDue == 5000)
        #expect(value.creditBalance == 0)
        #expect(value.fee?.scholarshipPercent == 50)
        #expect(value.fee?.afterScholarship == 6000)
        #expect(value.fee?.currency == "SAR")
        // Balance convention: previous − debit + credit.
        #expect(value.transactions[3].balance == -5000)
    }

    @Test func amounts() {
        #expect(FinanceMapper.amount("-12,000.50") == Decimal(string: "-12000.50"))
        #expect(FinanceMapper.amount("SAR 1,234.00") == 1234)
        #expect(FinanceMapper.amount("") == nil)
    }

    @Test func loginPageIsSessionExpiry() throws {
        #expect(throws: SISParseError.loginPage) {
            try FinanceParser().parseStatement(html: ParserContractTests.fixture("login_page"))
        }
    }
}
