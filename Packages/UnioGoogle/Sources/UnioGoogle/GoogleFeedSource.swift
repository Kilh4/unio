import Foundation
import UnioDomain

/// Gmail + Classroom as one FeedSource. Each half can be switched off in Settings.
public struct GoogleFeedSource: FeedSource {
    public let name = "google"
    private let auth: GoogleAuthService
    private let gmail: GmailService
    private let classroom: ClassroomService
    private let options: @Sendable () -> Options

    public struct Options: Sendable {
        public var gmail: Bool
        public var classroom: Bool
        public var gmailQuery: String
        public init(gmail: Bool = true, classroom: Bool = true, gmailQuery: String = GmailService.defaultQuery) {
            self.gmail = gmail
            self.classroom = classroom
            self.gmailQuery = gmailQuery
        }
    }

    public init(auth: GoogleAuthService, api: GoogleAPIClient, options: @escaping @Sendable () -> Options = { Options() }) {
        self.auth = auth
        self.gmail = GmailService(api: api)
        self.classroom = ClassroomService(api: api)
        self.options = options
    }

    public var isEnabled: Bool {
        get async {
            let o = options()
            guard o.gmail || o.classroom else { return false }
            return await auth.isSignedIn
        }
    }

    public func pull(knownIDs: Set<String>, courses: [CourseCode]) async throws -> FeedPull {
        let o = options()
        var announcements: [Announcement] = []
        var assignments: [Assignment]?
        if o.gmail {
            let known = Set(knownIDs.compactMap { $0.hasPrefix("gmail-") ? String($0.dropFirst(6)) : nil })
            announcements += try await gmail.fetchNew(excluding: known, query: o.gmailQuery)
        }
        if o.classroom {
            var work: [Assignment] = []
            for course in try await classroom.activeCourses() {
                announcements += try await classroom.announcements(for: course, knownCodes: courses)
                work += try await classroom.assignments(for: course, knownCodes: courses)
            }
            assignments = work
        }
        return FeedPull(announcements: announcements, assignments: assignments)
    }
}
