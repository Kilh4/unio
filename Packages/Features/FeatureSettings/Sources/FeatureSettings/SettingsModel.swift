import Foundation
import Observation
import UnioDomain

@MainActor
@Observable
public final class SettingsModel {
    public enum Appearance: String, CaseIterable, Sendable { case system, light, dark }

    private let defaults: UserDefaults

    public var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) } }
    public var faceIDLock: Bool { didSet { defaults.set(faceIDLock, forKey: Keys.faceID) } }
    /// Which alerts to send, lead times and quiet hours. Stored as JSON.
    public var notifications: NotificationPreferences {
        didSet { defaults.set(try? JSONEncoder().encode(notifications), forKey: Keys.notifications) }
    }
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
    /// The student's university (`University.id`). Existing installs default to Al-Asala.
    public var universityID: String { didSet { defaults.set(universityID, forKey: Keys.university) } }
    /// Set when onboarding finishes. Needed for universities without portal sync (no SIS session to detect).
    public var onboardingCompleted: Bool { didSet { defaults.set(onboardingCompleted, forKey: Keys.onboarded) } }

    public var university: University { UniversityCatalog.university(id: universityID) }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        faceIDLock = defaults.object(forKey: Keys.faceID) as? Bool ?? true
        notifications = Self.loadNotifications(from: defaults)
        showHijri = defaults.bool(forKey: Keys.hijri)
        westernDigits = defaults.bool(forKey: Keys.digits)
        googleGmail = defaults.object(forKey: Keys.gmail) as? Bool ?? true
        googleClassroom = defaults.object(forKey: Keys.classroom) as? Bool ?? true
        liveActivities = defaults.object(forKey: Keys.live) as? Bool ?? true
        themeID = defaults.string(forKey: Keys.theme) ?? "crimson"
        animatedIntro = defaults.object(forKey: Keys.intro) as? Bool ?? true
        universityID = defaults.string(forKey: Keys.university) ?? UniversityCatalog.alasala.id
        onboardingCompleted = defaults.bool(forKey: Keys.onboarded)
    }

    public enum Keys {
        public static let appearance = "settings.appearance"
        public static let faceID = "settings.faceID"
        public static let notifications = NotificationPreferences.storageKey
        /// Older builds stored the two lead times on their own; read once to migrate.
        static let legacyLectureLead = "settings.lectureLead"
        static let legacyOnlineLead = "settings.onlineLead"
        public static let hijri = "settings.hijri"
        public static let digits = "settings.westernDigits"
        public static let gmail = "settings.google.gmail"
        public static let classroom = "settings.google.classroom"
        public static let live = "settings.liveActivities"
        public static let theme = "settings.theme"
        public static let intro = "settings.animatedIntro"
        public static let university = University.storageKey
        public static let onboarded = "settings.onboardingCompleted"
    }

    /// Reads the saved preferences without creating a model (used by background work and the notification delegate).
    nonisolated public static func loadNotifications(from defaults: UserDefaults = .standard) -> NotificationPreferences {
        if let data = defaults.data(forKey: Keys.notifications),
           let stored = try? JSONDecoder().decode(NotificationPreferences.self, from: data) {
            return stored
        }
        var migrated = NotificationPreferences()
        if let lead = defaults.object(forKey: Keys.legacyLectureLead) as? Int { migrated.lectureLeadMinutes = lead }
        if let lead = defaults.object(forKey: Keys.legacyOnlineLead) as? Int { migrated.onlineLeadMinutes = lead }
        return migrated
    }

    /// Libraries shipped in the app (shown in About, with licences).
    public static let licenses: [(name: String, license: String)] = [
        ("SwiftSoup", "MIT"), ("GRDB.swift", "MIT"), ("SFSafeSymbols", "MIT"), ("Pow", "MIT"),
    ]
}
