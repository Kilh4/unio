import Foundation
import Observation

@MainActor
@Observable
public final class SettingsModel {
    public enum Appearance: String, CaseIterable, Sendable { case system, light, dark }

    private let defaults: UserDefaults

    public var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) } }
    public var faceIDLock: Bool { didSet { defaults.set(faceIDLock, forKey: Keys.faceID) } }
    public var lectureReminderMinutes: Int { didSet { defaults.set(lectureReminderMinutes, forKey: Keys.lectureLead) } }
    public var onlineClassReminderMinutes: Int { didSet { defaults.set(onlineClassReminderMinutes, forKey: Keys.onlineLead) } }
    public var showHijri: Bool { didSet { defaults.set(showHijri, forKey: Keys.hijri) } }
    public var westernDigits: Bool { didSet { defaults.set(westernDigits, forKey: Keys.digits) } }
    /// Which Google feeds to read once connected (both read-only).
    public var googleGmail: Bool { didSet { defaults.set(googleGmail, forKey: Keys.gmail) } }
    public var googleClassroom: Bool { didSet { defaults.set(googleClassroom, forKey: Keys.classroom) } }
    /// Start a Live Activity automatically when a lecture is about to begin.
    public var liveActivities: Bool { didSet { defaults.set(liveActivities, forKey: Keys.live) } }
    /// Colour theme id (`UnioTheme.rawValue`), read by the design system.
    public var themeID: String { didSet { defaults.set(themeID, forKey: Keys.theme) } }
    /// Animated intro when the app opens.
    public var animatedIntro: Bool { didSet { defaults.set(animatedIntro, forKey: Keys.intro) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        faceIDLock = defaults.object(forKey: Keys.faceID) as? Bool ?? true
        lectureReminderMinutes = defaults.object(forKey: Keys.lectureLead) as? Int ?? 15
        onlineClassReminderMinutes = defaults.object(forKey: Keys.onlineLead) as? Int ?? 10
        showHijri = defaults.bool(forKey: Keys.hijri)
        westernDigits = defaults.bool(forKey: Keys.digits)
        googleGmail = defaults.object(forKey: Keys.gmail) as? Bool ?? true
        googleClassroom = defaults.object(forKey: Keys.classroom) as? Bool ?? true
        liveActivities = defaults.object(forKey: Keys.live) as? Bool ?? true
        themeID = defaults.string(forKey: Keys.theme) ?? "crimson"
        animatedIntro = defaults.object(forKey: Keys.intro) as? Bool ?? true
    }

    public enum Keys {
        public static let appearance = "settings.appearance"
        public static let faceID = "settings.faceID"
        public static let lectureLead = "settings.lectureLead"
        public static let onlineLead = "settings.onlineLead"
        public static let hijri = "settings.hijri"
        public static let digits = "settings.westernDigits"
        public static let gmail = "settings.google.gmail"
        public static let classroom = "settings.google.classroom"
        public static let live = "settings.liveActivities"
        public static let theme = "settings.theme"
        public static let intro = "settings.animatedIntro"
    }

    /// Libraries shipped in the app (shown in About, with licences).
    public static let licenses: [(name: String, license: String)] = [
        ("SwiftSoup", "MIT"), ("GRDB.swift", "MIT"), ("SFSafeSymbols", "MIT"), ("Pow", "MIT"),
    ]
}
