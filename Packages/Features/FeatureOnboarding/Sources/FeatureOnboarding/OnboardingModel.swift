import Foundation
import Observation

@MainActor
@Observable
public final class OnboardingModel {
    public enum Step: Int, CaseIterable, Sendable { case welcome, unofficial, privacy, sisLogin, permissions, done }

    public private(set) var step: Step = .welcome
    public private(set) var loginError: String?

    public init(startAt step: Step = .welcome) { self.step = step }

    public func next() {
        guard let next = Step(rawValue: step.rawValue + 1) else { return }
        step = next
    }

    public func back() {
        guard step.rawValue > 0, step != .done, let previous = Step(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    /// Native login succeeded (the session was verified against a student page).
    public func loginSucceeded() {
        loginError = nil
        step = .permissions
    }

    /// Called when the SIS web login produced a session; `cookieNames` used only for validation.
    public func loginFinished(cookieNames: [String]) {
        if cookieNames.contains(where: { $0.hasPrefix("MoodleSession") }) {
            loginError = nil
            step = .permissions
        } else {
            loginError = "ما قدرنا نأكد الدخول — جرّب مرة ثانية"
        }
    }

    public var progress: Double { Double(step.rawValue) / Double(Step.allCases.count - 1) }
}
