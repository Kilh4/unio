import Foundation
#if canImport(ActivityKit)
import ActivityKit
import UnioDomain
import UnioLiveActivity

/// Starts a Live Activity shortly before a lecture and ends it afterwards. Purely local (no push server).
/// Nonisolated on purpose: ActivityKit objects stay in this task instead of crossing actors.
enum LiveActivityManager {
    /// Start window: lectures beginning within the next 30 minutes, or already in progress.
    static let leadTime: TimeInterval = 30 * 60

    static func refresh(schedule: SemesterSchedule?, onlineLinks: [String: URL], now: Date, calendar: Calendar, enabled: Bool) async {
        let authorized = ActivityAuthorizationInfo().areActivitiesEnabled
        // End anything finished (or everything if the user turned the feature off).
        for activity in Activity<LectureActivityAttributes>.activities {
            if !enabled || !authorized || activity.content.state.end <= now {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard enabled, authorized, let schedule,
              let next = NextLectureFinder(calendar: calendar).next(in: schedule.meetings, after: now),
              next.isOngoing || next.startDate.timeIntervalSince(now) <= leadTime else { return }

        if Activity<LectureActivityAttributes>.activities.contains(where: { $0.attributes.meetingID == next.meeting.id && $0.content.state.start == next.startDate }) {
            return
        }
        let meeting = next.meeting
        var meetURL: URL?
        var isOnline = false
        if case .online(let url) = meeting.mode {
            isOnline = true
            meetURL = url ?? onlineLinks[meeting.courseCode.rawValue]
        }
        let attributes = LectureActivityAttributes(courseCode: meeting.courseCode.rawValue,
                                                   courseTitle: schedule.section(for: meeting.courseCode)?.course.title ?? meeting.courseCode.rawValue,
                                                   meetingID: meeting.id)
        let state = LectureActivityAttributes.ContentState(start: next.startDate, end: next.endDate, room: meeting.room,
                                                           isOnline: isOnline, meetURL: meetURL)
        _ = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: next.endDate), pushType: nil)
    }

    static func endAll() async {
        for activity in Activity<LectureActivityAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
#endif
