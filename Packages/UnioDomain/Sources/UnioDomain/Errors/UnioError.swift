import Foundation

/// The single error type every layer maps into before reaching presentation.
public enum UnioError: Error, Hashable, Sendable {
    case sessionExpired
    case offline
    /// The university site changed its structure; cached data is shown instead.
    case serverChanged(page: String)
    case rateLimited
    case unauthorized
    case parsing(details: String)
    case notConfigured
    case unknown(message: String)
}
