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
    /// Open course library (one per course code, anyone can join). It has no owner: whoever opened it first
    /// gets no extra rights, so only uploaders can delete their own items.
    public let isLibrary: Bool

    public init(id: String, courseCode: CourseCode, title: String, term: String, joinCode: String, createdBy: String,
                isLibrary: Bool = false) {
        self.id = id
        self.courseCode = courseCode
        self.title = title
        self.term = term
        self.joinCode = joinCode
        self.createdBy = createdBy
        self.isLibrary = isLibrary
    }

    private enum CodingKeys: String, CodingKey { case id, courseCode, title, term, joinCode, createdBy, isLibrary }

    // Spaces cached before `isLibrary` existed decode as private spaces.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), courseCode: try c.decode(CourseCode.self, forKey: .courseCode),
                  title: try c.decode(String.self, forKey: .title), term: try c.decode(String.self, forKey: .term),
                  joinCode: try c.decode(String.self, forKey: .joinCode), createdBy: try c.decode(String.self, forKey: .createdBy),
                  isLibrary: try c.decodeIfPresent(Bool.self, forKey: .isLibrary) ?? false)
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

// MARK: - Lecturers directory, ratings, community (crowd-sourced, shared through the hub)

public struct Lecturer: Hashable, Sendable, Codable, Identifiable {
    public let id: String
    public var name: String
    public var department: String
    public var email: String?
    public var phone: String?
    public var office: String
    public var officeHours: String
    public init(id: String, name: String, department: String = "", email: String? = nil, phone: String? = nil,
                office: String = "", officeHours: String = "") {
        self.id = id
        self.name = name
        self.department = department
        self.email = email
        self.phone = phone
        self.office = office
        self.officeHours = officeHours
    }
}

/// Students rate on three axes: الشرح، الدرجات، الأسلوب (1–5 each).
public struct LecturerScores: Hashable, Sendable, Codable {
    public var explanation: Int
    public var grading: Int
    public var manner: Int
    public init(explanation: Int, grading: Int, manner: Int) {
        self.explanation = explanation
        self.grading = grading
        self.manner = manner
    }
    public var isValid: Bool { [explanation, grading, manner].allSatisfy { (1...5).contains($0) } }
}

public struct LecturerSummary: Hashable, Sendable {
    public let lecturerID: String
    public let count: Int
    public let explanation: Double
    public let grading: Double
    public let manner: Double
    public init(lecturerID: String, count: Int, explanation: Double, grading: Double, manner: Double) {
        self.lecturerID = lecturerID
        self.count = count
        self.explanation = explanation
        self.grading = grading
        self.manner = manner
    }
    public var average: Double { (explanation + grading + manner) / 3 }
}

public struct LecturerReview: Hashable, Sendable, Identifiable {
    public let id: String
    public let scores: LecturerScores
    public let courseCode: CourseCode?
    public let comment: String
    public let createdAt: Date
    public init(id: String, scores: LecturerScores, courseCode: CourseCode?, comment: String, createdAt: Date) {
        self.id = id
        self.scores = scores
        self.courseCode = courseCode
        self.comment = comment
        self.createdAt = createdAt
    }
}

public struct CommunityPost: Hashable, Sendable, Identifiable {
    public let id: String
    public let courseCode: CourseCode?
    public let body: String
    public let createdAt: Date
    public let isMine: Bool
    public init(id: String, courseCode: CourseCode?, body: String, createdAt: Date, isMine: Bool) {
        self.id = id
        self.courseCode = courseCode
        self.body = body
        self.createdAt = createdAt
        self.isMine = isMine
    }
}

/// Directory, ratings and community feed. Same identity and server as `HubService`.
public protocol CommunityService: Sendable {
    func lecturers() async throws -> [Lecturer]
    func saveLecturer(_ lecturer: Lecturer) async throws -> Lecturer
    func lecturerSummaries() async throws -> [String: LecturerSummary]
    func reviews(for lecturer: Lecturer) async throws -> [LecturerReview]
    func rate(_ lecturer: Lecturer, scores: LecturerScores, courseCode: CourseCode?, comment: String) async throws
    /// Newest first, one page at a time: pass the last post's `createdAt` as `before` for the next page.
    func posts(courseCode: CourseCode?, before: Date?) async throws -> [CommunityPost]
    func publish(_ body: String, courseCode: CourseCode?) async throws -> CommunityPost
    func deletePost(_ post: CommunityPost) async throws
    func reportPost(_ post: CommunityPost) async throws
}

