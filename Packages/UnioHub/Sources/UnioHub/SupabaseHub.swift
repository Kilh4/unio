import Foundation
import UnioCore
import UnioDomain
import UnioNetworking
import UnioSecurity

/// Project URL + publishable key (safe to ship: every table is protected by RLS).
public struct HubConfig: Sendable, Equatable {
    public let url: URL
    public let publishableKey: String

    public init(url: URL, publishableKey: String) {
        self.url = url
        self.publishableKey = publishableKey
    }

    public static func fromBundle(_ bundle: Bundle = .main) -> HubConfig? {
        guard let raw = bundle.object(forInfoDictionaryKey: "UNIO_HUB_URL") as? String, let url = URL(string: raw),
              url.scheme == "https", let key = bundle.object(forInfoDictionaryKey: "UNIO_HUB_KEY") as? String, !key.isEmpty
        else { return nil }
        return HubConfig(url: url, publishableKey: key)
    }

    public var host: String { url.host ?? "" }
}

struct HubSession: Codable, Sendable, Equatable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userID: String
}

/// Supabase REST client (GoTrue + PostgREST + Storage) on top of the app's HTTPClient. No SDK dependency,
/// so it is testable on Linux and goes through the same host allowlist as everything else.
public actor SupabaseHub: HubService {
    public static let maxUploadBytes: Int64 = 50 * 1024 * 1024
    public nonisolated let isConfigured = true

    let config: HubConfig
    private let http: any HTTPClient
    private let credentials: any CredentialStore
    let clock: any DateProvider
    var session: HubSession?
    /// Signed photo URLs reused until shortly before they expire. Reusing the same URL lets the
    /// storage CDN serve repeat views from the edge instead of the database region.
    var signedPhotos: [String: (url: URL, expires: Date)] = [:]
    /// The student's university (`University.id`). Every shared query is scoped to it.
    let universityID: @Sendable () -> String

    /// Rows per page for feeds (posts, listings). Keyset pagination keeps every page an index scan.
    public static let pageSize = 40

    public init(config: HubConfig, http: any HTTPClient, credentials: any CredentialStore, clock: any DateProvider,
                universityID: @escaping @Sendable () -> String = { UniversityCatalog.alasala.id }) {
        self.config = config
        self.http = http
        self.credentials = credentials
        self.clock = clock
        self.universityID = universityID
        self.session = (try? credentials.data(for: .hubSession)).flatMap { try? JSONDecoder().decode(HubSession.self, from: $0) }
    }

    // MARK: Auth

    public func currentUserID() async -> String? { session?.userID }

    public func sendEmailCode(to email: String) async throws {
        struct OTPRequest: Encodable { let email: String; let create_user = true }
        _ = try await call(.post, "auth/v1/otp", json: OTPRequest(email: email), authorized: false)
    }

    /// Accepts either the 6-digit code or the sign-in link copied from the email
    /// (works with Supabase's default email templates, which only contain a link).
    public func verifyEmailCode(email: String, code: String) async throws {
        let body: [String: String]
        if let link = Self.emailLinkToken(code) {
            body = ["type": link.type, "token_hash": link.tokenHash]
        } else {
            body = ["type": "email", "email": email, "token": code]
        }
        let response = try await call(.post, "auth/v1/verify", json: body, authorized: false)
        try store(response)
    }

    /// `https://<project>.supabase.co/auth/v1/verify?token=<hash>&type=magiclink|signup&redirect_to=…`
    static func emailLinkToken(_ text: String) -> (tokenHash: String, type: String)? {
        guard let start = text.range(of: "http") else { return nil }
        let raw = String(text[start.lowerBound...]).split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        guard let items = URLComponents(string: raw)?.queryItems,
              let token = items.first(where: { $0.name == "token" })?.value, !token.isEmpty else { return nil }
        let type = items.first(where: { $0.name == "type" })?.value ?? "magiclink"
        return (token, ["signup", "magiclink", "recovery", "invite", "email_change", "email"].contains(type) ? type : "magiclink")
    }

    public func signInWithApple(idToken: String, nonce: String) async throws {
        let response = try await call(.post, "auth/v1/token", query: [("grant_type", "id_token")],
                                      json: ["provider": "apple", "id_token": idToken, "nonce": nonce], authorized: false)
        try store(response)
    }

    public func signOut() async {
        if session != nil { _ = try? await call(.post, "auth/v1/logout", json: [:] as [String: String]) }
        session = nil
        try? credentials.remove(.hubSession)
    }

    private struct TokenResponse: Decodable {
        struct User: Decodable { let id: String }
        let access_token: String
        let refresh_token: String
        let expires_in: Double
        let user: User
    }

    private func store(_ response: HTTPResponse) throws {
        guard let token = try? JSONDecoder().decode(TokenResponse.self, from: response.body) else { throw HubError.server("auth") }
        let new = HubSession(accessToken: token.access_token, refreshToken: token.refresh_token,
                             expiresAt: clock.now.addingTimeInterval(token.expires_in), userID: token.user.id)
        session = new
        try credentials.set(try JSONEncoder().encode(new), for: .hubSession)
    }

    private func validAccessToken() async throws -> String {
        guard let current = session else { throw HubError.notSignedIn }
        if clock.now.addingTimeInterval(60) < current.expiresAt { return current.accessToken }
        do {
            let response = try await call(.post, "auth/v1/token", query: [("grant_type", "refresh_token")],
                                          json: ["refresh_token": current.refreshToken], authorized: false)
            try store(response)
            return session!.accessToken
        } catch let error as NetworkError {
            // Offline or a transport hiccup: keep the session and let the caller retry later.
            throw error
        } catch {
            // The server rejected the refresh token (revoked, reused or expired): sign out locally.
            session = nil
            try? credentials.remove(.hubSession)
            throw HubError.notSignedIn
        }
    }

    // MARK: Spaces

    private struct SpaceRow: Codable {
        let id: String, course_code: String, title: String, term: String, join_code: String, created_by: String
        let is_library: Bool?
        var domain: HubSpace {
            HubSpace(id: id, courseCode: CourseCode(course_code), title: title, term: term, joinCode: join_code, createdBy: created_by,
                     isLibrary: is_library ?? false)
        }
    }

    public func mySpaces() async throws -> [HubSpace] {
        let response = try await call(.get, "rest/v1/spaces", query: [("select", "*"), ("order", "course_code.asc")])
        return try decode([SpaceRow].self, response).map(\.domain)
    }

    public func createSpace(courseCode: CourseCode, title: String, term: String) async throws -> HubSpace {
        let response = try await call(.post, "rest/v1/spaces", json: ["course_code": courseCode.rawValue, "title": title, "term": term,
                                                                     "university_id": universityID()],
                                      headers: ["Prefer": "return=representation"])
        guard let row = try decode([SpaceRow].self, response).first else { throw HubError.server("create space") }
        return row.domain
    }

    public func joinSpace(code: String) async throws -> HubSpace {
        do {
            let response = try await call(.post, "rest/v1/rpc/join_space", json: ["p_code": code])
            return try decode(SpaceRow.self, response).domain
        } catch HubError.server(let message) where message.contains("invalid code") {
            throw HubError.invalidCode
        }
    }

    public func openCourseSpace(code: CourseCode, title: String) async throws -> HubSpace {
        let response = try await call(.post, "rest/v1/rpc/open_university_course_space",
                                      json: ["p_university": universityID(), "p_code": code.rawValue, "p_title": title])
        return try decode(SpaceRow.self, response).domain
    }

    public func leaveSpace(_ space: HubSpace) async throws {
        guard let user = session?.userID else { throw HubError.notSignedIn }
        _ = try await call(.delete, "rest/v1/space_members", query: [("space_id", "eq.\(space.id)"), ("user_id", "eq.\(user)")])
    }

    // MARK: Resources

    private struct ResourceRow: Codable {
        let id: String, space_id: String, kind: String, title: String, description: String
        let url: String?, storage_path: String?, mime_type: String?, size_bytes: Int64?
        let uploaded_by: String, is_pinned: Bool, is_hidden: Bool, created_at: String
        var domain: HubResource? {
            guard let kind = HubResource.Kind(rawValue: kind) else { return nil }
            return HubResource(id: id, spaceID: space_id, kind: kind, title: title, description: description,
                               url: url.flatMap(URL.init(string:)), storagePath: storage_path, mimeType: mime_type,
                               sizeBytes: size_bytes, uploadedBy: uploaded_by, isPinned: is_pinned, isHidden: is_hidden,
                               createdAt: SupabaseHub.parseDate(created_at) ?? Date(timeIntervalSince1970: 0))
        }
    }

    /// Cursor value for `created_at=lt.<cursor>` keyset pagination.
    static func cursor(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    public func resources(in space: HubSpace) async throws -> [HubResource] {
        let response = try await call(.get, "rest/v1/resources", query: [
            ("select", "*"), ("space_id", "eq.\(space.id)"), ("order", "is_pinned.desc,created_at.desc"), ("limit", "500"),
        ])
        return try decode([ResourceRow].self, response).compactMap(\.domain)
    }

    public func addLink(to space: HubSpace, kind: HubResource.Kind, title: String, description: String, url: URL) async throws -> HubResource {
        guard url.scheme == "https" else { throw HubError.server("https links only") }
        return try await insertResource(["space_id": space.id, "kind": kind.rawValue, "title": title,
                                         "description": description, "url": url.absoluteString])
    }

    public func upload(to space: HubSpace, kind: HubResource.Kind, title: String, description: String,
                       fileName: String, mimeType: String, data: Data) async throws -> HubResource {
        guard Int64(data.count) <= Self.maxUploadBytes else { throw HubError.fileTooLarge(maxBytes: Self.maxUploadBytes) }
        let safeName = Self.sanitize(fileName)
        let path = "\(space.id)/\(UUID().uuidString.lowercased())/\(safeName)"
        _ = try await call(.post, "storage/v1/object/hub/\(path)", body: data, headers: ["Content-Type": mimeType, "x-upsert": "false"])
        do {
            return try await insertResource(["space_id": space.id, "kind": kind.rawValue, "title": title, "description": description,
                                             "storage_path": path, "mime_type": mimeType, "size_bytes": data.count])
        } catch {
            _ = try? await call(.delete, "storage/v1/object/hub/\(path)")
            throw error
        }
    }

    static func sanitize(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) && $0.isASCII ? Character($0) : "_" })
        if cleaned.isEmpty { return "file" }
        return String((cleaned.hasPrefix(".") ? "_" + cleaned : cleaned).suffix(100))
    }

    private func insertResource(_ fields: [String: any Sendable]) async throws -> HubResource {
        let body = try JSONSerialization.data(withJSONObject: fields.mapValues { $0 as Any })
        let response = try await call(.post, "rest/v1/resources", body: body,
                                      headers: ["Content-Type": "application/json", "Prefer": "return=representation"])
        guard let row = try decode([ResourceRow].self, response).first?.domain else { throw HubError.server("insert resource") }
        return row
    }

    public func downloadURL(for resource: HubResource) async throws -> URL {
        if let url = resource.url { return url }
        guard let path = resource.storagePath else { throw HubError.server("no file") }
        struct Signed: Decodable { let signedURL: String }
        let response = try await call(.post, "storage/v1/object/sign/hub/\(path)", json: ["expiresIn": 600])
        let signed = try decode(Signed.self, response).signedURL
        guard let url = URL(string: "storage/v1" + signed, relativeTo: config.url)?.absoluteURL else { throw HubError.server("sign") }
        return url
    }

    public func setPinned(_ resource: HubResource, _ pinned: Bool) async throws {
        _ = try await call(.patch, "rest/v1/resources", query: [("id", "eq.\(resource.id)")], json: ["is_pinned": pinned])
    }

    public func report(_ resource: HubResource, reason: String) async throws {
        _ = try await call(.post, "rest/v1/reports", json: ["resource_id": resource.id, "reason": String(reason.prefix(300))])
    }

    public func delete(_ resource: HubResource) async throws {
        _ = try await call(.delete, "rest/v1/resources", query: [("id", "eq.\(resource.id)")])
        if let path = resource.storagePath { _ = try? await call(.delete, "storage/v1/object/hub/\(path)") }
    }

    // MARK: Transport

    func decode<T: Decodable>(_ type: T.Type, _ response: HTTPResponse) throws -> T {
        do { return try JSONDecoder().decode(type, from: response.body) } catch { throw HubError.server("decode \(T.self)") }
    }

    func call<Body: Encodable>(_ method: HTTPRequest.Method, _ path: String, query: [(String, String)] = [],
                                       json: Body, headers: [String: String] = [:], authorized: Bool = true) async throws -> HTTPResponse {
        var merged = headers
        merged["Content-Type"] = "application/json"
        return try await call(method, path, query: query, body: try JSONEncoder().encode(json), headers: merged, authorized: authorized)
    }

    func call(_ method: HTTPRequest.Method, _ path: String, query: [(String, String)] = [], body: Data? = nil,
                      headers: [String: String] = [:], authorized: Bool = true) async throws -> HTTPResponse {
        var components = URLComponents(url: config.url.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        var allHeaders = headers
        allHeaders["apikey"] = config.publishableKey
        allHeaders["Accept"] = "application/json"
        if authorized { allHeaders["Authorization"] = "Bearer \(try await validAccessToken())" }
        let response = try await http.send(HTTPRequest(url: components.url!, method: method, headers: allHeaders, body: body))
        switch response.status {
        case 200..<300: return response
        case 401: throw authorized ? HubError.notSignedIn : HubError.server(Self.message(response))
        case 403: throw HubError.forbidden
        case 413: throw HubError.fileTooLarge(maxBytes: Self.maxUploadBytes)
        default: throw HubError.server(Self.message(response))
        }
    }

    static func message(_ response: HTTPResponse) -> String {
        struct E: Decodable { let message: String?; let msg: String?; let error_description: String?; let error: String? }
        let e = try? JSONDecoder().decode(E.self, from: response.body)
        return e?.message ?? e?.msg ?? e?.error_description ?? e?.error ?? "HTTP \(response.status)"
    }
}

