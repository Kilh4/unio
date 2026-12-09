import Testing
@testable import FeatureOnboarding
import UnioDomain

@MainActor
struct OnboardingTests {
    @Test func flowAndLoginValidation() {
        let model = OnboardingModel()
        model.next()
        #expect(model.step == .university)
        model.choose(UniversityCatalog.alasala)
        model.next(); model.next()
        #expect(model.step == .sisLogin)
        model.loginFinished(cookieNames: ["random"])
        #expect(model.step == .sisLogin)
        #expect(model.loginError != nil)
        model.loginFinished(cookieNames: ["MoodleSession"])
        #expect(model.step == .permissions)
        #expect(model.loginError == nil)
    }

    @Test func universityWithoutPortalSkipsLogin() {
        let model = OnboardingModel(startAt: .university)
        model.choose(UniversityCatalog.university(id: "ksu"))
        #expect(model.step == .unofficial)
        model.next()
        #expect(model.step == .privacy)
        model.next()
        #expect(model.step == .permissions)
        model.back()
        #expect(model.step == .privacy)
    }

    @Test func searchFiltersUniversities() {
        let model = OnboardingModel()
        model.universitySearch = "طيبة"
        #expect(model.universityResults.map(\.id) == ["taibahu"])
    }
}
