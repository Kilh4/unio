import Foundation

/// Compile-time defaults for optional features. Persisted overrides live in Settings.
public struct FeatureFlags: Sendable, Equatable {
    /// Which SIS strategy to try first.
    public enum SISStrategy: String, Sendable, CaseIterable { case moodleWebService, webScraping, webView }

    public var sisStrategies: [SISStrategy]
    public var googleIntegration: Bool
    public var sharedCourseHub: Bool
    public var onDeviceSummaries: Bool

    public init(sisStrategies: [SISStrategy] = [.webScraping, .webView],
                googleIntegration: Bool = false,
                sharedCourseHub: Bool = false,
                onDeviceSummaries: Bool = true) {
        self.sisStrategies = sisStrategies
        self.googleIntegration = googleIntegration
        self.sharedCourseHub = sharedCourseHub
        self.onDeviceSummaries = onDeviceSummaries
    }

    /// Phase 1 of the roadmap: SIS website only.
    public static let phaseOne = FeatureFlags()
}
