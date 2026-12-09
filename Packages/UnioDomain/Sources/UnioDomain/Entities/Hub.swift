import Foundation

/// Shared course space (Unio Hub). Separate identity from the SIS; see ADR 0004.
public struct HubSpace: Hashable, Sendable, Codable, Identifiable {
    public let id: String
    public let courseCode: CourseCode
    public let title: String
    public let term: String
    /// Only returned to members; share it to invite classmates or the lecturer.
    public let joinCode: String
    public let createdBy: String

    public init(id: String, courseCode: CourseCode, title: String, term: String, joinCode: String, createdBy: String) {
        self.id = id
        self.courseCode = courseCode
        self.title = title
        self.term = term
        self.joinCode = joinCode
        self.createdBy = createdBy
    }
}

public struct HubResource: Hashable, Sendable, Codable, Identifiable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case file, recording, link, book, pastWork = "past_work", reference, note, group
    }
    public let id: String
    public let spaceID: String
    public let kind: Kind
    public let title: String
    public let description: String
    public let url: URL?
    public let storagePath: String?
    public let mimeType: String?
    public let sizeBytes: Int64?
    public let uploadedBy: String
    public var isPinned: Bool
    public var isHidden: Bool
    public let createdAt: Date

    public init(id: String, spaceID: String, kind: Kind, title: String, description: String, url: URL?, storagePath: String?,
                mimeType: String?, sizeBytes: Int64?, uploadedBy: String, isPinned: Bool, isHidden: Bool, createdAt: Date) {
        self.id = id
        self.spaceID = spaceID
        self.kind = kind
        self.title = title
        self.description = description
        self.url = url
        self.storagePath = storagePath
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
        self.uploadedBy = uploadedBy
        self.isPinned = isPinned
        self.isHidden = isHidden
        self.createdAt = createdAt
    }
}

public enum HubError: Error, Sendable, Equatable {
    case notConfigured
    case notSignedIn
    case invalidCode
    case fileTooLarge(maxBytes: Int64)
    case forbidden
    case server(String)
}

public protocol HubService: Sendable {
    var isConfigured: Bool { get }
    func currentUserID() async -> String?
    func sendEmailCode(to email: String) async throws
    func verifyEmailCode(email: String, code: String) async throws
    func signInWithApple(idToken: String, nonce: String) async throws
    func signOut() async
    func mySpaces() async throws -> [HubSpace]
    func createSpace(courseCode: CourseCode, title: String, term: String) async throws -> HubSpace
    func joinSpace(code: String) async throws -> HubSpace
    /// The open library for a course code (one per course, shared by every student and lecturer). Joins it.
    func openCourseSpace(code: CourseCode, title: String) async throws -> HubSpace
    func leaveSpace(_ space: HubSpace) async throws
    func resources(in space: HubSpace) async throws -> [HubResource]
    func addLink(to space: HubSpace, kind: HubResource.Kind, title: String, description: String, url: URL) async throws -> HubResource
    func upload(to space: HubSpace, kind: HubResource.Kind, title: String, description: String,
                fileName: String, mimeType: String, data: Data) async throws -> HubResource
    func downloadURL(for resource: HubResource) async throws -> URL
    func setPinned(_ resource: HubResource, _ pinned: Bool) async throws
    func report(_ resource: HubResource, reason: String) async throws
    func delete(_ resource: HubResource) async throws
}
