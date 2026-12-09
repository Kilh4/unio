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
