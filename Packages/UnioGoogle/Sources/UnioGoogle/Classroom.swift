import Foundation
import UnioDomain

public struct ClassroomCourse: Decodable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let section: String?
    public let alternateLink: String?
    public let courseState: String?
}

public struct ClassroomDate: Decodable, Sendable, Hashable { let year: Int?; let month: Int?; let day: Int? }
public struct ClassroomTime: Decodable, Sendable, Hashable { let hours: Int?; let minutes: Int? }

public struct ClassroomCourseWork: Decodable, Sendable {
    public let id: String
    public let courseId: String
    public let title: String
    public let description: String?
    public let dueDate: ClassroomDate?
    public let dueTime: ClassroomTime?
    public let alternateLink: String?
    public let creationTime: String?
}

public struct ClassroomSubmission: Decodable, Sendable {
    public let courseWorkId: String
    public let state: String?
    public let late: Bool?
}

public struct ClassroomAnnouncement: Decodable, Sendable {
    public let id: String
    public let courseId: String
    public let text: String?
    public let alternateLink: String?
    public let creationTime: String?
    public let updateTime: String?
}

/// Read-only Google Classroom access for the signed-in student.
public struct ClassroomService: Sendable {
    public static let base = URL(string: "https://classroom.googleapis.com/v1/")!
    private let api: GoogleAPIClient

    public init(api: GoogleAPIClient) { self.api = api }

    private struct Courses: Decodable { let courses: [ClassroomCourse]? }
    private struct Work: Decodable { let courseWork: [ClassroomCourseWork]? }
    private struct Subs: Decodable { let studentSubmissions: [ClassroomSubmission]? }
    private struct Posts: Decodable { let announcements: [ClassroomAnnouncement]? }

    public func activeCourses() async throws -> [ClassroomCourse] {
        let url = Self.base.appendingPathComponent("courses")
            .with([("studentId", "me"), ("courseStates", "ACTIVE"), ("pageSize", "50")])
        return try await api.get(Courses.self, url).courses ?? []
    }

    public func assignments(for course: ClassroomCourse, knownCodes: [CourseCode]) async throws -> [Assignment] {
        let courseURL = Self.base.appendingPathComponent("courses").appendingPathComponent(course.id)
        let work = try await api.get(Work.self, courseURL.appendingPathComponent("courseWork")
            .with([("orderBy", "dueDate desc"), ("pageSize", "30")])).courseWork ?? []
        let subs = try await api.get(Subs.self, courseURL.appendingPathComponent("courseWork").appendingPathComponent("-")
            .appendingPathComponent("studentSubmissions").with([("userId", "me"), ("pageSize", "100")])).studentSubmissions ?? []
        let states = Dictionary(subs.map { ($0.courseWorkId, $0) }, uniquingKeysWith: { first, _ in first })
        let code = ClassroomMapper.courseCode(for: course, known: knownCodes)
        return work.map { ClassroomMapper.assignment($0, submission: states[$0.id], courseCode: code) }
    }

    public func announcements(for course: ClassroomCourse, knownCodes: [CourseCode]) async throws -> [Announcement] {
        let url = Self.base.appendingPathComponent("courses").appendingPathComponent(course.id)
            .appendingPathComponent("announcements").with([("pageSize", "20")])
        let posts = try await api.get(Posts.self, url).announcements ?? []
        let code = ClassroomMapper.courseCode(for: course, known: knownCodes)
        return posts.map { ClassroomMapper.announcement($0, course: course, courseCode: code) }
    }
}

public enum ClassroomMapper {
    static let riyadh = TimeZone(identifier: "Asia/Riyadh")!

    /// Matches a Classroom course to an SIS course code by looking for the code in its name/section.
    public static func courseCode(for course: ClassroomCourse, known: [CourseCode]) -> CourseCode? {
        let haystack = "\(course.name) \(course.section ?? "")".uppercased().replacingOccurrences(of: " ", with: "")
        return known.first { haystack.contains($0.rawValue) }
    }

    public static func assignment(_ work: ClassroomCourseWork, submission: ClassroomSubmission?, courseCode: CourseCode?) -> Assignment {
        var due: Date?
        if let d = work.dueDate, let y = d.year, let m = d.month, let day = d.day {
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC")!
            due = utc.date(from: DateComponents(year: y, month: m, day: day,
                                                hour: work.dueTime?.hours ?? 23, minute: work.dueTime?.minutes ?? 59))
        }
        let state: Assignment.State = switch submission?.state {
        case "TURNED_IN", "RETURNED": .turnedIn
        default: (submission?.late ?? false) ? .late : .assigned
        }
        return Assignment(id: "classroom-\(work.courseId)-\(work.id)", courseCode: courseCode, title: work.title,
                          dueDate: due, state: state, link: work.alternateLink.flatMap(URL.init(string:)))
    }

    public static func announcement(_ post: ClassroomAnnouncement, course: ClassroomCourse, courseCode: CourseCode?) -> Announcement {
        let text = post.text ?? ""
        let firstLine = text.split(separator: "\n").first.map(String.init) ?? course.name
        return Announcement(id: "classroom-\(post.courseId)-\(post.id)", source: .classroom, sender: course.name,
                            title: String(firstLine.prefix(120)), body: text,
                            receivedAt: post.creationTime.flatMap(parseRFC3339) ?? Date(timeIntervalSince1970: 0),
                            courseCode: courseCode, originalLink: post.alternateLink.flatMap(URL.init(string:)))
    }

    static func parseRFC3339(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }
}
