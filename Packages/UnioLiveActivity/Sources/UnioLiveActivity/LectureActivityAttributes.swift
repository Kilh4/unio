import Foundation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Live Activity for the next/current lecture: countdown before it starts, progress while it runs.
public struct LectureActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var start: Date
        public var end: Date
        public var room: String?
        public var isOnline: Bool
        public var meetURL: URL?

        public init(start: Date, end: Date, room: String?, isOnline: Bool, meetURL: URL?) {
            self.start = start
            self.end = end
            self.room = room
            self.isOnline = isOnline
            self.meetURL = meetURL
        }
    }

    public var courseCode: String
    public var courseTitle: String
    public var meetingID: String

    public init(courseCode: String, courseTitle: String, meetingID: String) {
        self.courseCode = courseCode
        self.courseTitle = courseTitle
        self.meetingID = meetingID
    }
}
#endif
