import Foundation
import UnioNetworking

/// Native sign-in to the SIS (Moodle 2.7 login form). The password is sent only to the SIS host over HTTPS,
/// never logged, and never leaves the device otherwise. The caller decides whether to keep it in the Keychain.
public struct SISLoginService: Sendable {
    public enum LoginError: Error, Equatable, Sendable {
        case invalidCredentials
        case offline
        case unexpected
    }

    private let client: any HTTPClient
    private let baseURL: URL

    /// `client` must be the raw SIS client (cookies shared with the SIS session, no login-redirect detection).
    public init(client: any HTTPClient, baseURL: URL = URL(string: "https://sis.alasala.edu.sa")!) {
        self.client = client
        self.baseURL = baseURL
    }

    public func login(username: String, password: String) async throws(LoginError) {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty, !password.isEmpty else { throw .invalidCredentials }
        guard baseURL.scheme == "https" else { throw .unexpected }
        let loginURL = baseURL.appendingPathComponent("login/index.php")
        do {
            // 1. Load the form first so the SIS sets its test cookie.
            _ = try await client.send(HTTPRequest(url: loginURL))
            // 2. Submit the same fields the university page submits.
            let post = try await client.send(.form(url: loginURL, fields: [
                ("username", user), ("password", password), ("rememberusername", "0"), ("anchor", ""),
            ]))
            if Self.isLoginErrorPage(post) { throw LoginError.invalidCredentials }
            // 3. Confirm with a read-only student page: a bounce to /login means the session was not created.
            let check = try await client.send(HTTPRequest(url: baseURL.appendingPathComponent("sis/students/gradestranscript")))
            if SessionExpiryDetector.isLoginRedirect(check) { throw LoginError.invalidCredentials }
            guard (200..<300).contains(check.status) else { throw LoginError.unexpected }
        } catch let error as LoginError {
            throw error
        } catch NetworkError.offline {
            throw .offline
        } catch {
            throw .unexpected
        }
    }

    /// Moodle re-renders the login page with `loginerrormessage` / "Invalid login" when credentials are wrong.
    static func isLoginErrorPage(_ response: HTTPResponse) -> Bool {
        guard let url = response.finalURL, url.path.hasPrefix("/login/index.php"),
              !(url.query ?? "").contains("testsession") else { return false }
        let html = String(decoding: response.body.prefix(200_000), as: UTF8.self)
        return html.contains("loginerrormessage") || html.contains("Invalid login") || html.contains("id=\"password\"")
    }
}

/// Username + password kept only in the Keychain (this device only) for silent re-login when the session expires.
public struct SISCredentials: Codable, Sendable, Equatable {
    public let username: String
    public let password: String
    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}
