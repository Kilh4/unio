import Foundation

/// Injectable source of "now". Never call `Date()` directly outside the composition root.
public protocol DateProvider: Sendable {
    var now: Date { get }
}

public struct SystemDateProvider: DateProvider {
    public init() {}
    public var now: Date { Date() }
}

/// Fixed or manually advanced time for tests and previews.
public final class FixedDateProvider: DateProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    public init(_ date: Date) { self.current = date }

    public var now: Date { lock.withLock { current } }

    public func advance(by interval: TimeInterval) { lock.withLock { current += interval } }
}

public enum UniversityCalendar {
    /// Gregorian calendar in the university's time zone (Asia/Riyadh), weeks start on Sunday.
    public static let gregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
        calendar.firstWeekday = 1
        calendar.locale = Locale(identifier: "ar_SA")
        return calendar
    }()

    /// Umm al-Qura Hijri calendar for the optional Hijri display.
    public static let hijri: Calendar = {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = gregorian.timeZone
        return calendar
    }()

    public static func hijriString(for date: Date, locale: Locale = Locale(identifier: "ar_SA")) -> String {
        let formatter = DateFormatter()
        formatter.calendar = hijri
        formatter.locale = locale
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}
