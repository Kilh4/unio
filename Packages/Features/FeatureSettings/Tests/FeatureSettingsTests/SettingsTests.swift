import Foundation
import Testing
@testable import FeatureSettings

@MainActor
struct SettingsTests {
    @Test func defaultsAndPersistence() {
        let defaults = UserDefaults(suiteName: "unio.tests.\(UUID().uuidString)")!
        let model = SettingsModel(defaults: defaults)
        #expect(model.lectureReminderMinutes == 15)
        #expect(model.faceIDLock)
        model.lectureReminderMinutes = 30
        model.appearance = .dark
        let reloaded = SettingsModel(defaults: defaults)
        #expect(reloaded.lectureReminderMinutes == 30)
        #expect(reloaded.appearance == .dark)
    }
}
