import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UnioCore
import UnioNetworking
import UnioSecurity

/// Read-only, minimal Google scopes. Nothing here can send mail, change Classroom, or touch Drive.
public enum GoogleScope: String, CaseIterable, Sendable {
    case gmailReadOnly = "https://www.googleapis.com/auth/gmail.readonly"
    case classroomCourses = "https://www.googleapis.com/auth/classroom.courses.readonly"
    case classroomMyCoursework = "https://www.googleapis.com/auth/classroom.coursework.me.readonly"
    case classroomAnnouncements = "https://www.googleapis.com/auth/classroom.announcements.readonly"
}

/// OAuth client configuration for an iOS "installed app" client (no client secret).
public struct GoogleOAuthConfig: Sendable, Equatable {
    public let clientID: String
    public let scopes: [GoogleScope]

    public init(clientID: String, scopes: [GoogleScope] = GoogleScope.allCases) {
        self.clientID = clientID
        self.scopes = scopes
    }

    /// Reads `UNIO_GOOGLE_CLIENT_ID` from Info.plist. Empty → Google features stay hidden.
    public static func fromBundle(_ bundle: Bundle = .main) -> GoogleOAuthConfig? {
        guard let id = bundle.object(forInfoDictionaryKey: "UNIO_GOOGLE_CLIENT_ID") as? String,
              id.hasSuffix(".apps.googleusercontent.com") else { return nil }
        return GoogleOAuthConfig(clientID: id)
    }

    /// `com.googleusercontent.apps.<id>` — the reversed client ID Google expects for iOS clients.
    public var redirectScheme: String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    public var redirectURI: String { "\(redirectScheme):/oauth2redirect" }
}

/// PKCE pair (RFC 7636, S256).
public struct PKCE: Sendable, Equatable {
    public let verifier: String
    public let challenge: String

    public init(verifier: String) {
        self.verifier = verifier
        self.challenge = SHA256.hash(Data(verifier.utf8)).base64URLEncoded
    }

    public static func random() -> PKCE {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<48).map { _ in UInt8.random(in: 0...255, using: &generator) }
        return PKCE(verifier: Data(bytes).base64URLEncoded)
    }
}

public struct GoogleTokens: Codable, Sendable, Equatable {
    public var accessToken: String
    public var expiresAt: Date
    public var refreshToken: String?
    public var grantedScopes: [String]

    public func isValid(at now: Date) -> Bool { now.addingTimeInterval(60) < expiresAt }
}

public enum GoogleAuthError: Error, Sendable, Equatable {
    case notConfigured
    case notSignedIn
    case stateMismatch
    case denied(String)
    case missingScopes([String])
    case badResponse
}

/// Handles the authorization-code + PKCE flow and token refresh.
/// The refresh token lives only in the Keychain; access tokens live only in memory.
public actor GoogleAuthService {
    public static let authorizeEndpoint = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    public static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!
    public static let revokeEndpoint = URL(string: "https://oauth2.googleapis.com/revoke")!

    private let config: GoogleOAuthConfig
    private let http: any HTTPClient
    private let credentials: any CredentialStore
    private let clock: any DateProvider
    private var cached: GoogleTokens?
    private var pending: (state: String, pkce: PKCE)?

    public init(config: GoogleOAuthConfig, http: any HTTPClient, credentials: any CredentialStore,
                clock: any DateProvider) {
        self.config = config
        self.http = http
        self.credentials = credentials
        self.clock = clock
    }

    public var isSignedIn: Bool {
        (try? credentials.data(for: .googleRefreshToken)) != nil
    }

    /// Builds the URL to open in `ASWebAuthenticationSession`.
    public func beginAuthorization(loginHint: String? = nil) -> URL {
        let pkce = PKCE.random()
        let state = PKCE.random().verifier
        pending = (state, pkce)
        var components = URLComponents(url: Self.authorizeEndpoint, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "redirect_uri", value: config.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: config.scopes.map(\.rawValue).joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
        ]
        if let loginHint { items.append(URLQueryItem(name: "login_hint", value: loginHint)) }
        components.queryItems = items
        return components.url!
    }

    /// Completes sign-in with the callback URL that `ASWebAuthenticationSession` returned.
    public func completeAuthorization(callback: URL) async throws {
        guard let pending else { throw GoogleAuthError.stateMismatch }
        self.pending = nil
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { throw GoogleAuthError.denied(error) }
        guard value("state") == pending.state else { throw GoogleAuthError.stateMismatch }
        guard let code = value("code") else { throw GoogleAuthError.badResponse }

        let tokens = try await tokenRequest([
            ("grant_type", "authorization_code"), ("code", code), ("client_id", config.clientID),
            ("redirect_uri", config.redirectURI), ("code_verifier", pending.pkce.verifier),
        ], previousRefresh: nil)
        let missing = config.scopes.map(\.rawValue).filter { !tokens.grantedScopes.contains($0) }
        guard missing.isEmpty || tokens.grantedScopes.isEmpty else { throw GoogleAuthError.missingScopes(missing) }
        guard let refresh = tokens.refreshToken else { throw GoogleAuthError.badResponse }
        try credentials.set(Data(refresh.utf8), for: .googleRefreshToken)
        cached = tokens
    }

    /// A valid access token, refreshing silently when needed.
    public func accessToken() async throws -> String {
        if let cached, cached.isValid(at: clock.now) { return cached.accessToken }
        guard let data = try credentials.data(for: .googleRefreshToken) else { throw GoogleAuthError.notSignedIn }
        let refresh = String(decoding: data, as: UTF8.self)
        do {
            let tokens = try await tokenRequest([
                ("grant_type", "refresh_token"), ("refresh_token", refresh), ("client_id", config.clientID),
            ], previousRefresh: refresh)
            cached = tokens
            return tokens.accessToken
        } catch GoogleAuthError.denied {
            // invalid_grant: revoked, password changed, or (in "Testing" mode) the 7-day expiry hit.
            try? credentials.remove(.googleRefreshToken)
            cached = nil
            throw GoogleAuthError.notSignedIn
        }
    }

    public func signOut() async {
        if let data = try? credentials.data(for: .googleRefreshToken) {
            let token = String(decoding: data, as: UTF8.self)
            _ = try? await http.send(.form(url: Self.revokeEndpoint, fields: [("token", token)]))
        }
        try? credentials.remove(.googleRefreshToken)
        cached = nil
    }

    private struct TokenResponse: Decodable {
        let access_token: String?
        let expires_in: Double?
        let refresh_token: String?
        let scope: String?
        let error: String?
    }

    private func tokenRequest(_ fields: [(String, String)], previousRefresh: String?) async throws -> GoogleTokens {
        var request = HTTPRequest.form(url: Self.tokenEndpoint, fields: fields)
        request.headers.removeValue(forKey: "X-Requested-With")
        let response = try await http.send(request)
        let decoded = try? JSONDecoder().decode(TokenResponse.self, from: response.body)
        if let error = decoded?.error { throw GoogleAuthError.denied(error) }
        guard response.status == 200, let decoded, let access = decoded.access_token else {
            throw GoogleAuthError.badResponse
        }
        return GoogleTokens(accessToken: access,
                            expiresAt: clock.now.addingTimeInterval(decoded.expires_in ?? 3600),
                            refreshToken: decoded.refresh_token ?? previousRefresh,
                            grantedScopes: decoded.scope?.split(separator: " ").map(String.init) ?? [])
    }
}
