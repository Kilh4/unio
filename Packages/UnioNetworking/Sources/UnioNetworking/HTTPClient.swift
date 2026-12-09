import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UnioCore

public struct HTTPRequest: Sendable, Hashable {
    public enum Method: String, Sendable { case get = "GET", post = "POST", patch = "PATCH", delete = "DELETE" }
    public var url: URL
    public var method: Method
    public var headers: [String: String]
    public var body: Data?
    /// Coalescing key for identical in-flight requests.
    public var cacheKey: String { "\(method.rawValue) \(url.absoluteString)" }

    public init(url: URL, method: Method = .get, headers: [String: String] = [:], body: Data? = nil) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }

    /// Form-encoded POST: read-only filter forms (e.g. selecting a semester) and the user-initiated SIS login.
    public static func form(url: URL, fields: [(String, String)]) -> HTTPRequest {
        let body = Data(formEncoded(fields).utf8)
        return HTTPRequest(url: url, method: .post,
                           headers: ["Content-Type": "application/x-www-form-urlencoded",
                                     "X-Requested-With": "XMLHttpRequest"],
                           body: body)
    }

    /// `application/x-www-form-urlencoded` body. URLComponents leaves `+` (and `;`, `/`, `?`) unescaped, and a server
    /// reads a bare `+` as a space, so a password such as `a+b` would arrive as `a b`. Only RFC 3986 unreserved
    /// characters stay literal here.
    public static func formEncoded(_ fields: [(String, String)]) -> String {
        var unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        unreserved.insert(charactersIn: "-._~")
        func escape(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "" }
        return fields.map { "\(escape($0.0))=\(escape($0.1))" }.joined(separator: "&")
    }
}

public struct HTTPResponse: Sendable {
    public let status: Int
    public let finalURL: URL?
    public let headers: [String: String]
    public let body: Data

    public init(status: Int, finalURL: URL?, headers: [String: String], body: Data) {
        self.status = status
        self.finalURL = finalURL
        self.headers = headers
        self.body = body
    }

    public var text: String { String(decoding: body, as: UTF8.self) }
}

public enum NetworkError: Error, Sendable, Equatable {
    case hostNotAllowed(String)
    case sessionExpired
    case offline
    case rateLimited
    case http(status: Int)
    case transport(String)
}

public protocol HTTPClient: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// Hosts the app may ever talk to. Anything else is rejected before leaving the device.
public struct HostAllowlist: Sendable {
    public let hosts: Set<String>

    public init(hosts: Set<String>) { self.hosts = hosts }

    public static let sisOnly = HostAllowlist(hosts: ["sis.alasala.edu.sa"])
    /// Google APIs only (used by a separate, cookie-less session).
    public static let googleOnly = HostAllowlist(hosts: [
        "gmail.googleapis.com", "classroom.googleapis.com", "oauth2.googleapis.com",
    ])
    public static let sisAndGoogle = HostAllowlist(hosts: [
        "sis.alasala.edu.sa", "gmail.googleapis.com", "classroom.googleapis.com",
        "www.googleapis.com", "oauth2.googleapis.com", "accounts.google.com",
    ])

    public func check(_ url: URL) throws {
        guard url.scheme == "https", let host = url.host?.lowercased(), hosts.contains(host) else {
            throw NetworkError.hostNotAllowed(url.host ?? "?")
        }
    }
}

/// Detects Moodle's redirect to the login page, i.e. an expired session.
public enum SessionExpiryDetector {
    public static func isLoginRedirect(_ response: HTTPResponse) -> Bool {
        if let url = response.finalURL, url.path.hasPrefix("/login/index.php") { return true }
        if (300..<400).contains(response.status),
           let location = response.headers.first(where: { $0.key.lowercased() == "location" })?.value,
           location.contains("/login/index.php") { return true }
        return false
    }
}
