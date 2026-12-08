import Foundation

/// Scripted client for tests and previews.
public actor MockHTTPClient: HTTPClient {
    public typealias Handler = @Sendable (HTTPRequest) throws -> HTTPResponse
    private let handler: Handler
    public private(set) var requests: [HTTPRequest] = []

    public init(handler: @escaping Handler) { self.handler = handler }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        return try handler(request)
    }

    public static func ok(_ text: String, url: URL? = nil) -> HTTPResponse {
        HTTPResponse(status: 200, finalURL: url, headers: [:], body: Data(text.utf8))
    }
}
