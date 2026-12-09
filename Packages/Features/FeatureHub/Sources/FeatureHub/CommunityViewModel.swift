import Foundation
import Observation
import UnioCore
import UnioDomain

/// Lecturer directory + ratings (الشرح، الدرجات، الأسلوب) and the student community feed.
@MainActor
@Observable
public final class CommunityViewModel {
    public private(set) var lecturers: [Lecturer] = []
    public private(set) var summaries: [String: LecturerSummary] = [:]
    public private(set) var reviews: [LecturerReview] = []
    public private(set) var posts: [CommunityPost] = []
    public private(set) var hasMorePosts = true
    private var postsCourse: CourseCode?
    private var isLoadingMore = false
    private let pageSize: Int
    /// Instructor names from the student's own schedule, to suggest adding them.
    public private(set) var myInstructors: [String] = []
    public private(set) var myCourses: [CourseCode] = []
    public private(set) var isSignedIn = false
    public var search = ""
    public var isBusy = false
    public var message: String?

    private let service: any CommunityService
    private let hub: any HubService
    private let schedule: any ScheduleRepository

    public init(service: any CommunityService, hub: any HubService, schedule: any ScheduleRepository, pageSize: Int = 40) {
        self.service = service
        self.pageSize = pageSize
        self.hub = hub
        self.schedule = schedule
    }

    public func start() async {
        isSignedIn = hub.isConfigured ? await hub.currentUserID() != nil : false
        let current = await schedule.schedule().value
        myInstructors = Array(Set((current?.sections ?? []).compactMap(\.instructor)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 3 })).sorted()
        myCourses = (current?.sections ?? []).map(\.course.code)
    }

    // MARK: Lecturers

    public func loadLecturers() async {
        await start()
        guard isSignedIn else { return }
        await run {
            async let list = self.service.lecturers()
            async let stats = self.service.lecturerSummaries()
            self.lecturers = try await list
            self.summaries = try await stats
        }
    }

    public var filteredLecturers: [Lecturer] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return lecturers }
        return lecturers.filter { $0.name.lowercased().contains(q) || $0.department.lowercased().contains(q) }
    }

    /// My instructors that nobody added yet.
    public var missingInstructors: [String] {
        let known = Set(lecturers.map { Self.key($0.name) })
        return myInstructors.filter { !known.contains(Self.key($0)) }
    }

    static func key(_ name: String) -> String {
        name.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public func save(_ lecturer: Lecturer) async -> Lecturer? {
        guard lecturer.name.trimmingCharacters(in: .whitespaces).count >= 3 else { message = "اكتب اسم الدكتور"; return nil }
        if let email = lecturer.email, !email.isEmpty, !(email.contains("@") && email.contains(".")) {
            message = "الإيميل غير صحيح"; return nil
        }
        var saved: Lecturer?
        await run {
            let result = try await self.service.saveLecturer(lecturer)
            if let i = self.lecturers.firstIndex(where: { $0.id == result.id }) { self.lecturers[i] = result } else {
                self.lecturers.append(result)
                self.lecturers.sort { $0.name < $1.name }
            }
            saved = result
            self.message = "تم الحفظ، شكراً لك"
        }
        return saved
    }

    public func loadReviews(for lecturer: Lecturer) async {
        reviews = []
        await run { self.reviews = try await self.service.reviews(for: lecturer) }
    }

    public func rate(_ lecturer: Lecturer, scores: LecturerScores, courseCode: CourseCode?, comment: String) async -> Bool {
        guard scores.isValid else { message = "قيّم الثلاث نقاط من 1 إلى 5"; return false }
        var ok = false
        await run {
            try await self.service.rate(lecturer, scores: scores, courseCode: courseCode, comment: comment)
            self.summaries = try await self.service.lecturerSummaries()
            self.reviews = try await self.service.reviews(for: lecturer)
            self.message = "وصل تقييمك (بدون اسمك)"
            ok = true
        }
        return ok
    }

    // MARK: Community

    public func loadPosts(courseCode: CourseCode? = nil) async {
        await start()
        guard isSignedIn else { return }
        postsCourse = courseCode
        await run {
            let page = try await self.service.posts(courseCode: courseCode, before: nil)
            self.posts = page
            self.hasMorePosts = page.count >= self.pageSize
        }
    }

    /// Call from the last visible post's `onAppear`: fetches the next page once.
    public func loadMorePostsIfNeeded(after post: CommunityPost) async {
        guard hasMorePosts, !isLoadingMore, post.id == posts.last?.id else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        guard let page = try? await service.posts(courseCode: postsCourse, before: post.createdAt) else { return }
        let known = Set(posts.map(\.id))
        posts.append(contentsOf: page.filter { !known.contains($0.id) })
        hasMorePosts = page.count >= pageSize
    }

    public func publish(_ text: String, courseCode: CourseCode?) async -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }
        guard body.count <= 1000 else { message = "الحد 1000 حرف"; return false }
        var ok = false
        await run {
            let post = try await self.service.publish(body, courseCode: courseCode)
            self.posts.insert(post, at: 0)
            ok = true
        }
        return ok
    }

    public func delete(_ post: CommunityPost) async {
        await run {
            try await self.service.deletePost(post)
            self.posts.removeAll { $0.id == post.id }
        }
    }

    public func report(_ post: CommunityPost) async {
        await run {
            try await self.service.reportPost(post)
            self.posts.removeAll { $0.id == post.id }
            self.message = "وصل البلاغ، ينخفي المنشور بعد 3 بلاغات"
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do { try await work() } catch let error as HubError {
            message = HubViewModel.describe(error)
            if error == .notSignedIn { isSignedIn = false }
        } catch {
            message = "صار خطأ، تأكد من الإنترنت"
        }
    }
}
