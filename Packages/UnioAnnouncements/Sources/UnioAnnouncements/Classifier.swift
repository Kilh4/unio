import Foundation
import UnioDomain

/// Rule-based, on-device classifier. Deterministic and explainable; no text leaves the phone.
public struct AnnouncementClassifier: Sendable {
    public struct Result: Sendable, Equatable {
        public var category: AnnouncementCategory
        public var priority: AnnouncementPriority
        public var courseCode: CourseCode?
        public var meetLink: URL?
        public var attendanceWarning: AttendanceWarning?
    }

    /// Ordered: the first matching category wins, so specific ones come first.
    static let rawRules: [(AnnouncementCategory, [String])] = [
        (.academicWarning, ["انذار", "حرمان", "نسبه الغياب", "تجاوز الغياب", "absence warning", "probation", "debarred", "denied entry"]),
        (.cancellation, ["الغاء المحاضره", "الغاء محاضره", "تلغي", "ملغاه", "لا توجد محاضره", "تعليق الدراسه", "cancelled", "canceled", "no class"]),
        (.roomOrTimeChange, ["تغيير القاعه", "تغيير الموعد", "تغيير موعد", "تاجيل", "تقديم موعد", "نقل المحاضره", "room change", "rescheduled", "postponed", "moved to"]),
        (.remoteStudy, ["الدراسه عن بعد", "تحويل الدراسه", "التعليم عن بعد", "remote learning", "distance learning"]),
        (.onlineClass, ["meet.google.com", "zoom.us", "teams.microsoft.com", "محاضره افتراضيه", "اونلاين", "اون لاين", "رابط المحاضره", "online class", "online lecture"]),
        (.exam, ["اختبار", "امتحان", "الميدترم", "النهائي", "كويز", "exam", "midterm", "final", "quiz"]),
        (.grade, ["الدرجات", "درجه", "رصد", "النتيجه", "النتائج", "grade", "marks", "results"]),
        (.assignment, ["واجب", "تكليف", "مشروع", "تسليم", "assignment", "homework", "deadline", "submission", "project"]),
        (.registration, ["التسجيل", "الحذف والاضافه", "حذف واضافه", "الانسحاب", "registration", "add/drop", "withdraw"]),
        (.finance, ["رسوم", "سداد", "فاتوره", "المكافاه", "قسط", "tuition", "fees", "payment", "invoice"]),
        (.event, ["فعاليه", "ورشه عمل", "ورشه", "ملتقى", "حفل", "event", "workshop", "seminar"]),
    ]
    static let rules: [(AnnouncementCategory, [String])] = rawRules.map { rule in (rule.0, rule.1.map(ArabicText.normalize)) }

    static let urgentWords = ["عاجل", "هام جدا", "مهم جدا", "فوري", "urgent", "immediately", "asap"].map(ArabicText.normalize)

    public init() {}

    public func classify(title: String, body: String, knownCourses: [CourseCode]) -> Result {
        let text = ArabicText.normalize(title + "\n" + body)
        let category = Self.rules.first { _, words in words.contains { text.contains($0) } }?.0 ?? .general
        let course = CourseCodeExtractor.find(in: title + " " + body, known: knownCourses)
        let warning = category == .academicWarning ? AttendanceWarning.extract(from: text, course: course) : nil

        var priority: AnnouncementPriority = switch category {
        case .academicWarning, .cancellation, .roomOrTimeChange: .urgent
        case .exam, .grade, .assignment, .onlineClass, .registration, .finance, .remoteStudy: .important
        case .event, .general: .normal
        }
        if Self.urgentWords.contains(where: text.contains) { priority = .urgent }

        return Result(category: category, priority: priority, courseCode: course,
                      meetLink: MeetLinkExtractor.first(in: title + " " + body), attendanceWarning: warning)
    }
}

public enum CourseCodeExtractor {
    private static let pattern = try! NSRegularExpression(pattern: "\\b([A-Za-z]{2,5})\\s?-?\\s?(\\d{3})\\b")

    /// Prefers codes the student is registered in; otherwise returns the first code-shaped token.
    public static func find(in text: String, known: [CourseCode]) -> CourseCode? {
        let range = NSRange(text.startIndex..., in: text)
        let found = pattern.matches(in: text, range: range).compactMap { match -> CourseCode? in
            guard let s = Range(match.range(at: 1), in: text), let n = Range(match.range(at: 2), in: text) else { return nil }
            return CourseCode(String(text[s]) + String(text[n]))
        }
        if let registered = found.first(where: known.contains) { return registered }
        return known.isEmpty ? found.first : nil
    }
}

public enum MeetLinkExtractor {
    private static let pattern = try! NSRegularExpression(
        pattern: "https?://(meet\\.google\\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}|[\\w.-]*zoom\\.us/j/\\d+[^\\s\"<>]*|teams\\.microsoft\\.com/l/meetup-join/[^\\s\"<>]+)",
        options: .caseInsensitive)

    public static func first(in text: String) -> URL? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = pattern.firstMatch(in: text, range: range), let r = Range(match.range, in: text) else { return nil }
        return URL(string: String(text[r]))
    }
}

/// Attendance warning parsed from university emails (the SIS has no attendance page).
public struct AttendanceWarning: Sendable, Equatable, Codable {
    public enum Level: String, Sendable, Codable { case warning, denial }
    public let courseCode: CourseCode?
    public let percent: Double?
    public let level: Level

    static let percentPattern = try! NSRegularExpression(pattern: "(\\d{1,2}(?:\\.\\d+)?)\\s?%|%\\s?(\\d{1,2}(?:\\.\\d+)?)")

    static func extract(from normalized: String, course: CourseCode?) -> AttendanceWarning {
        let range = NSRange(normalized.startIndex..., in: normalized)
        var percent: Double?
        if let m = percentPattern.firstMatch(in: normalized, range: range) {
            for i in 1...2 where m.range(at: i).location != NSNotFound {
                if let r = Range(m.range(at: i), in: normalized) { percent = Double(normalized[r]) }
            }
        }
        let denial = ["حرمان", "محروم", "debarred", "denied"].contains(where: normalized.contains)
            || (percent ?? 0) >= 25
        return AttendanceWarning(courseCode: course, percent: percent, level: denial ? .denial : .warning)
    }
}
