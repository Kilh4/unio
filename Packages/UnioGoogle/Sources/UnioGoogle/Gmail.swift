import Foundation
import UnioDomain

/// Gmail API DTOs (only the fields we read).
public struct GmailMessageList: Decodable, Sendable {
    public struct Ref: Decodable, Sendable { public let id: String; public let threadId: String? }
    public let messages: [Ref]?
    public let nextPageToken: String?
}

public struct GmailMessage: Decodable, Sendable {
    public struct Header: Decodable, Sendable { public let name: String; public let value: String }
    public struct Body: Decodable, Sendable { public let data: String?; public let size: Int? }
    public struct Part: Decodable, Sendable {
        public let mimeType: String?
        public let headers: [Header]?
        public let body: Body?
        public let parts: [Part]?
    }
    public let id: String
    public let threadId: String?
    public let labelIds: [String]?
    public let snippet: String?
    public let internalDate: String?
    public let payload: Part?
}

/// Reads recent university mail. Content stays on the device: nothing is sent to any AI service.
public struct GmailService: Sendable {
    public static let base = URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/")!
    /// Default query: recent inbox mail, without promotions/social noise.
    public static let defaultQuery = "in:inbox newer_than:30d -category:promotions -category:social"

    private let api: GoogleAPIClient

    public init(api: GoogleAPIClient) { self.api = api }

    public func recentMessageIDs(query: String = defaultQuery, max: Int = 50) async throws -> [String] {
        let url = Self.base.appendingPathComponent("messages").with([("q", query), ("maxResults", String(max))])
        return try await api.get(GmailMessageList.self, url).messages?.map(\.id) ?? []
    }

    public func message(id: String) async throws -> GmailMessage {
        let url = Self.base.appendingPathComponent("messages").appendingPathComponent(id).with([("format", "full")])
        return try await api.get(GmailMessage.self, url)
    }

    /// Fetches only messages not already stored, oldest first.
    public func fetchNew(excluding known: Set<String>, query: String = defaultQuery) async throws -> [Announcement] {
        let ids = try await recentMessageIDs(query: query).filter { !known.contains($0) }
        var result: [Announcement] = []
        for id in ids.reversed() {
            if let mapped = GmailMapper.announcement(from: try await message(id: id)) { result.append(mapped) }
        }
        return result
    }
}

public enum GmailMapper {
    public static func announcement(from message: GmailMessage) -> Announcement? {
        guard let payload = message.payload else { return nil }
        let headers = payload.headers ?? []
        func header(_ name: String) -> String? { headers.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value }
        let subject = header("Subject") ?? "(بدون عنوان)"
        let date = message.internalDate.flatMap(Double.init).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date(timeIntervalSince1970: 0)
        let body = bodyText(payload) ?? message.snippet ?? ""
        return Announcement(
            id: "gmail-\(message.id)", source: .email, sender: header("From").map(displayName),
            title: subject, body: body, receivedAt: date,
            isRead: !(message.labelIds ?? []).contains("UNREAD"),
            originalLink: URL(string: "https://mail.google.com/mail/u/0/#all/\(message.id)"))
    }

    /// `"Dr. Ali <ali@x.edu>"` → `"Dr. Ali"`.
    static func displayName(_ from: String) -> String {
        if let lt = from.firstIndex(of: "<") {
            let name = from[..<lt].trimmingCharacters(in: CharacterSet(charactersIn: " \""))
            if !name.isEmpty { return name }
        }
        return from.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
    }

    /// Prefers text/plain; falls back to stripped text/html.
    static func bodyText(_ part: GmailMessage.Part) -> String? {
        if let plain = find(part, mime: "text/plain") { return plain }
        if let html = find(part, mime: "text/html") { return HTMLText.strip(html) }
        return nil
    }

    private static func find(_ part: GmailMessage.Part, mime: String) -> String? {
        if part.mimeType == mime, let data = part.body?.data, let decoded = Data(base64URLEncoded: data) {
            return String(decoding: decoded, as: UTF8.self)
        }
        for child in part.parts ?? [] { if let found = find(child, mime: mime) { return found } }
        return nil
    }
}

enum HTMLText {
    static func strip(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "(?is)<(script|style)[^>]*>.*?</\\1>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</div>|</li>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, char) in ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"] {
            text = text.replacingOccurrences(of: entity, with: char)
        }
        text = text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\n\\s*\\n+", with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