/// Used when the build has no hub configuration.
public struct UnavailableHub: HubService {
    public init() {}
    public let isConfigured = false
    public func currentUserID() async -> String? { nil }
    public func sendEmailCode(to email: String) async throws { throw HubError.notConfigured }
    public func verifyEmailCode(email: String, code: String) async throws { throw HubError.notConfigured }
    public func signInWithApple(idToken: String, nonce: String) async throws { throw HubError.notConfigured }
    public func signOut() async {}
    public func mySpaces() async throws -> [HubSpace] { [] }
    public func createSpace(courseCode: CourseCode, title: String, term: String) async throws -> HubSpace { throw HubError.notConfigured }
    public func joinSpace(code: String) async throws -> HubSpace { throw HubError.notConfigured }
    public func leaveSpace(_ space: HubSpace) async throws { throw HubError.notConfigured }
    public func openCourseSpace(code: CourseCode, title: String) async throws -> HubSpace { throw HubError.notConfigured }
    public func resources(in space: HubSpace) async throws -> [HubResource] { [] }
    public func addLink(to space: HubSpace, kind: HubResource.Kind, title: String, description: String, url: URL) async throws -> HubResource { throw HubError.notConfigured }
    public func upload(to space: HubSpace, kind: HubResource.Kind, title: String, description: String,
                       fileName: String, mimeType: String, data: Data) async throws -> HubResource { throw HubError.notConfigured }
    public func downloadURL(for resource: HubResource) async throws -> URL { throw HubError.notConfigured }
    public func setPinned(_ resource: HubResource, _ pinned: Bool) async throws { throw HubError.notConfigured }
    public func report(_ resource: HubResource, reason: String) async throws { throw HubError.notConfigured }
    public func delete(_ resource: HubResource) async throws { throw HubError.notConfigured }
}
