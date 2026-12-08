import Foundation

/// Finds the next (or current) class meeting relative to `now`.
public struct NextLectureFinder: Sendable {
    public let calendar: Calendar

    public init(calendar: Calendar) { self.calendar = calendar }

    public struct Result: Hashable, Sendable {
        public let meeting: ClassMeeting
        public let startDate: Date
        public let endDate: Date
        public let isOngoing: Bool
    }

    public func next(in meetings: [ClassMeeting], after now: Date) -> Result? {
        guard !meetings.isEmpty else { return nil }
        let today = calendar.startOfDay(for: now)
        for offset in 0..<8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let weekday = Weekday(rawValue: calendar.component(.weekday, from: day)) else { continue }
            let candidates = meetings.filter { $0.weekday == weekday }.sorted { $0.start < $1.start }
            for meeting in candidates {
                let start = day.addingTimeInterval(TimeInterval(meeting.start.minutes * 60))
                let end = day.addingTimeInterval(TimeInterval(meeting.end.minutes * 60))
                if end > now {
                    return Result(meeting: meeting, startDate: start, endDate: end, isOngoing: start <= now)
                }
            }
        }
        return nil
    }

    /// Meetings on the same weekday as `date`, sorted by start time.
    public func meetings(on date: Date, from meetings: [ClassMeeting]) -> [ClassMeeting] {
        let weekday = Weekday(rawValue: calendar.component(.weekday, from: date))
        return meetings.filter { $0.weekday == weekday }.sorted { $0.start < $1.start }
    }
}

public enum ScheduleClashDetector {
    /// Pairs of meetings that overlap in time on the same weekday.
    public static func clashes(in meetings: [ClassMeeting]) -> [(ClassMeeting, ClassMeeting)] {
        var result: [(ClassMeeting, ClassMeeting)] = []
        for (index, lhs) in meetings.enumerated() {
            for rhs in meetings[(index + 1)...] where lhs.courseCode != rhs.courseCode && lhs.overlaps(rhs) {
                result.append((lhs, rhs))
            }
        }
        return result
    }
}

public enum AttendanceCalculator {
    /// Absence percentage relative to the expected number of meetings in the semester.
    public static func absencePercentage(entries: [AttendanceEntry], meetingsPerWeek: Int, weeks: Int = 15) -> Double {
        let total = max(meetingsPerWeek * weeks, 1)
        let absences = entries.reduce(0.0) { acc, entry in
            switch entry.status {
            case .absent: acc + 1
            case .late: acc + 0.5
            case .present, .excused: acc
            }
        }
        return (absences / Double(total) * 1000).rounded() / 10
    }
}
