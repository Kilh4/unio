import Foundation
import Testing
@testable import UnioGoogle
import UnioCore
import UnioDomain
import UnioNetworking
import UnioSecurity

@Suite struct CryptoTests {
    @Test func sha256KnownVector() {
        let hex = SHA256.hash(Data("abc".utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(hex == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let long = SHA256.hash(Data(String(repeating: "a", count: 1000).utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(long == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    }

    @Test func pkceMatchesRFC7636Example() {
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }
}

@Suite struct OAuthTests {
    let config = GoogleOAuthConfig(clientID: "123-abc.apps.googleusercontent.com")

    @Test func redirectUsesReversedClientID() {
        #expect(config.redirectURI == "com.googleusercontent.apps.123-abc:/oauth2redirect")
    }

    @Test func fullFlowStoresRefreshTokenAndRefreshes() async throws {
        let allScopes = GoogleScope.allCases.map(\.rawValue).joined(separator: " ")
        let http = MockHTTPClient { request in
            let body = String(decoding: request.body ?? Data(), as: UTF8.self)
            #expect(request.url.host == "oauth2.googleapis.com")
            if body.contains("grant_type=authorization_code") {
                #expect(body.contains("code_verifier="))
                return MockHTTPClient.ok(#"{"access_token":"A1","expires_in":3600,"refresh_token":"R1","scope":"\#(allScopes)"}"#)
            }
            #expect(body.contains("refresh_token=R1"))
            return MockHTTPClient.ok(#"{"access_token":"A2","expires_in":3600}"#)
        }
        let store = InMemoryCredentialStore()
        let clock = FixedDateProvider(Date(timeIntervalSince1970: 1_000_000))
        let auth = GoogleAuthService(config: config, http: http, credentials: store, clock: clock)

        let url = await auth.beginAuthorization()
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        let state = items.first { $0.name == "state" }!.value!
        #expect(items.first { $0.name == "code_challenge_method" }?.value == "S256")
        #expect(items.first { $0.name == "scope" }!.value!.contains("gmail.readonly"))

        try await auth.completeAuthorization(callback: URL(string: "\(config.redirectURI)?code=C&state=\(state)")!)
        #expect(try store.data(for: .googleRefreshToken) == Data("R1".utf8))
        #expect(try await auth.accessToken() == "A1")

        clock.advance(by: 4000)
        #expect(try await auth.accessToken() == "A2")
    }

    @Test func rejectsWrongState() async {
        let auth = GoogleAuthService(config: config, http: MockHTTPClient { _ in MockHTTPClient.ok("{}") },
                                     credentials: InMemoryCredentialStore(), clock: SystemDateProvider())
        _ = await auth.beginAuthorization()
        await #expect(throws: GoogleAuthError.stateMismatch) {
            try await auth.completeAuthorization(callback: URL(string: "x:/cb?code=C&state=evil")!)
        }
    }

    @Test func invalidGrantSignsOut() async throws {
        let store = InMemoryCredentialStore()
        try store.set(Data("old".utf8), for: .googleRefreshToken)
        let http = MockHTTPClient { _ in HTTPResponse(status: 400, finalURL: nil, headers: [:], body: Data(#"{"error":"invalid_grant"}"#.utf8)) }
        let auth = GoogleAuthService(config: config, http: http, credentials: store, clock: SystemDateProvider())
        await #expect(throws: GoogleAuthError.notSignedIn) { try await auth.accessToken() }
        #expect(try store.data(for: .googleRefreshToken) == nil)
    }
}

@Suite struct MapperTests {
    @Test func gmailPrefersPlainTextAndReadsUnread() throws {
        let plain = Data("موعد الاختبار النهائي لمادة ENGL201 يوم الأحد".utf8).base64URLEncoded
        let json = """
        {"id":"m1","labelIds":["INBOX","UNREAD"],"internalDate":"1765000000000","snippet":"s",
         "payload":{"mimeType":"multipart/alternative","headers":[{"name":"Subject","value":"تنبيه"},{"name":"From","value":"\\"Exams Office\\" <exams@example.edu>"}],
          "parts":[{"mimeType":"text/html","body":{"data":"\(Data("<p>html</p>".utf8).base64URLEncoded)"}},
                   {"mimeType":"text/plain","body":{"data":"\(plain)"}}]}}
        """
        let message = try JSONDecoder().decode(GmailMessage.self, from: Data(json.utf8))
        let a = try #require(GmailMapper.announcement(from: message))
        #expect(a.title == "تنبيه")
        #expect(a.sender == "Exams Office")
        #expect(a.body.contains("ENGL201"))
        #expect(a.isRead == false)
        #expect(a.source == .email)
    }

    @Test func htmlStrip() {
        #expect(HTMLText.strip("<style>x</style><p>Hello&nbsp;<b>World</b></p><br>Bye") == "Hello World\n\nBye")
    }

    @Test func classroomMatchesCourseCodeAndMapsState() {
        let course = ClassroomCourse(id: "1", name: "Physics 1 - PHYS 102", section: "S3", alternateLink: nil, courseState: "ACTIVE")
        let code = ClassroomMapper.courseCode(for: course, known: [CourseCode("ENGL201"), CourseCode("PHYS102")])
        #expect(code == CourseCode("PHYS102"))
        let work = ClassroomCourseWork(id: "w", courseId: "1", title: "HW1", description: nil,
                                       dueDate: ClassroomDate(year: 2026, month: 12, day: 10),
                                       dueTime: ClassroomTime(hours: 20, minutes: 59), alternateLink: nil, creationTime: nil)
        let done = ClassroomMapper.assignment(work, submission: ClassroomSubmission(courseWorkId: "w", state: "TURNED_IN", late: false), courseCode: code)
        #expect(done.state == .turnedIn)
        #expect(done.dueDate == Date(timeIntervalSince1970: 1_796_936_340))
        let open = ClassroomMapper.assignment(work, submission: nil, courseCode: code)
        #expect(open.state == .assigned)
    }
}
