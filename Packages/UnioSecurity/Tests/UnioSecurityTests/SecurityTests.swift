import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import UnioSecurity

struct SecurityTests {
    @Test func cookieVaultKeepsOnlySISCookies() throws {
        let store = InMemoryCredentialStore()
        let vault = SessionCookieVault(store: store)
        let sis = HTTPCookie(properties: [.name: "MoodleSession", .value: "abc", .domain: "sis.alasala.edu.sa", .path: "/"])!
        let other = HTTPCookie(properties: [.name: "tracker", .value: "x", .domain: "ads.example.com", .path: "/"])!
        let lookalike = HTTPCookie(properties: [.name: "MoodleSessionX", .value: "y", .domain: "evilsis.alasala.edu.sa", .path: "/"])!
        try vault.save([sis, other, lookalike])
        let loaded = try vault.load()
        #expect(loaded.map(\.name) == ["MoodleSession"])
        #expect(vault.hasSession)
        try vault.clear()
        #expect(!vault.hasSession)
    }

    @Test func eraserWipesSecretsAndData() async throws {
        let store = InMemoryCredentialStore()
        try store.set(Data("t".utf8), for: .moodleToken)
        let flag = Flag()
        try await SecureEraser(store: store, eraseData: { flag.set() }).eraseEverything()
        #expect(try store.data(for: .moodleToken) == nil)
        #expect(flag.value)
    }
}

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var raised = false
    func set() { lock.withLock { raised = true } }
    var value: Bool { lock.withLock { raised } }
}
