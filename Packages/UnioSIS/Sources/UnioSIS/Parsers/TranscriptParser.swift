import Foundation
import SwiftSoup

public struct TranscriptParser: Sendable {
    public let selectors: SISSelectors
    public init(selectors: SISSelectors = .current) { self.selectors = selectors }

    public func parse(html: String) throws -> ParseResult<TranscriptDTO> {
        let document = try SwiftSoup.parse(html)
        try HealthCheck.ensureNotLogin(document, selectors: selectors)
        let tables = try document.select(selectors.transcriptTables).array()
        guard tables.count >= 2 else {
            throw SISParseError.structureChanged(page: "transcript", missing: selectors.transcriptTables)
        }
        var warnings: [String] = []

        // Header block: label / value rows.
        var info: [String: String] = [:]
        for row in try tables[0].select("tr").array() {
            let label = try row.select("td.text-right").first()?.text().trimmed
            let value = try row.select("td.text-left").first()?.text().trimmed
            if let label, let value, !label.isEmpty { info[label] = value }
        }

        var rows: [TranscriptDTO.Row] = []
        var summaries: [TranscriptDTO.Summary] = []
        guard let body = tables[1].children().first(where: { $0.tagName() == "tbody" }) else {
            throw SISParseError.structureChanged(page: "transcript", missing: "tbody")
        }
        for semesterRow in body.children().array() {
            let cells = semesterRow.children().array()
            guard cells.count >= 3,
                  let gradeTable = try cells[0].select("table > tbody").first(),
                  let summaryTable = try cells[2].select("table > tbody").first() else { continue }

            var semesterCode = ""
            for gradeRow in gradeTable.children().array() {
                let tds = gradeRow.children().array()
                guard tds.count == 6 else { continue }
                let values = try tds.map { try $0.text().trimmed }
                semesterCode = values[0].components(separatedBy: " - ").first?.trimmed ?? values[0]
                rows.append(.init(semester: semesterCode, code: values[1], title: values[2], credits: values[3],
                                  letter: values[4], points: values[5]))
            }

            var summary = TranscriptDTO.Summary(semester: semesterCode, semesterValues: [], cumulativeValues: [], standing: nil)
            for summaryRow in summaryTable.children().array() {
                let tds = try summaryRow.children().array().map { try $0.text().trimmed }
                guard let label = tds.first else { continue }
                switch label {
                case "Semester": summary.semesterValues = Array(tds.dropFirst())
                case "Cumulative": summary.cumulativeValues = Array(tds.dropFirst())
                case "Academic Standing": summary.standing = tds.dropFirst().first
                default: break
                }
            }
            if summary.semesterValues.count != 4 || summary.cumulativeValues.count != 4 {
                warnings.append("transcript: incomplete summary for \(semesterCode)")
            }
            summaries.append(summary)
        }
        if rows.isEmpty { warnings.append("transcript: no course rows found") }
        return ParseResult(value: TranscriptDTO(studentInfo: info, rows: rows, summaries: summaries), warnings: warnings)
    }
}
