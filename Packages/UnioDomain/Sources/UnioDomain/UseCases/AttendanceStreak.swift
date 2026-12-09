import Foundation

/// Consecutive class days the student attended, counted from the most recent class day backwards.
///
/// A streak turns a chore (logging attendance) into visible progress, which is one of the most reliable
/// habit drivers (see docs/ENGAGEMENT.md). It also rewards what actually matters here: staying under the
/// absence limit. Excused absences keep the streak alive; any absence ends it.
public enum AttendanceStreak {
    /// - Parameters:
    ///   - entries: every logged entry, any course.
    ///   - meetings: the weekly timetable.
    ///   - today: "now"; today's classes count once all of them are logged, and an unlogged today
    ///     does not break the streak (the day is not over yet).
    ///   - lookbackDays: how far back to look (a semester is about 120 days).
    public static func days(entries: [AttendanceEntry], meetings: [ClassMeeting], today: Date,
                            calendar: Calendar, lookbackDays: Int = 120) -> Int {
        guard !entries.isEmpty, !meetings.isEmpty else { return 0 }
        var statuses: [String: AttendanceEntry.Status] = [:]
        for entry in entries { statuses[key(entry.courseCode, entry.date)] = entry.status }

        var streak = 0
        for offset in 0...lookbackDays {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { break }
            let weekday = calendar.component(.weekday, from: day)
            let courses = Set(meetings.filter { $0.weekday.rawValue == weekday }.map(\.courseCode))
            if courses.isEmpty { continue }
            let date = calendar.dateComponents([.year, .month, .day], from: day)
            let logged = courses.map { statuses[key($0, date)] }
            if logged.contains(where: { $0 == .absent }) { break }
            if logged.contains(where: { $0 == nil }) {
                if offset == 0 { continue }
                break
            }
            streak += 1
        }
        return streak
    }

    private static func key(_ course: CourseCode, _ date: DateComponents) -> String {
        "\(course.rawValue)-\(date.year ?? 0)-\(date.month ?? 0)-\(date.day ?? 0)"
    }
}
