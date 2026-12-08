import Testing
@testable import FeatureOnboarding

@MainActor
struct OnboardingTests {
    @Test func flowAndLoginValidation() {
        let model = OnboardingModel()
        model.next(); model.next(); model.next()
        #expect(model.step == .sisLogin)
        model.loginFinished(cookieNames: ["random"])
        #expect(model.step == .sisLogin)
        #expect(model.loginError != nil)
        model.loginFinished(cookieNames: ["MoodleSession"])
        #expect(model.step == .permissions)
        #expect(model.loginError == nil)
    }
}
