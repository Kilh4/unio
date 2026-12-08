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

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        faceIDLock = defaults.object(forKey: Keys.faceID) as? Bool ?? true
        lectureReminderMinutes = defaults.object(forKey: Keys.lectureLead) as? Int ?? 15
        onlineClassReminderMinutes = defaults.object(forKey: Keys.onlineLead) as? Int ?? 10
        showHijri = defaults.bool(forKey: Keys.hijri)
        westernDigits = defaults.bool(forKey: Keys.digits)
    }

    public enum Keys {
        public static let appearance = "settings.appearance"
        public static let faceID = "settings.faceID"
        public static let lectureLead = "settings.lectureLead"
        public static let onlineLead = "settings.onlineLead"
        public static let hijri = "settings.hijri"
        public static let digits = "settings.westernDigits"
    }

    /// Libraries shipped in the app (shown in About, with licences).
    public static let licenses: [(name: String, license: String)] = [
        ("SwiftSoup", "MIT"), ("GRDB.swift", "MIT"), ("Factory", "MIT"), ("swift-async-algorithms", "Apache-2.0"),
        ("swift-collections", "Apache-2.0"), ("SFSafeSymbols", "MIT"), ("Pow", "MIT"), ("swift-clocks", "MIT"),
    ]
}
