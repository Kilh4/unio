import Foundation
import Testing
@testable import UnioSIS
import UnioNetworking

private final class ScriptedClient: HTTPClient, @unchecked Sendable {
    var responses: [HTTPResponse]
    var sent: [HTTPRequest] = []
    init(_ responses: [HTTPResponse]) { self.responses = responses }
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        sent.append(request)
        return responses.removeFirst()
    }
}

private func page(_ path: String, _ html: String = "<html></html>", status: Int = 200) -> HTTPResponse {
    HTTPResponse(status: status, finalURL: URL(string: "https://sis.example.edu\(path)"), headers: [:], body: Data(html.utf8))
}

@Suite struct SISLoginTests {
    let base = URL(string: "https://sis.example.edu")!

    @Test func successPostsFormThenVerifies() async throws {
        let client = ScriptedClient([page("/login/index.php"), page("/my/"), page("/sis/students/gradestranscript")])
        try await SISLoginService(client: client, baseURL: base).login(username: " s123 ", password: "pw")
        #expect(client.sent.count == 3)
        #expect(client.sent[1].method == .post)
        let body = String(decoding: client.sent[1].body ?? Data(), as: UTF8.self)
        #expect(body.contains("username=s123"))
        #expect(client.sent[2].method == .get)
    }

    @Test func wrongPasswordIsReported() async {
        let client = ScriptedClient([page("/login/index.php"),
                                     page("/login/index.php", "<span id=\"loginerrormessage\">Invalid login</span>")])
        await #expect(throws: SISLoginService.LoginError.invalidCredentials) {
            try await SISLoginService(client: client, baseURL: base).login(username: "s", password: "bad")
        }
    }

    @Test func bounceOnVerificationMeansNoSession() async {
        let client = ScriptedClient([page("/login/index.php"), page("/my/"), page("/login/index.php")])
        await #expect(throws: SISLoginService.LoginError.invalidCredentials) {
            try await SISLoginService(client: client, baseURL: base).login(username: "s", password: "pw")
        }
    }

    @Test func emptyFieldsNeverHitTheNetwork() async {
        let client = ScriptedClient([])
        await #expect(throws: SISLoginService.LoginError.invalidCredentials) {
            try await SISLoginService(client: client, baseURL: base).login(username: "", password: "")
        }
        #expect(client.sent.isEmpty)
    }
}
