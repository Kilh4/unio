import Foundation
import UnioDomain
import UnioNetworking

extension SupabaseHub: MarketService {
    private struct ListingRow: Decodable {
        let id: String, seller_id: String, title: String, details: String, price: Double, category: String, condition: String
        let course_code: String?, contact: String, photo_paths: [String], is_sold: Bool, created_at: String
    }

    private static let listingColumns =
        "id,seller_id,title,details,price,category,condition,course_code,contact,photo_paths,is_sold,created_at"

    private func listing(_ row: ListingRow, me: String?) -> MarketListing {
        MarketListing(id: row.id, title: row.title, details: row.details, price: row.price,
                      category: MarketListing.Category(rawValue: row.category) ?? .other,
                      condition: MarketListing.Condition(rawValue: row.condition) ?? .good,
                      courseCode: row.course_code.map(CourseCode.init), contact: row.contact, photoPaths: row.photo_paths,
                      isSold: row.is_sold, createdAt: Self.parseDate(row.created_at) ?? Date(timeIntervalSince1970: 0),
                      isMine: row.seller_id == me)
    }

    public func listings(before: Date?) async throws -> [MarketListing] {
        var query: [(String, String)] = [
            ("select", Self.listingColumns), ("university_id", "eq.\(universityID())"),
            ("order", "created_at.desc"), ("limit", String(Self.pageSize)),
        ]
        if let before { query.append(("created_at", "lt.\(Self.cursor(before))")) }
        let response = try await call(.get, "rest/v1/listings", query: query)
        let me = session?.userID
        return try decode([ListingRow].self, response).map { listing($0, me: me) }
    }

    /// How long a signed photo URL lives. Long enough for the CDN to help; photos are public within the hub anyway.
    static let photoURLLifetime: TimeInterval = 6 * 3600

    public func photoURLs(for paths: [String]) async throws -> [String: URL] {
        guard !paths.isEmpty else { return [:] }
        let now = clock.now
        var urls: [String: URL] = [:]
        var missing: [String] = []
        for path in paths {
            if let cached = signedPhotos[path], cached.expires.timeIntervalSince(now) > 600 { urls[path] = cached.url }
            else { missing.append(path) }
        }
        guard !missing.isEmpty else { return urls }
        struct Signed: Decodable { let path: String?; let signedURL: String? }
        let response = try await call(.post, "storage/v1/object/sign/market",
                                      json: SignBatch(expiresIn: Int(Self.photoURLLifetime), paths: Array(missing.prefix(200))))
        let expires = now.addingTimeInterval(Self.photoURLLifetime)
        for item in try decode([Signed].self, response) {
            guard let path = item.path, let signed = item.signedURL,
                  let url = URL(string: "storage/v1" + signed, relativeTo: config.url)?.absoluteURL else { continue }
            urls[path] = url
            signedPhotos[path] = (url, expires)
        }
        return urls
    }

    private struct SignBatch: Encodable { let expiresIn: Int; let paths: [String] }

    public func createListing(_ draft: MarketDraft) async throws -> MarketListing {
        guard draft.problems.isEmpty else { throw HubError.server("check") }
        guard let user = session?.userID else { throw HubError.notSignedIn }
        let listingID = UUID().uuidString.lowercased()
        var uploaded: [String] = []
        do {
            for (index, photo) in draft.photos.enumerated() {
                let path = "\(user)/\(listingID)/\(index).jpg"
                _ = try await call(.post, "storage/v1/object/market/\(path)", body: photo,
                                   headers: ["Content-Type": "image/jpeg", "x-upsert": "false",
                                             // Paths are never reused, so browsers and the CDN may keep photos for a week.
                                             "cache-control": "max-age=604800"])
                uploaded.append(path)
            }
            struct Row: Encodable {
                let id: String, title: String, details: String, price: Double, category: String, condition: String
                let course_code: String?, contact: String, photo_paths: [String], university_id: String
            }
            let row = Row(id: listingID, title: draft.trimmedTitle, details: draft.details, price: (draft.price * 100).rounded() / 100,
                          category: draft.category.rawValue, condition: draft.condition.rawValue,
                          course_code: draft.courseCode?.rawValue, contact: draft.trimmedContact, photo_paths: uploaded,
                          university_id: universityID())
            let response = try await call(.post, "rest/v1/listings", query: [("select", Self.listingColumns)], json: row,
                                          headers: ["Prefer": "return=representation"])
            guard let created = try decode([ListingRow].self, response).first else { throw HubError.server("create listing") }
            return listing(created, me: user)
        } catch {
            for path in uploaded { _ = try? await call(.delete, "storage/v1/object/market/\(path)") }
            throw error
        }
    }

    public func setSold(_ listing: MarketListing, _ sold: Bool) async throws {
        struct Patch: Encodable { let is_sold: Bool; let updated_at: String }
        _ = try await call(.patch, "rest/v1/listings", query: [("id", "eq.\(listing.id)")],
                           json: Patch(is_sold: sold, updated_at: ISO8601DateFormatter().string(from: clock.now)))
    }

    public func deleteListing(_ listing: MarketListing) async throws {
        _ = try await call(.delete, "rest/v1/listings", query: [("id", "eq.\(listing.id)")])
        for path in listing.photoPaths {
            _ = try? await call(.delete, "storage/v1/object/market/\(path)")
            signedPhotos[path] = nil
        }
    }

    public func reportListing(_ listing: MarketListing) async throws {
        _ = try await call(.post, "rest/v1/listing_reports", json: ["listing_id": listing.id])
    }
}

extension UnavailableHub: MarketService {
    public func listings(before: Date?) async throws -> [MarketListing] { [] }
    public func photoURLs(for paths: [String]) async throws -> [String: URL] { [:] }
    public func createListing(_ draft: MarketDraft) async throws -> MarketListing { throw HubError.notConfigured }
    public func setSold(_ listing: MarketListing, _ sold: Bool) async throws { throw HubError.notConfigured }
    public func deleteListing(_ listing: MarketListing) async throws { throw HubError.notConfigured }
    public func reportListing(_ listing: MarketListing) async throws { throw HubError.notConfigured }
}
