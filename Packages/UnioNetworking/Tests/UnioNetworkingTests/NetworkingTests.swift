import Foundation
import Testing
@testable import UnioNetworking

struct NetworkingTests {
    let sis = URL(string: "https://sis.alasala.edu.sa/sis/students/gradestranscript")!

    @Test func blocksUnknownHosts() async {
        let client = PoliteHTTPClient(base: MockHTTPClient { _ in MockHTTPClient.ok("x") },
                                      limiter: RateLimiter(minimumInterval: .zero))
        await #expect(throws: NetworkError.hostNotAllowed("evil.example.com")) {
            try await client.send(HTTPRequest(url: URL(string: "https://evil.example.com/steal")!))
        }
        await #expect(throws: NetworkError.self) {
            try await client.send(HTTPRequest(url: URL(string: "http://sis.alasala.edu.sa/")!))
        }
    }

    @Test func detectsLoginRedirectAsExpiredSession() async {
        let login = URL(string: "https://sis.alasala.edu.sa/login/index.php")!
        let client = PoliteHTTPClient(base: MockHTTPClient { _ in MockHTTPClient.ok("<form id=login>", url: login) },
                                      limiter: RateLimiter(minimumInterval: .zero))
        await #expect(throws: NetworkError.sessionExpired) { try await client.send(HTTPRequest(url: sis)) }
    }

    @Test func retriesServerErrorsWithBackoff() async throws {
        let counter = Counter()
        let mock = MockHTTPClient { _ in
            if counter.increment() < 3 { return HTTPResponse(status: 503, finalURL: nil, headers: [:], body: Data()) }
            return MockHTTPClient.ok("fine")
        }
        let client = PoliteHTTPClient(base: mock, limiter: RateLimiter(minimumInterval: .zero), baseDelay: .milliseconds(1))
        let response = try await client.send(HTTPRequest(url: sis))
        #expect(response.text == "fine")
        #expect(await mock.requests.count == 3)
    }

    @Test func backoffIsJitteredWithinUpperHalf() {
        let low = PoliteHTTPClient(base: MockHTTPClient { _ in MockHTTPClient.ok("") }, baseDelay: .seconds(2), random: { 0 })
        let high = PoliteHTTPClient(base: MockHTTPClient { _ in MockHTTPClient.ok("") }, baseDelay: .seconds(2), random: { 1 })
        #expect(low.delay(forAttempt: 1, retryAfter: nil) == .seconds(1))
        #expect(high.delay(forAttempt: 1, retryAfter: nil) == .seconds(2))
        #expect(low.delay(forAttempt: 3, retryAfter: nil) == .seconds(4))
        #expect(high.delay(forAttempt: 3, retryAfter: nil) == .seconds(8))
    }

    @Test func retryAfterIsHonouredAndCapped() {
        let client = PoliteHTTPClient(base: MockHTTPClient { _ in MockHTTPClient.ok("") }, maxRetryAfter: .seconds(30))
        let response = HTTPResponse(status: 429, finalURL: nil, headers: ["Retry-After": "7"], body: Data())
        #expect(PoliteHTTPClient.retryAfter(response) == .seconds(7))
        #expect(client.delay(forAttempt: 1, retryAfter: .seconds(7)) == .seconds(7))
        #expect(client.delay(forAttempt: 1, retryAfter: .seconds(600)) == .seconds(30))
    }

    @Test func rateLimiterSpacesRequests() async throws {
        let limiter = RateLimiter(minimumInterval: .milliseconds(50))
        let start = ContinuousClock.now
        try await limiter.waitForTurn()
        try await limiter.waitForTurn()
        try await limiter.waitForTurn()
        #expect(ContinuousClock.now - start >= .milliseconds(100))
    }

    @Test func formEncoding() {
        let request = HTTPRequest.form(url: sis, fields: [("year_sem", "26"), ("q", "a b&c")])
        #expect(String(decoding: request.body!, as: UTF8.self) == "year_sem=26&q=a%20b%26c")
    }

    /// A literal `+` would be read as a space by the SIS, so passwords containing it must be escaped.
    @Test func formEncodingEscapesPlusAndReservedCharacters() {
        let body = HTTPRequest.formEncoded([("password", "a+b=c;d/é?#")])
        #expect(body == "password=a%2Bb%3Dc%3Bd%2F%C3%A9%3F%23")
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() -> Int { lock.withLock { value += 1; return value } }
}
