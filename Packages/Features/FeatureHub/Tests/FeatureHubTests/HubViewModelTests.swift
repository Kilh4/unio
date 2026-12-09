import Foundation
import Testing
@testable import FeatureHub
import UnioDomain
import UnioPreviewSupport

final class FakeHub: HubService, @unchecked Sendable {
    let isConfigured = true
    var user: String?
    var spaces: [HubSpace] = []
    var items: [HubResource] = []

    func currentUserID() async -> String? { user }
    func sendEmailCode(to email: String) async throws {}
    func verifyEmailCode(email: String, code: String) async throws {
        guard code == "123456" else { throw HubError.server("Token has expired or is invalid") }
        user = "u1"
    }
    func signInWithApple(idToken: String, nonce: String) async throws { user = "u1" }
    func signOut() async { user = nil }
    func mySpaces() async throws -> [HubSpace] { spaces }
    func createSpace(courseCode: CourseCode, title: String, term: String) async throws -> HubSpace {
        let s = HubSpace(id: UUID().uuidString, courseCode: courseCode, title: title, term: term, joinCode: "ABCD1234", createdBy: user ?? "")
        spaces.append(s)
        return s
    }
    func joinSpace(code: String) async throws -> HubSpace { throw HubError.invalidCode }
    func leaveSpace(_ space: HubSpace) async throws {}
    func openCourseSpace(code: CourseCode, title: String) async throws -> HubSpace {
        if let s = spaces.first(where: { $0.courseCode == code }) { return s }
        return try await createSpace(courseCode: code, title: title, term: "")
    }
    func resources(in space: HubSpace) async throws -> [HubResource] { items }
    func addLink(to space: HubSpace, kind: HubResource.Kind, title: String, description: String, url: URL) async throws -> HubResource {
        HubResource(id: "r\(items.count)", spaceID: space.id, kind: kind, title: title, description: description, url: url,
                    storagePath: nil, mimeType: nil, sizeBytes: nil, uploadedBy: user ?? "", isPinned: false, isHidden: false, createdAt: Date())
    }
    func upload(to space: HubSpace, kind: HubResource.Kind, title: String, description: String, fileName: String, mimeType: String, data: Data) async throws -> HubResource {
        throw HubError.fileTooLarge(maxBytes: 1)
    }
    func downloadURL(for resource: HubResource) async throws -> URL { resource.url! }
    func setPinned(_ resource: HubResource, _ pinned: Bool) async throws {}
    func report(_ resource: HubResource, reason: String) async throws {}
    func delete(_ resource: HubResource) async throws {}
}

@MainActor
@Suite struct HubViewModelTests {
    @Test func signInCreateSpaceAndAddLink() async {
        let hub = FakeHub()
        let model = HubViewModel(hub: hub, schedule: MockScheduleRepository())
        await model.start()
        #expect(model.phase == .signedOut)
        model.email = "student@example.com"
        await model.sendCode()
        #expect(model.phase == .awaitingCode)
        model.code = "12 34 56"
        await model.verifyCode()
        #expect(model.phase == .signedIn)

        let course = model.coursesWithoutSpace[0]
        await model.createSpace(for: course, term: "First 2026")
        #expect(model.spaces.count == 1)
        #expect(model.coursesWithoutSpace.contains(course) == false)
        #expect(model.message?.contains("ABCD1234") == true)

        await model.open(model.spaces[0])
        await model.addLink(kind: .recording, title: "Lecture 3", description: "", url: "http://insecure")
        #expect(model.message == "الرابط لازم يبدأ بـ https://")
        await model.addLink(kind: .recording, title: "Lecture 3", description: "", url: "https://youtu.be/x")
        #expect(model.resources.first?.kind == .recording)
        #expect(model.canModerate(model.resources[0]))

        model.joinCode = "WRONG123"
        await model.join()
        #expect(model.message == "الكود غير صحيح")

        await model.upload(kind: .file, title: "", fileName: "big.mp4", mimeType: "video/mp4", data: Data())
        #expect(model.message?.contains("50") == true)
    }

    /// In an open course library the student who opened it first gets no rights over other students' items.
    @Test func libraryOpenerCannotModerateOthers() async {
        let hub = FakeHub()
        hub.user = "u1"
        let library = HubSpace(id: "lib", courseCode: CourseCode("MATH202"), title: "MATH202", term: "", joinCode: "LIB00001",
                               createdBy: "u1", isLibrary: true)
        let privateSpace = HubSpace(id: "grp", courseCode: CourseCode("MATH202"), title: "Group", term: "", joinCode: "GRP00001",
                                    createdBy: "u1")
        hub.spaces = [library, privateSpace]
        func item(by user: String, in space: HubSpace) -> HubResource {
            HubResource(id: "\(space.id)-\(user)", spaceID: space.id, kind: .link, title: "x", description: "", url: nil,
                        storagePath: nil, mimeType: nil, sizeBytes: nil, uploadedBy: user, isPinned: false, isHidden: false, createdAt: Date())
        }
        let model = HubViewModel(hub: hub, schedule: MockScheduleRepository())
        await model.start()
        await model.open(library)
        #expect(model.canModerate(item(by: "u1", in: library)))
        #expect(!model.canModerate(item(by: "u2", in: library)))
        await model.open(privateSpace)
        #expect(model.canModerate(item(by: "u2", in: privateSpace)))
    }
}