// MARK: - Campus market («حراج الجامعة»)

public struct MarketListing: Hashable, Sendable, Identifiable {
    public enum Category: String, CaseIterable, Sendable, Identifiable {
        case book, notes, tools, electronics, uniform, furniture, other
        public var id: String { rawValue }
    }

    public enum Condition: String, CaseIterable, Sendable, Identifiable {
        case new, likeNew = "like_new", good, fair
        public var id: String { rawValue }
    }

    public let id: String
    public var title: String
    public var details: String
    /// Saudi riyals. 0 means the item is given away for free.
    public var price: Double
    public var category: Category
    public var condition: Condition
    public var courseCode: CourseCode?
    /// What the seller chose to show buyers: a phone/WhatsApp number or a handle.
    public var contact: String
    public var photoPaths: [String]
    public var isSold: Bool
    public let createdAt: Date
    public let isMine: Bool

    public init(id: String, title: String, details: String, price: Double, category: Category, condition: Condition,
                courseCode: CourseCode?, contact: String, photoPaths: [String], isSold: Bool, createdAt: Date, isMine: Bool) {
        self.id = id
        self.title = title
        self.details = details
        self.price = price
        self.category = category
        self.condition = condition
        self.courseCode = courseCode
        self.contact = contact
        self.photoPaths = photoPaths
        self.isSold = isSold
        self.createdAt = createdAt
        self.isMine = isMine
    }

    public var isFree: Bool { price <= 0 }

    /// A WhatsApp deep link when the contact looks like a Saudi mobile number (05xxxxxxxx or 9665xxxxxxxx).
    public var whatsAppURL: URL? {
        // wholeNumberValue also maps Arabic-Indic digits (٠٥...) to 0-9.
        let digits = contact.compactMap(\.wholeNumberValue).map(String.init).joined()
        let international: String
        if digits.hasPrefix("05"), digits.count == 10 {
            international = "966" + digits.dropFirst()
        } else if digits.hasPrefix("9665"), digits.count == 12 {
            international = digits
        } else {
            return nil
        }
        return URL(string: "https://wa.me/\(international)")
    }
}

/// A new listing before it is published. Photos are JPEG data, already downscaled by the app.
public struct MarketDraft: Sendable, Equatable {
    public static let maxPhotos = 4
    public static let maxPhotoBytes = 5 * 1024 * 1024

    public var title = ""
    public var details = ""
    public var price: Double = 0
    public var category: MarketListing.Category = .book
    public var condition: MarketListing.Condition = .good
    public var courseCode: CourseCode?
    public var contact = ""
    public var photos: [Data] = []

    public init() {}

    public var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var trimmedContact: String { contact.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Mirrors the database checks so the form can explain problems before sending.
    public var problems: [Problem] {
        var list: [Problem] = []
        if !(3...80).contains(trimmedTitle.count) { list.append(.title) }
        if details.count > 1000 { list.append(.details) }
        if price < 0 || price > 100_000 { list.append(.price) }
        if !(3...80).contains(trimmedContact.count) { list.append(.contact) }
        if photos.count > Self.maxPhotos || photos.contains(where: { $0.count > Self.maxPhotoBytes }) { list.append(.photos) }
        return list
    }

    public enum Problem: Sendable, Equatable { case title, details, price, contact, photos }
}

public protocol MarketService: Sendable {
    /// Newest first, one page at a time: pass the last listing's `createdAt` as `before` for the next page.
    func listings(before: Date?) async throws -> [MarketListing]
    /// Short-lived URLs for listing photos, keyed by storage path.
    func photoURLs(for paths: [String]) async throws -> [String: URL]
    func createListing(_ draft: MarketDraft) async throws -> MarketListing
    func setSold(_ listing: MarketListing, _ sold: Bool) async throws
    func deleteListing(_ listing: MarketListing) async throws
    func reportListing(_ listing: MarketListing) async throws
}
