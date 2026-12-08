import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UnioCore

/// Spaces requests to the university server (minimum interval between requests).
public actor RateLimiter {
    private let minimumInterval: Duration
    private let clock: ContinuousClock
    private var lastRequest: ContinuousClock.Instant?

    public init(minimumInterval: Duration = .milliseconds(1500)) {
        self.minimumInterval = minimumInterval
        self.clock = ContinuousClock()
    }

    public func waitForTurn() async throws {
        if let last = lastRequest {
            let next = last.advanced(by: minimumInterval)
            let now = clock.now
            if next > now {
                lastRequest = next
                try await Task.sleep(for: now.duration(to: next))
                return
            }
        }
        lastRequest = clock.now
    }
}

/// Decorates an `HTTPClient` with: host allowlist, rate limiting, in-flight coalescing,
/// exponential backoff for transient failures, and session-expiry detection.
public actor PoliteHTTPClient: HTTPClient {
    private let base: any HTTPClient
    private let allowlist: HostAllowlist
    private let limiter: RateLimiter
    private let maxAttempts: Int
    private let baseDelay: Duration
    private var inFlight: [String: Task<HTTPResponse, any Error>] = [:]

    public init(base: any HTTPClient, allowlist: HostAllowlist = .sisOnly, limiter: RateLimiter = RateLimiter(),
                maxAttempts: Int = 3, baseDelay: Duration = .seconds(2)) {
        self.base = base
        self.allowlist = allowlist
        self.limiter = limiter
        self.maxAttempts = maxAttempts
        self.baseDelay = baseDelay
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        try allowlist.check(request.url)
        if request.method == .get, let existing = inFlight[request.cacheKey] {
            return try await existing.value
        }
        let task = Task { try await self.perform(request) }
        if request.method == .get { inFlight[request.cacheKey] = task }
        defer { if request.method == .get { inFlight[request.cacheKey] = nil } }
        return try await task.value
    }

    private func perform(_ request: HTTPRequest) async throws -> HTTPResponse {
        var attempt = 0
        while true {
            try Task.checkCancellation()
            try await limiter.waitForTurn()
            do {
                let response = try await base.send(request)
                if SessionExpiryDetector.isLoginRedirect(response) { throw NetworkError.sessionExpired }
                switch response.status {
                case 200..<300: return response
                case 429: throw NetworkError.rateLimited
                case 500..<600: throw NetworkError.http(status: response.status)
                default: return response
                }
            } catch let error as NetworkError where error.isRetryable && request.method == .get && attempt + 1 < maxAttempts {
                attempt += 1
                try await Task.sleep(for: baseDelay * (1 << (attempt - 1)))
            }
        }
    }
}

extension NetworkError {
    var isRetryable: Bool {
        switch self {
        case .rateLimited, .transport: true
        case .http(let status): status >= 500
        default: false
        }
    }
}

/// URLSession-backed client. Redirects are followed but the final URL is reported so
/// a bounce to the login page is detectable.
public struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession
    private let userAgent: String

    public init(session: URLSession, userAgent: String = "Unio/1.0 (personal student client; iOS)") {
        self.session = session
        self.userAgent = userAgent
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.httpBody = request.body
        urlRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        for (key, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: key) }
        do {
            let (data, response) = try await session.data(for: urlRequest)
            let http = response as? HTTPURLResponse
            var headers: [String: String] = [:]
            for (key, value) in http?.allHeaderFields ?? [:] { headers["\(key)"] = "\(value)" }
            return HTTPResponse(status: http?.statusCode ?? 0, finalURL: http?.url, headers: headers, body: data)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw NetworkError.offline
        } catch let error as URLError {
            throw NetworkError.transport(error.localizedDescription)
        }
    }
}
