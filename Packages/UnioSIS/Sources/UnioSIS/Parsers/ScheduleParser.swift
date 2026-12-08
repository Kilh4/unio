import Foundation
import SwiftSoup

public struct ScheduleParser: Sendable {
    public let selectors: SISSelectors

    public init(selectors: SISSelectors = .current) { self.selectors = selectors }

    public func parse(html: String) throws -> ParseResult<ScheduleDTO> {
        let document = try SwiftSoup.parse(html)
        try HealthCheck.ensureNotLogin(document, selectors: selectors)
        var warnings: [String] = []

        let dayRows = try document.select(selectors.scheduleDayRows).array()
        let listingRows = try document.select(selectors.scheduleListingRows).array()
        guard !dayRows.isEmpty || !listingRows.isEmpty else {
            throw SISParseError.structureChanged(page: "schedule", missing: selectors.scheduleDayRows)
        }

        var meetings: [ScheduleDTO.Meeting] = []
        for row in dayRows {
            let cells = row.children().array()
            guard cells.count >= 2 else { continue }
            let day = try cells[0].text().trimmed
            for block in try cells[1].select(selectors.scheduleBlockCells).array() {
                let code = try block.select(selectors.scheduleCode).first()?.text().trimmed ?? ""
                let time = try block.select(selectors.scheduleTime).first()?.text().trimmed ?? ""
                let room = try block.select(selectors.scheduleRoom).first()?.text().trimmed ?? ""
                let instructor = Self.instructor(fromBlockText: try block.text())
                if code.isEmpty || time.isEmpty {
                    warnings.append("schedule: incomplete block on \(day)")
                    continue
                }
                meetings.append(.init(day: day, code: code, time: time, room: room, instructor: instructor))
            }
        }

        var listings: [ScheduleDTO.Listing] = []
        for row in listingRows {
            let cells = row.children().array()
            guard cells.count >= 3 else { warnings.append("schedule: short listing row"); continue }
            let code = try cells[0].select("span.engs").first()?.text().trimmed ?? ""
            let full = try cells[0].text().trimmed
            let title = full.components(separatedBy: " - ").dropFirst().joined(separator: " - ").trimmed
            listings.append(.init(code: code, title: title, creditHours: try cells[1].text().trimmed,
                                  sessionID: try cells[2].text().trimmed))
        }

        let total = try document.select("table.listing tfoot td.numbered").first()?.text().trimmed
        return ParseResult(value: ScheduleDTO(studentInfo: try StudentInfoParser.definitionList(document, selectors: selectors),
                                              meetings: meetings, listings: listings, totalCreditHours: total),
                           warnings: warnings)
    }

    /// Block text looks like `ENGL201 08.00 - 09.15 [B1204] Dr. Alpha One`; the instructor follows the room.
    static func instructor(fromBlockText text: String) -> String {
        guard let close = text.lastIndex(of: "]") else { return "" }
        return String(text[text.index(after: close)...])
            .replacingOccurrences(of: "\u{00A0}", with: " ").trimmed
    }
}

public struct SemesterOptionsParser: Sendable {
    public let selectors: SISSelectors
    public init(selectors: SISSelectors = .current) { self.selectors = selectors }

    public func parse(html: String) throws -> ParseResult<[SemesterOptionDTO]> {
        let document = try SwiftSoup.parse(html)
        try HealthCheck.ensureNotLogin(document, selectors: selectors)
        let options = try document.select(selectors.semesterSelect).array().map { option in
            SemesterOptionDTO(value: try option.attr("value"), title: try option.text().trimmed,
                              isSelected: option.hasAttr("selected"))
        }.filter { !$0.value.isEmpty }
        guard !options.isEmpty else {
            throw SISParseError.structureChanged(page: "studentschedule", missing: selectors.semesterSelect)
        }
        return ParseResult(value: options, warnings: [])
    }
}

enum StudentInfoParser {
    static func definitionList(_ document: Document, selectors: SISSelectors) throws -> [String: String] {
        var info: [String: String] = [:]
        for term in try document.select(selectors.studentInfoTerms).array() {
            guard let value = try term.nextElementSibling(), value.tagName() == "dd" else { continue }
            info[try term.text().trimmed] = try value.text().trimmed
        }
        return info
    }
}

enum HealthCheck {
    static func ensureNotLogin(_ document: Document, selectors: SISSelectors) throws {
        if try !document.select(selectors.loginForm).isEmpty() { throw SISParseError.loginPage }
    }
}

extension String {
    var trimmed: String {
        replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
