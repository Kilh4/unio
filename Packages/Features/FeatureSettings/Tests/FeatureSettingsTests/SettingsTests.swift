import Foundation
import Testing
import UnioDomain
@testable import FeatureSettings

@MainActor
struct SettingsTests {
    @Test func defaultsAndPersistence() {
        let defaults = UserDefaults(suiteName: "unio.tests.\(UUID().uuidString)")!
        let model = SettingsModel(defaults: defaults)
        #expect(model.notifications.lectureLeadMinutes == 15)
        #expect(model.faceIDLock)
        model.notifications.lectureLeadMinutes = 30
        model.notifications.enabled.remove(.grade)
        model.appearance = .dark
        let reloaded = SettingsModel(defaults: defaults)
        #expect(reloaded.notifications.lectureLeadMinutes == 30)
        #expect(!reloaded.notifications.allows(.grade))
        #expect(reloaded.appearance == .dark)
    }

    @Test func migratesLegacyLeadTimes() {
        let defaults = UserDefaults(suiteName: "unio.tests.\(UUID().uuidString)")!
        defaults.set(25, forKey: "settings.lectureLead")
        defaults.set(5, forKey: "settings.onlineLead")
        let model = SettingsModel(defaults: defaults)
        #expect(model.notifications.lectureLeadMinutes == 25)
        #expect(model.notifications.onlineLeadMinutes == 5)
    }
}
