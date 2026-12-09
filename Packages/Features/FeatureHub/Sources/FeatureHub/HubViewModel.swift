import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class HubViewModel {
    public enum Phase: Equatable { case unavailable, signedOut, awaitingCode, signedIn }

    public private(set) var phase: Phase = .signedOut
    public private(set) var spaces: [HubSpace] = []
    public private(set) var resources: [HubResource] = []
    public private(set) var registeredCourses: [Course] = []
    public private(set) var userID: String?
    public private(set) var currentTerm = ""
    public var selectedSpace: HubSpace?
    public var email = ""
    public var code = ""
    public var joinCode = ""
    public var isBusy = false
    public var message: String?

    private let hub: any HubService
    private let schedule: any ScheduleRepository

    public init(hub: any HubService, schedule: any ScheduleRepository) {
        self.hub = hub
        self.schedule = schedule
        if !hub.isConfigured { phase = .unavailable }
    }

    public func start() async {
        guard hub.isConfigured else { return }
        let current = await schedule.schedule().value
        registeredCourses = (current?.sections ?? []).map(\.course)
        currentTerm = current?.semester.title ?? ""
        userID = await hub.currentUserID()
        if userID != nil {
            phase = .signedIn
            await reloadSpaces()
        }
    }

    /// Courses the student is registered in that don't have a space yet.
    public var coursesWithoutSpace: [Course] {
        let existing = Set(spaces.map(\.courseCode))
        return registeredCourses.filter { !existing.contains($0.code) }
    }

    /// Mirrors the database rules: uploaders manage their own items; the owner of a private space manages all of it.
    /// Open course libraries have no owner, so the first student to open one gets no extra rights.
    public func canModerate(_ resource: HubResource) -> Bool {
        guard let userID else { return false }
        if resource.uploadedBy == userID { return true }
        guard let space = selectedSpace else { return false }
        return !space.isLibrary && space.createdBy == userID
    }

    // MARK: Auth

    public func sendCode() async {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("@"), trimmed.contains(".") else { message = "اكتب إيميل صحيح"; return }
        await run { try await self.hub.sendEmailCode(to: trimmed); self.phase = .awaitingCode; self.message = "أرسلنا رمز لإيميلك" }
    }

    public func verifyCode() async {
        // Either the 6-digit code or the whole sign-in link copied from the email.
        let isLink = code.contains("http")
        let value = isLink ? code.trimmingCharacters(in: .whitespacesAndNewlines) : code.filter(\.isNumber)
        guard isLink || value.count >= 6 else { message = "الصق الرمز أو رابط الدخول من الإيميل"; return }
        await run {
            try await self.hub.verifyEmailCode(email: self.email.trimmingCharacters(in: .whitespaces), code: value)
            await self.didSignIn()
        }
    }

    public func signInWithApple(idToken: String, nonce: String) async {
        await run {
            try await self.hub.signInWithApple(idToken: idToken, nonce: nonce)
            await self.didSignIn()
        }
    }

    private func didSignIn() async {
        userID = await hub.currentUserID()
        phase = .signedIn
        code = ""
        message = nil
        await reloadSpaces()
    }

    public func signOut() async {
        await hub.signOut()
        phase = .signedOut
        spaces = []
        resources = []
        selectedSpace = nil
        userID = nil
    }

    // MARK: Spaces

    public func reloadSpaces() async {
        await run { self.spaces = try await self.hub.mySpaces() }
    }

    public func createSpace(for course: Course, term: String) async {
        await run {
            let space = try await self.hub.createSpace(courseCode: course.code, title: course.title,
                                                       term: term.isEmpty ? self.currentTerm : term)
            self.spaces.append(space)
            self.message = "انشأت مساحة \(course.code.rawValue). شارك الكود \(space.joinCode) مع زملائك والدكتور."
        }
    }

    public func join() async {
        let trimmed = joinCode.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 6 else { message = "الكود 8 حروف وأرقام"; return }
        await run {
            let space = try await self.hub.joinSpace(code: trimmed)
            if !self.spaces.contains(where: { $0.id == space.id }) { self.spaces.append(space) }
            self.joinCode = ""
            self.message = "انضميت لمساحة \(space.courseCode.rawValue)"
        }
    }

    /// Opens (and joins) the shared library of a course: one per course code for every student and lecturer.
    @discardableResult
    public func openCourse(code: CourseCode, title: String) async -> HubSpace? {
        selectedSpace = nil
        resources = []
        var opened: HubSpace?
        await run {
            let space = try await self.hub.openCourseSpace(code: code, title: title)
            if !self.spaces.contains(where: { $0.id == space.id }) { self.spaces.append(space) }
            self.selectedSpace = space
            self.resources = try await self.hub.resources(in: space)
            opened = space
        }
        return opened
    }

    /// Any course by code (e.g. to grab past exams of a course you'll take next term).
    public func normalizedCode(_ text: String) -> CourseCode? {
        let raw = text.uppercased().filter { $0.isLetter || $0.isNumber }
        guard raw.range(of: "^[A-Z]{2,5}[0-9]{3}$", options: .regularExpression) != nil else { return nil }
        return CourseCode(raw)
    }

    /// Sections shown on a course page, in study order.
    public static let libraryOrder: [HubResource.Kind] = [.pastWork, .book, .reference, .recording, .file, .link]

    public var groupLinks: [HubResource] { resources.filter { $0.kind == .group } }

    public func leave(_ space: HubSpace) async {
        await run {
            try await self.hub.leaveSpace(space)
            self.spaces.removeAll { $0.id == space.id }
        }
    }

    // MARK: Resources

    public func open(_ space: HubSpace) async {
        selectedSpace = space
        resources = []
        await run { self.resources = try await self.hub.resources(in: space) }
    }

    public func resources(of kind: HubResource.Kind?) -> [HubResource] {
        guard let kind else { return resources }
        return resources.filter { $0.kind == kind }
    }

    public func addLink(kind: HubResource.Kind, title: String, description: String, url: String) async {
        guard let space = selectedSpace else { return }
        guard let link = URL(string: url.trimmingCharacters(in: .whitespaces)), link.scheme == "https" else {
            message = "الرابط لازم يبدأ بـ https://"
            return
        }
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { message = "اكتب عنوان"; return }
        await run {
            let item = try await self.hub.addLink(to: space, kind: kind, title: title, description: description, url: link)
            self.resources.insert(item, at: 0)
        }
    }

    public func upload(kind: HubResource.Kind, title: String, fileName: String, mimeType: String, data: Data) async {
        guard let space = selectedSpace else { return }
        await run {
            let item = try await self.hub.upload(to: space, kind: kind, title: title.isEmpty ? fileName : title,
                                                 description: "", fileName: fileName, mimeType: mimeType, data: data)
            self.resources.insert(item, at: 0)
        }
    }

    public func url(for resource: HubResource) async -> URL? {
        var result: URL?
        await run { result = try await self.hub.downloadURL(for: resource) }
        return result
    }

    public func togglePin(_ resource: HubResource) async {
        await run {
            try await self.hub.setPinned(resource, !resource.isPinned)
            if let i = self.resources.firstIndex(where: { $0.id == resource.id }) { self.resources[i].isPinned.toggle() }
        }
    }

    public func report(_ resource: HubResource) async {
        await run { try await self.hub.report(resource, reason: "inappropriate"); self.message = "وصل البلاغ، شكراً" }
    }

    public func delete(_ resource: HubResource) async {
        await run {
            try await self.hub.delete(resource)
            self.resources.removeAll { $0.id == resource.id }
        }
    }

    // MARK: Helpers

    private func run(_ work: @escaping @MainActor () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do { try await work() } catch let error as HubError {
            message = Self.describe(error)
            if error == .notSignedIn { phase = .signedOut }
        } catch {
            message = "صار خطأ، تأكد من الإنترنت"
        }
    }

    static func describe(_ error: HubError) -> String {
        switch error {
        case .notConfigured: "مكتبة المواد غير مفعّلة في هذي النسخة"
        case .notSignedIn: "سجّل دخولك لمكتبة المواد"
        case .invalidCode: "الكود غير صحيح"
        case .fileTooLarge: "الملف أكبر من 50 ميجا. للمحاضرات المسجلة شارك رابط (يوتيوب/درايف)."
        case .forbidden: "ما عندك صلاحية لهذا"
        case .server(let text): text.contains("check") ? "البيانات غير صالحة" : "تعذر الطلب: \(text)"
        }
    }

    public static func label(_ kind: HubResource.Kind) -> String {
        switch kind {
        case .file: "ملف"
        case .recording: "محاضرة مسجلة"
        case .link: "رابط"
        case .book: "كتاب"
        case .pastWork: "أولدات"
        case .reference: "مرجع"
        case .note: "ملاحظة"
        case .group: "قروب المادة"
        }
    }
}
