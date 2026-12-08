import Foundation
import UnioNetworking

/// Authenticated GET-only JSON client for Google APIs.
public struct GoogleAPIClient: Sendable {
    private let http: any HTTPClient
    private let auth: GoogleAuthService

    public init(http: any HTTPClient, auth: GoogleAuthService) {
        self.http = http
        self.auth = auth
    }

    public func get<T: Decodable & Sendable>(_ type: T.Type, _ url: URL) async throws -> T {
        let token = try await auth.accessToken()
        let response = try await http.send(HTTPRequest(url: url, headers: [
            "Authorization": "Bearer \(token)", "Accept": "application/json",
        ]))
        switch response.status {
        case 200: return try JSONDecoder().decode(T.self, from: response.body)
        case 401: throw GoogleAuthError.notSignedIn
        case 403: throw GoogleAPIError.forbidden
        case 429: throw NetworkError.rateLimited
        default: throw NetworkError.http(status: response.status)
        }
    }
}

public enum GoogleAPIError: Error, Sendable, Equatable {
    /// API disabled for the project, or the account (e.g. a school Workspace) blocks it.
    case forbidden
}

extension URL {
    func with(_ items: [(String, String?)]) -> URL {
        var components = URLComponents(url: self, resolvingAgainstBaseURL: false)!
        components.queryItems = (components.queryItems ?? []) + items.compactMap { name, value in
            value.map { URLQueryItem(name: name, value: $0) }
        }
        return components.url!
    }
}
