import Foundation
import Testing
import UnioCore
import UnioDomain
import UnioNetworking
import UnioSecurity
@testable import UnioHub

@Suite struct MarketTests {
    let config = HubConfig(url: URL(string: "https://example.supabase.co")!, publishableKey: "sb_publishable_test")
    let signIn = #"{"access_token":"AT","refresh_token":"RT","expires_in":3600,"user":{"id":"u1"}}"#

    private func draft() -> MarketDraft {
        var d = MarketDraft()
        d.title = "كتاب فيزياء ١"
        d.price = 40
        d.contact = "0500000000"
        d.photos = [Data([0xFF, 0xD8, 0xFF])]
        return d
    }

    @Test func createUploadsPhotosUnderOwnFolderThenInserts() async throws {
        let http = MockHTTPClient { [signIn] request in
            if request.url.path == "/auth/v1/verify" { return MockHTTPClient.ok(signIn) }
            if request.url.path.hasPrefix("/storage/v1/object/market/u1/") { return MockHTTPClient.ok("{}") }
            if request.url.path == "/rest/v1/listings" {
                let body = String(decoding: request.body ?? Data(), as: UTF8.self)
                #expect(body.contains("\"photo_paths\":[\"u1\\/") || body.contains("\"photo_paths\":[\"u1/"))
                return MockHTTPClient.ok(#"[{"id":"x","seller_id":"u1","title":"كتاب فيزياء ١","details":"","price":40,"category":"book","condition":"good","course_code":null,"contact":"0500000000","photo_paths":["u1/x/0.jpg"],"is_sold":false,"created_at":"2026-12-09T09:00:00Z"}]"#)
            }
            return HTTPResponse(status: 404, finalURL: nil, headers: [:], body: Data())
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(),
                              clock: FixedDateProvider(Date(timeIntervalSince1970: 1_796_900_000)))
        try await hub.verifyEmailCode(email: "a@example.com", code: "123456")
        let listing = try await hub.createListing(draft())
        #expect(listing.isMine && listing.price == 40 && listing.category == .book)
        #expect(listing.whatsAppURL?.absoluteString == "https://wa.me/966500000000")
    }

    @Test func failedInsertRemovesUploadedPhotos() async throws {
        let http = MockHTTPClient { [signIn] request in
            if request.url.path == "/auth/v1/verify" { return MockHTTPClient.ok(signIn) }
            if request.url.path.hasPrefix("/storage/v1/object/market/") { return MockHTTPClient.ok("{}") }
            return HTTPResponse(status: 400, finalURL: nil, headers: [:], body: Data(#"{"message":"bad"}"#.utf8))
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(),
                              clock: FixedDateProvider(Date(timeIntervalSince1970: 1_796_900_000)))
        try await hub.verifyEmailCode(email: "a@example.com", code: "123456")
        await #expect(throws: HubError.self) { _ = try await hub.createListing(draft()) }
        let deletes = await http.requests.filter { $0.method == .delete && $0.url.path.hasPrefix("/storage/v1/object/market/u1/") }
        #expect(deletes.count == 1)
    }

    @Test func signedPhotoURLsAreReusedUntilNearExpiry() async throws {
        let http = MockHTTPClient { [signIn] request in
            if request.url.path == "/auth/v1/verify" { return MockHTTPClient.ok(signIn) }
            if request.url.path == "/storage/v1/object/sign/market" {
                return MockHTTPClient.ok(#"[{"path":"u1/x/0.jpg","signedURL":"/object/sign/market/u1/x/0.jpg?token=t"}]"#)
            }
            return HTTPResponse(status: 404, finalURL: nil, headers: [:], body: Data())
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(),
                              clock: FixedDateProvider(Date(timeIntervalSince1970: 1_796_900_000)))
        try await hub.verifyEmailCode(email: "a@example.com", code: "123456")
        let first = try await hub.photoURLs(for: ["u1/x/0.jpg"])
        let second = try await hub.photoURLs(for: ["u1/x/0.jpg"])
        #expect(first == second)
        #expect(first["u1/x/0.jpg"]?.absoluteString == "https://example.supabase.co/storage/v1/object/sign/market/u1/x/0.jpg?token=t")
        let signs = await http.requests.filter { $0.url.path == "/storage/v1/object/sign/market" }
        #expect(signs.count == 1)
    }

    @Test func draftValidationAndArabicDigits() {
        var d = MarketDraft()
        #expect(d.problems.contains(.title) && d.problems.contains(.contact))
        d.title = "آلة حاسبة"
        d.contact = "٠٥٠٠٠٠٠٠٠٠"
        #expect(d.problems.isEmpty)
        let l = MarketListing(id: "1", title: "t", details: "", price: 0, category: .tools, condition: .new, courseCode: nil,
                              contact: d.contact, photoPaths: [], isSold: false, createdAt: .now, isMine: false)
        #expect(l.isFree && l.whatsAppURL?.absoluteString == "https://wa.me/966500000000")
        let handle = MarketListing(id: "2", title: "t", details: "", price: 5, category: .other, condition: .fair, courseCode: nil,
                                   contact: "@seller", photoPaths: [], isSold: false, createdAt: .now, isMine: false)
        #expect(handle.whatsAppURL == nil)
    }
}
