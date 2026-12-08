import Foundation
import UnioCore
import UnioDomain
import UnioNetworking
import UnioPersistence
import UnioSecurity
import UnioSIS
import UnioSync

/// Composition root: the only place where concrete implementations are bound to protocols.
/// Hand-written on purpose (see ADR 0001): ~80 lines, no hidden singletons, fully explicit.
@MainActor
final class AppContainer {
    static let appGroup = "group.app.unio.ios"

    let flags: FeatureFlags
    let clock: any DateProvider
    let calendar: Calendar
    let credentials: any CredentialStore
    let cookieVault: SessionCookieVault
    let biometrics: any BiometricGate
    let database: UnioDatabase
    let cookieStorage: HTTPCookieStorage
    let sis: any SISDataSource
    let sync: SyncEngine

    lazy var scheduleRepository: any ScheduleRepository = LocalScheduleRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var transcriptRepository: any TranscriptRepository = LocalTranscriptRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var studentRepository: any StudentRepository = LocalStudentRepository(database: database)
    lazy var examRepository: any ExamRepository = LocalExamRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var attendanceRepository: any AttendanceRepository = LocalAttendanceRepository(database: database)

    private static var cached: AppContainer?

    /// One container per process (foreground UI and background refresh share the same database pool).
    static func shared() throws -> AppContainer {
        if let cached { return cached }
        let container = try AppContainer()
        cached = container
        return container
    }

    private init(flags: FeatureFlags = .phaseOne) throws {
        let clock = SystemDateProvider()
        let credentials = KeychainCredentialStore(accessGroup: nil)
        let vault = SessionCookieVault(store: credentials)

        let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let database = try UnioDatabase.onDisk(at: groupURL.appendingPathComponent("Unio/unio.sqlite"))

        // Dedicated cookie jar fed from the Keychain vault.
        let cookieStorage = HTTPCookieStorage.sharedCookieStorage(forGroupContainerIdentifier: Self.appGroup)
        for cookie in (try? vault.load()) ?? [] { cookieStorage.setCookie(cookie) }

        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = cookieStorage
        configuration.httpShouldSetCookies = true
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        let http = PoliteHTTPClient(base: URLSessionHTTPClient(session: URLSession(configuration: configuration)),
                                    allowlist: flags.googleIntegration ? .sisAndGoogle : .sisOnly)
        let sis = SISWebDataSource(client: http)

        self.flags = flags
        self.clock = clock
        self.calendar = UniversityCalendar.gregorian
        self.credentials = credentials
        self.cookieVault = vault
        self.biometrics = LocalBiometricGate()
        self.database = database
        self.cookieStorage = cookieStorage
        self.sis = sis
        self.sync = SyncEngine(remote: sis, database: database, now: { clock.now })
    }

    var hasSISSession: Bool { cookieVault.hasSession }

    func storeSession(_ cookies: [HTTPCookie]) {
        try? cookieVault.save(cookies)
        cookies.forEach(cookieStorage.setCookie)
    }

    func logout() async {
        cookieStorage.cookies?.forEach(cookieStorage.deleteCookie)
        try? await SecureEraser(store: credentials, eraseData: { [database] in try await database.eraseAll() }).eraseEverything()
    }
}
