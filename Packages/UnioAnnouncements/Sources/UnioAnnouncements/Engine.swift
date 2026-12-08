import Foundation
import UnioDomain

/// Produces a short summary. The default is extractive; on iOS 26 an on-device model may be used.
/// Implementations must never send text off the device.
public protocol AnnouncementSummarizer: Sendable {
    func summarize(title: String, body: String) async -> String?
}

public struct ExtractiveSummarizer: AnnouncementSummarizer {
    public let maxLength: Int
    public init(maxLength: Int = 140) { self.maxLength = maxLength }

    public func summarize(title: String, body: String) async -> String? {
        let greetings = ["السلام عليكم", "مساء الخير", "صباح الخير", "عزيزي الطالب", "عزيزتي الطالبة", "dear student", "dear students", "hello", "hi "]
            .map(ArabicText.normalize)
        let sentences = body
            .replacingOccurrences(of: "\r", with: "")
            .split(whereSeparator: { ".!؟?\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { s in
                s.count > 12 && !greetings.contains(where: { ArabicText.normalize(s).hasPrefix($0) })
            }
        guard let first = sentences.first else { return nil }
        return first.count <= maxLength ? first : String(first.prefix(maxLength - 1)) + "…"
    }
}

/// Classifies, enriches, de-duplicates and ranks announcements from every source.
public struct AnnouncementEngine: Sendable {
    private let classifier: AnnouncementClassifier
    private let summarizer: any AnnouncementSummarizer

    public init(classifier: AnnouncementClassifier = .init(), summarizer: any AnnouncementSummarizer = ExtractiveSummarizer()) {
        self.classifier = classifier
        self.summarizer = summarizer
    }

    public struct Output: Sendable {
        public var announcements: [Announcement]
        public var attendanceWarnings: [AttendanceWarning]
        public var onlineLinks: [CourseCode: URL]
    }

    public func process(_ raw: [Announcement], knownCourses: [CourseCode]) async -> Output {
        var enriched: [Announcement] = []
        var warnings: [AttendanceWarning] = []
        var links: [CourseCode: URL] = [:]
        for var item in raw {
            let result = classifier.classify(title: item.title, body: item.body, knownCourses: knownCourses)
            item.category = result.category
            item.priority = max(item.priority, result.priority)
            item.courseCode = item.courseCode ?? result.courseCode
            if item.summary == nil { item.summary = await summarizer.summarize(title: item.title, body: item.body) }
            if let w = result.attendanceWarning { warnings.append(w) }
            if let link = result.meetLink, let code = item.courseCode { links[code] = link }
            enriched.append(item)
        }
        return Output(announcements: Self.rank(Self.deduplicate(enriched)), attendanceWarnings: warnings, onlineLinks: links)
    }

    /// The same notice often arrives by email and Classroom. Keep one, preferring the higher priority / earliest.
    static func deduplicate(_ items: [Announcement]) -> [Announcement] {
        var kept: [String: Announcement] = [:]
        var order: [String] = []
        for item in items.sorted(by: { $0.receivedAt < $1.receivedAt }) {
            let day = Int(item.receivedAt.timeIntervalSince1970 / 86_400)
            let key = "\(item.courseCode?.rawValue ?? "-")|\(ArabicText.normalize(item.title).filter { !$0.isWhitespace && !$0.isPunctuation })|\(day)"
            if let existing = kept[key] {
                var merged = existing
                merged.priority = max(existing.priority, item.priority)
                merged.isRead = existing.isRead && item.isRead
                kept[key] = merged
            } else {
                kept[key] = item
                order.append(key)
            }
        }
        return order.compactMap { kept[$0] }
    }

    /// Unread urgent first, then by recency.
    static func rank(_ items: [Announcement]) -> [Announcement] {
        items.sorted { a, b in
            let pa = a.isRead ? 0 : a.priority.rawValue + 1
            let pb = b.isRead ? 0 : b.priority.rawValue + 1
            return pa != pb ? pa > pb : a.receivedAt > b.receivedAt
        }
    }
}
