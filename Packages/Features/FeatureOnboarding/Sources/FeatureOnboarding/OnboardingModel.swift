import Foundation
import Observation
import UnioDomain

@MainActor
@Observable
public final class OnboardingModel {
    public enum Step: Int, CaseIterable, Sendable { case welcome, university, unofficial, privacy, sisLogin, permissions, done }

    public private(set) var step: Step = .welcome
    public private(set) var loginError: String?
    /// Chosen on the `.university` step. Decides whether the portal login step is shown.
    public private(set) var university: University
    public var universitySearch = ""

    public init(startAt step: Step = .welcome, university: University = UniversityCatalog.alasala) {
        self.step = step
        self.university = university
    }

    public var universityResults: [University] { UniversityCatalog.search(universitySearch) }

    public func choose(_ university: University) {
        self.university = university
        next()
    }

    public func next() {
        guard var next = Step(rawValue: step.rawValue + 1) else { return }
        // Universities without a portal adapter use the shared features only: no SIS login.
        if next == .sisLogin && !university.hasPortalSync { next = .permissions }
        step = next
    }

    public func back() {
        guard step.rawValue > 0, step != .done, var previous = Step(rawValue: step.rawValue - 1) else { return }
        if previous == .sisLogin && !university.hasPortalSync { previous = .privacy }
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
