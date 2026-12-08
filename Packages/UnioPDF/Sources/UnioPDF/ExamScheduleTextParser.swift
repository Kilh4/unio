import Foundation
import UnioDomain

/// Parses the text layer of the final-exam / conflict-schedule PDFs line by line.
///
/// The published PDFs are tables; PDFKit returns one row per line in reading order. Each row that contains a
/// course code, a date and a time range becomes an `Exam`. Rows for courses the student isn't registered in
/// are dropped. **Calibrate against a real PDF before trusting** (see docs/SIS_MAP.md, gaps).
public struct ExamScheduleTextParser: Sendable {
    public let source: Exam.Source

    public init(source: Exam.Source) { self.source = source }

    public func parse(text: String, registered: Set<CourseCode>) -> Partial<[Exam]> {
        var exams: [Exam] = []
        var warnings: [String] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = Self.normaliseDigits(rawLine)
            guard let code = Self.firstMatch(Self.codePattern, in: line).map(CourseCode.init),
                  registered.isEmpty || registered.contains(code) else { continue }
            guard let date = Self.date(in: line) else { warnings.append("no date for \(code)"); continue }
            guard let (start, end) = Self.timeRange(in: line) else { warnings.append("no time for \(code)"); continue }
            let section = Self.firstMatch(#"(?i)(?:sec(?:tion)?\.?|شعبة)\s*(\d{1,4})"#, in: line, group: 1)
                .map { String($0.drop { $0 == "0" }) }
            let room = Self.firstMatch(#"(?i)(?:room|hall|قاعة)\s*[:\-]?\s*([A-Z]?\d{2,5}[A-Z]?)"#, in: line, group: 1)
            exams.append(Exam(courseCode: code, section: section, kind: .final, date: date, start: start, end: end,
                              room: room, source: source))
        }
        return Partial(value: exams, warnings: warnings)
    }

    static let codePattern = #"\b([A-Z]{2,4})\s?(\d{3})\b"#

    static func date(in line: String) -> DateComponents? {
        if let match = matchGroups(#"\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})\b"#, in: line),
           let day = Int(match[1]), let month = Int(match[2]), let year = Int(match[3]), year > 2000 {
            return DateComponents(year: year, month: month, day: day)
        }
        if let match = matchGroups(#"\b(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})\b"#, in: line),
           let year = Int(match[1]), let month = Int(match[2]), let day = Int(match[3]) {
            return DateComponents(year: year, month: month, day: day)
        }
        return nil
    }

    static func timeRange(in line: String) -> (TimeOfDay, TimeOfDay)? {
        let pattern = #"(\d{1,2}[:.]\d{2}\s*(?:[AaPp][Mm])?)\s*(?:-|–|to|إلى)\s*(\d{1,2}[:.]\d{2}\s*(?:[AaPp][Mm])?)"#
        guard let match = matchGroups(pattern, in: line),
              var start = TimeOfDay(parsing: match[1]), var end = TimeOfDay(parsing: match[2]) else { return nil }
        // "1:00 - 3:00" without AM/PM in an exam table means afternoon.
        if start.hour < 7, !match[1].uppercased().contains("M") { start = TimeOfDay(minutes: start.minutes + 720) }
        if end.hour < 8, !match[2].uppercased().contains("M") { end = TimeOfDay(minutes: end.minutes + 720) }
        return (start, end)
    }

    static func normaliseDigits(_ text: String) -> String {
        let arabicIndic = Array("٠١٢٣٤٥٦٧٨٩")
        return String(text.map { char in arabicIndic.firstIndex(of: char).map { Character(String($0)) } ?? char })
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    static func firstMatch(_ pattern: String, in text: String, group: Int = 0) -> String? {
        guard let groups = matchGroups(pattern, in: text), groups.count > group else { return nil }
        if group == 0, groups.count >= 3 { return groups[1] + groups[2] }
        return groups[group]
    }

    static func matchGroups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }
}
