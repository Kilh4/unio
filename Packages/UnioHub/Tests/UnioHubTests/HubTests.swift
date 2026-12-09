import Foundation
import Testing
@testable import UnioHub
import UnioCore
import UnioDomain
import UnioNetworking
import UnioSecurity

@Suite struct HubTests {
    let config = HubConfig(url: URL(string: "https://example.supabase.co")!, publishableKey: "sb_publishable_test")
    let t0 = Date(timeIntervalSince1970: 1_796_900_000)

    func response(_ status: Int, _ json: String) -> HTTPResponse {
        HTTPResponse(status: status, finalURL: nil, headers: [:], body: Data(json.utf8))
    }

    @Test func emailCodeSignInThenAuthorizedQuery() async throws {
        let http = MockHTTPClient { request in
            #expect(request.headers["apikey"] == "sb_publishable_test")
            switch request.url.path {
            case "/auth/v1/verify":
                #expect(request.headers["Authorization"] == nil)
                return MockHTTPClient.ok(#"{"access_token":"AT","refresh_token":"RT","expires_in":3600,"user":{"id":"u1"}}"#)
            case "/rest/v1/spaces":
                #expect(request.headers["Authorization"] == "Bearer AT")
                return MockHTTPClient.ok(#"[{"id":"s1","course_code":"PHYS102","title":"Physics","term":"First 2026","join_code":"AB12CD34","created_by":"u1"}]"#)
            default: return HTTPResponse(status: 404, finalURL: nil, headers: [:], body: Data())
            }
        }
        let store = InMemoryCredentialStore()
        let hub = SupabaseHub(config: config, http: http, credentials: store, clock: FixedDateProvider(t0))
        try await hub.verifyEmailCode(email: "a@example.com", code: "123456")
        #expect(await hub.currentUserID() == "u1")
        #expect(try store.data(for: .hubSession) != nil)
        let spaces = try await hub.mySpaces()
        #expect(spaces.first?.courseCode == CourseCode("PHYS102"))
        #expect(spaces.first?.joinCode == "AB12CD34")

        // Session survives a restart (read back from the Keychain store).
        let again = SupabaseHub(config: config, http: http, credentials: store, clock: FixedDateProvider(t0))
        #expect(await again.currentUserID() == "u1")
    }

    @Test func refreshesExpiredTokenAndSignsOutOnFailure() async throws {
        let clock = FixedDateProvider(t0)
        let store = InMemoryCredentialStore()
        let refreshOK = MockHTTPClient { request in
            if request.url.path == "/auth/v1/verify" || request.url.query?.contains("refresh_token") == true {
                return MockHTTPClient.ok(#"{"access_token":"AT2","refresh_token":"RT2","expires_in":3600,"user":{"id":"u1"}}"#)
            }
            #expect(request.headers["Authorization"] == "Bearer AT2")
            return MockHTTPClient.ok("[]")
        }
        let hub = SupabaseHub(config: config, http: refreshOK, credentials: store, clock: clock)
        try await hub.verifyEmailCode(email: "a@example.com", code: "1")
        clock.advance(by: 4000)
        _ = try await hub.mySpaces()

        let failing = MockHTTPClient { _ in HTTPResponse(status: 400, finalURL: nil, headers: [:], body: Data(#"{"error":"invalid_grant"}"#.utf8)) }
        let expired = SupabaseHub(config: config, http: failing, credentials: store, clock: FixedDateProvider(t0.addingTimeInterval(99_999)))
        await #expect(throws: HubError.notSignedIn) { try await expired.mySpaces() }
        #expect(try store.data(for: .hubSession) == nil)
    }

    @Test func joinWithBadCodeAndOversizedUpload() async throws {
        let http = MockHTTPClient { request in
            if request.url.path == "/auth/v1/verify" {
                return MockHTTPClient.ok(#"{"access_token":"AT","refresh_token":"RT","expires_in":3600,"user":{"id":"u1"}}"#)
            }
            return HTTPResponse(status: 400, finalURL: nil, headers: [:], body: Data(#"{"message":"invalid code"}"#.utf8))
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(), clock: FixedDateProvider(t0))
        try await hub.verifyEmailCode(email: "a@example.com", code: "1")
        await #expect(throws: HubError.invalidCode) { try await hub.joinSpace(code: "nope") }
        let space = HubSpace(id: "s1", courseCode: CourseCode("PHYS102"), title: "P", term: "", joinCode: "X", createdBy: "u1")
        await #expect(throws: HubError.fileTooLarge(maxBytes: SupabaseHub.maxUploadBytes)) {
            try await hub.upload(to: space, kind: .file, title: "big", description: "", fileName: "a.pdf", mimeType: "application/pdf",
                                 data: Data(count: Int(SupabaseHub.maxUploadBytes) + 1))
        }
    }

    @Test func uploadPutsFileThenInsertsRow() async throws {
        let http = MockHTTPClient { request in
            switch request.url.path {
            case "/auth/v1/verify":
                return MockHTTPClient.ok(#"{"access_token":"AT","refresh_token":"RT","expires_in":3600,"user":{"id":"u1"}}"#)
            case let p where p.hasPrefix("/storage/v1/object/hub/s1/"):
                #expect(p.hasSuffix("/Lecture_1____.pdf"))
                #expect(request.headers["Content-Type"] == "application/pdf")
                return MockHTTPClient.ok(#"{"Key":"hub/x"}"#)
            case "/rest/v1/resources":
                let body = try JSONSerialization.jsonObject(with: request.body ?? Data()) as? [String: Any]
                #expect(body?["kind"] as? String == "past_work")
                return MockHTTPClient.ok(#"[{"id":"r1","space_id":"s1","kind":"past_work","title":"Old exam","description":"","url":null,"storage_path":"s1/x/Lecture_1_.pdf","mime_type":"application/pdf","size_bytes":3,"uploaded_by":"u1","is_pinned":false,"is_hidden":false,"created_at":"2026-12-09T10:00:00.123456+00:00"}]"#)
            default: return HTTPResponse(status: 404, finalURL: nil, headers: [:], body: Data())
            }
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(), clock: FixedDateProvider(t0))
        try await hub.verifyEmailCode(email: "a@example.com", code: "1")
        let space = HubSpace(id: "s1", courseCode: CourseCode("PHYS102"), title: "P", term: "", joinCode: "X", createdBy: "u1")
        let resource = try await hub.upload(to: space, kind: .pastWork, title: "Old exam", description: "",
                                            fileName: "Lecture 1 (م).pdf", mimeType: "application/pdf", data: Data([1, 2, 3]))
        #expect(resource.kind == .pastWork)
        #expect(resource.sizeBytes == 3)
    }

    @Test func sanitizeKeepsSafeASCII() {
        #expect(SupabaseHub.sanitize("محاضرة 1.pdf") == "_______1.pdf")
        #expect(SupabaseHub.sanitize("../../etc") == "_.._.._etc")
    }
}

@Suite struct EmailLinkTests {
    @Test func parsesSupabaseLink() {
        let link = "https://abc.supabase.co/auth/v1/verify?token=pkce_123abc&type=signup&redirect_to=http://localhost:3000"
        let parsed = SupabaseHub.emailLinkToken("  \(link)\n")
        #expect(parsed?.tokenHash == "pkce_123abc")
        #expect(parsed?.type == "signup")
        #expect(SupabaseHub.emailLinkToken("123456") == nil)
    }
}

@Suite struct CommunityTests {
    let config = HubConfig(url: URL(string: "https://example.supabase.co")!, publishableKey: "sb_publishable_test")

    @Test func ratesUpsertAndReadsAnonymousSummaries() async throws {
        let http = MockHTTPClient { request in
            switch request.url.path {
            case "/auth/v1/verify":
                return MockHTTPClient.ok(#"{"access_token":"AT","refresh_token":"RT","expires_in":3600,"user":{"id":"u1"}}"#)
            case "/rest/v1/lecturer_ratings":
                let body = String(decoding: request.body ?? Data(), as: UTF8.self)
                #expect(request.url.query?.contains("on_conflict=lecturer_id,user_id") == true)
                #expect(request.headers["Prefer"] == "resolution=merge-duplicates")
                #expect(body.contains("\"explanation\":5") && body.contains("\"grading\":3") && body.contains("\"manner\":4"))
                return MockHTTPClient.ok("")
            case "/rest/v1/rpc/university_lecturer_summaries":
                #expect(String(decoding: request.body ?? Data(), as: UTF8.self).contains("\"p_university\":\"alasala\""))
                return MockHTTPClient.ok(#"[{"lecturer_id":"l1","ratings":2,"explanation":4.5,"grading":3.0,"manner":4.0}]"#)
            case "/rest/v1/rpc/community_feed":
                // Anonymous feed: the server answers `is_mine`, never the author's id.
                #expect(request.method == .post)
                #expect(String(decoding: request.body ?? Data(), as: UTF8.self).contains("\"p_university\":\"alasala\""))
                return MockHTTPClient.ok(#"[{"id":"p1","course_code":"MATH202","body":"الاختبار انتقل","created_at":"2026-12-09T09:00:00Z","is_mine":true},{"id":"p2","course_code":null,"body":"hi","created_at":"2026-12-09T08:00:00Z","is_mine":false}]"#)
            case "/rest/v1/posts":
                #expect(request.url.query?.contains("author_id") == false)
                #expect(String(decoding: request.body ?? Data(), as: UTF8.self).contains("\"university_id\":\"alasala\""))
                return MockHTTPClient.ok(#"[{"id":"p3","course_code":null,"body":"new","created_at":"2026-12-09T10:00:00Z"}]"#)
            default: return HTTPResponse(status: 404, finalURL: nil, headers: [:], body: Data())
            }
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(),
                              clock: FixedDateProvider(Date(timeIntervalSince1970: 1_796_900_000)))
        try await hub.verifyEmailCode(email: "a@example.com", code: "123456")
        let lecturer = Lecturer(id: "l1", name: "Dr. Test")
        try await hub.rate(lecturer, scores: LecturerScores(explanation: 5, grading: 3, manner: 4), courseCode: nil, comment: "")
        let summaries = try await hub.lecturerSummaries()
        #expect(summaries["l1"]?.count == 2)
        #expect(abs((summaries["l1"]?.average ?? 0) - 3.833) < 0.01)
        let posts = try await hub.posts(courseCode: nil, before: nil)
        #expect(posts.map(\.isMine) == [true, false])
        let published = try await hub.publish("new", courseCode: nil)
        #expect(published.isMine && published.id == "p3")
        await #expect(throws: HubError.self) {
            try await hub.rate(lecturer, scores: LecturerScores(explanation: 6, grading: 3, manner: 4), courseCode: nil, comment: "")
        }
    }
}

@Suite struct HubSessionTests {
    let config = HubConfig(url: URL(string: "https://example.supabase.co")!, publishableKey: "sb_publishable_test")

    /// Losing the network while refreshing must not sign the student out; a rejected refresh token must.
    @Test func refreshKeepsSessionWhenOfflineAndDropsItWhenRejected() async throws {
        let mode = LockedValue("offline")
        let http = MockHTTPClient { request in
            switch request.url.path {
            case "/auth/v1/verify":
                return MockHTTPClient.ok(#"{"access_token":"AT","refresh_token":"RT","expires_in":10,"user":{"id":"u1"}}"#)
            case "/auth/v1/token":
                if mode.value == "offline" { throw NetworkError.offline }
                return HTTPResponse(status: 400, finalURL: nil, headers: [:], body: Data(#"{"error":"invalid_grant"}"#.utf8))
            default:
                return MockHTTPClient.ok("[]")
            }
        }
        let hub = SupabaseHub(config: config, http: http, credentials: InMemoryCredentialStore(),
                              clock: FixedDateProvider(Date(timeIntervalSince1970: 1_796_900_000)))
        try await hub.verifyEmailCode(email: "a@example.com", code: "123456")
        await #expect(throws: NetworkError.self) { _ = try await hub.mySpaces() }
        #expect(await hub.currentUserID() == "u1")
        mode.value = "rejected"
        await #expect(throws: HubError.self) { _ = try await hub.mySpaces() }
        #expect(await hub.currentUserID() == nil)
    }
}

final class LockedValue<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: T
    init(_ value: T) { stored = value }
    var value: T {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
