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
/// exponential backoff with jitter for transient failures, `Retry-After` support, and session-expiry detection.
///
/// Jitter matters at scale: if a server hiccups for 100k phones at once, plain exponential backoff
/// makes them all retry at the same instants. Spreading each wait randomly over [delay/2, delay]
/// turns that spike into a gentle ramp.
public actor PoliteHTTPClient: HTTPClient {
    private let base: any HTTPClient
    private let allowlist: HostAllowlist
    private let limiter: RateLimiter
    private let maxAttempts: Int
    private let baseDelay: Duration
    private let maxRetryAfter: Duration
    private let random: @Sendable () -> Double
    private var inFlight: [String: Task<HTTPResponse, any Error>] = [:]

    public init(base: any HTTPClient, allowlist: HostAllowlist = .sisOnly, limiter: RateLimiter = RateLimiter(),
                maxAttempts: Int = 3, baseDelay: Duration = .seconds(2), maxRetryAfter: Duration = .seconds(30),
                random: @escaping @Sendable () -> Double = { Double.random(in: 0...1) }) {
        self.base = base
        self.allowlist = allowlist
        self.limiter = limiter
        self.maxAttempts = maxAttempts
        self.baseDelay = baseDelay
        self.maxRetryAfter = maxRetryAfter
        self.random = random
    }

    /// Wait before retry number `attempt` (1-based): the server's `Retry-After` when given (capped),
    /// otherwise exponential backoff spread over its upper half.
    nonisolated func delay(forAttempt attempt: Int, retryAfter: Duration?) -> Duration {
        if let retryAfter { return min(retryAfter, maxRetryAfter) }
        let ceiling = baseDelay * (1 << (attempt - 1))
        return ceiling / 2 + ceiling / 2 * random()
    }

    /// Parses `Retry-After` in seconds (the HTTP-date form is rare for APIs and ignored).
    static func retryAfter(_ response: HTTPResponse) -> Duration? {
        let value = response.headers.first { $0.key.lowercased() == "retry-after" }?.value
        return value.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.map { .seconds(max(0, $0)) }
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
            var retryAfter: Duration?
            do {
                let response = try await base.send(request)
                if SessionExpiryDetector.isLoginRedirect(response) { throw NetworkError.sessionExpired }
                switch response.status {
                case 200..<300: return response
                case 429:
                    retryAfter = Self.retryAfter(response)
                    throw NetworkError.rateLimited
                case 500..<600:
                    retryAfter = Self.retryAfter(response)
                    throw NetworkError.http(status: response.status)
                default: return response
                }
            } catch let error as NetworkError where error.isRetryable && request.method == .get && attempt + 1 < maxAttempts {
                attempt += 1
                try await Task.sleep(for: delay(forAttempt: attempt, retryAfter: retryAfter))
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
