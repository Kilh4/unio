import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Persists the SIS web session (cookies captured from the WKWebView login) inside the CredentialStore.
public struct SessionCookieVault: Sendable {
    public struct StoredCookie: Codable, Sendable, Equatable {
        public let name: String
        public let value: String
        public let domain: String
        public let path: String
        public let expires: Date?
        public let isSecure: Bool
    }

    private let store: any CredentialStore
    public static let allowedDomain = "sis.alasala.edu.sa"

    public init(store: any CredentialStore) { self.store = store }

    /// Saves only cookies for the SIS host; anything else is dropped.
    public func save(_ cookies: [HTTPCookie]) throws {
        let stored = cookies.filter { Self.isSISDomain($0.domain) }.map {
            StoredCookie(name: $0.name, value: $0.value, domain: $0.domain, path: $0.path,
                         expires: $0.expiresDate, isSecure: $0.isSecure)
        }
        try store.set(try JSONEncoder().encode(stored), for: .sisSessionCookies)
    }

    /// Exact host or a `.sis.alasala.edu.sa` domain cookie; a plain suffix check would also accept `evilsis.alasala.edu.sa`.
    static func isSISDomain(_ domain: String) -> Bool {
        let host = domain.lowercased().hasPrefix(".") ? String(domain.lowercased().dropFirst()) : domain.lowercased()
        return host == allowedDomain || host.hasSuffix("." + allowedDomain)
    }

    public func load() throws -> [HTTPCookie] {
        guard let data = try store.data(for: .sisSessionCookies) else { return [] }
        return try JSONDecoder().decode([StoredCookie].self, from: data).compactMap { cookie in
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: cookie.name, .value: cookie.value, .domain: cookie.domain, .path: cookie.path,
            ]
            if let expires = cookie.expires { properties[.expires] = expires }
            if cookie.isSecure { properties[.secure] = "TRUE" }
            return HTTPCookie(properties: properties)
        }
    }

    public var hasSession: Bool { ((try? load()) ?? []).contains { $0.name.hasPrefix("MoodleSession") } }

    public func clear() throws { try store.remove(.sisSessionCookies) }
}
