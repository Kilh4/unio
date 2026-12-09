import Foundation
import UnioAnnouncements
import UnioCore
import UnioDomain
import UnioGoogle
import UnioHub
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
    /// Native SIS sign-in on the raw SIS session (same cookie jar, no login-redirect detection).
    let sisLogin: SISLoginService
    let sync: SyncEngine
    /// Present only when this build has a Google OAuth client ID (Info.plist `UNIO_GOOGLE_CLIENT_ID`).
    let googleAuth: GoogleAuthService?
    let feedSync: FeedSyncEngine
    /// Shared course spaces (Supabase). Separate identity; never sees SIS credentials.
    let hub: any HubService
    /// Same Supabase client as `hub` (one identity): lecturers, ratings, community feed, campus market.
    let community: any CommunityService
    let market: any MarketService

    lazy var scheduleRepository: any ScheduleRepository = LocalScheduleRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var transcriptRepository: any TranscriptRepository = LocalTranscriptRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var studentRepository: any StudentRepository = LocalStudentRepository(database: database)
    lazy var examRepository: any ExamRepository = LocalExamRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var attendanceRepository: any AttendanceRepository = LocalAttendanceRepository(database: database)
    lazy var financeRepository: any FinanceRepository = LocalFinanceRepository(database: database, now: { [clock = self.clock] in clock.now })
    lazy var announcementRepository: any AnnouncementRepository = LocalAnnouncementRepository(database: database)
    lazy var assignmentRepository: any AssignmentRepository = LocalAssignmentRepository(database: database)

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
        // With free (personal team) signing there is no App Group: fall back to the app's own cookie jar.
        let hasAppGroup = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup) != nil
        let cookieStorage = hasAppGroup ? HTTPCookieStorage.sharedCookieStorage(forGroupContainerIdentifier: Self.appGroup)
                                        : HTTPCookieStorage.shared
        for cookie in (try? vault.load()) ?? [] { cookieStorage.setCookie(cookie) }

        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = cookieStorage
        configuration.httpShouldSetCookies = true
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        // The SIS session never talks to anything but the SIS host.
        let sisRaw = URLSessionHTTPClient(session: URLSession(configuration: configuration))
        let http = PoliteHTTPClient(base: sisRaw, allowlist: .sisOnly)
        let sis = SISWebDataSource(client: http)

        // Google: a separate ephemeral session with no cookies and a Google-only allowlist.
        var googleAuth: GoogleAuthService?
        var sources: [any FeedSource] = []
        if let config = GoogleOAuthConfig.fromBundle() {
            let googleConfiguration = URLSessionConfiguration.ephemeral
            googleConfiguration.httpCookieStorage = nil
            googleConfiguration.urlCache = nil
            googleConfiguration.timeoutIntervalForRequest = 30
            let googleHTTP = PoliteHTTPClient(base: URLSessionHTTPClient(session: URLSession(configuration: googleConfiguration)),
                                              allowlist: .googleOnly, limiter: RateLimiter(minimumInterval: .milliseconds(250)))
            let auth = GoogleAuthService(config: config, http: googleHTTP, credentials: credentials, clock: clock)
            googleAuth = auth
            sources.append(GoogleFeedSource(auth: auth, api: GoogleAPIClient(http: googleHTTP, auth: auth), options: {
                let defaults = UserDefaults.standard
                return .init(gmail: defaults.object(forKey: "settings.google.gmail") as? Bool ?? true,
                             classroom: defaults.object(forKey: "settings.google.classroom") as? Bool ?? true)
            }))
        }
        let summarizer: any AnnouncementSummarizer = {
            #if canImport(FoundationModels)
            if #available(iOS 26.0, *), flags.onDeviceSummaries { return OnDeviceSummarizer() }
            #endif
            return ExtractiveSummarizer()
        }()

        self.flags = flags
        self.clock = clock
        self.calendar = UniversityCalendar.gregorian
        self.credentials = credentials
        self.cookieVault = vault
        self.biometrics = LocalBiometricGate()
        self.database = database
        self.cookieStorage = cookieStorage
        self.sis = sis
        self.sisLogin = SISLoginService(client: sisRaw)
        self.sync = SyncEngine(remote: sis, finance: sis, database: database, now: { clock.now })
        if let hubConfig = HubConfig.fromBundle() {
            let hubConfiguration = URLSessionConfiguration.ephemeral
            hubConfiguration.httpCookieStorage = nil
            hubConfiguration.urlCache = nil
            hubConfiguration.timeoutIntervalForRequest = 120
            let hubHTTP = PoliteHTTPClient(base: URLSessionHTTPClient(session: URLSession(configuration: hubConfiguration)),
                                           allowlist: HostAllowlist(hosts: [hubConfig.host]),
                                           limiter: RateLimiter(minimumInterval: .milliseconds(100)))
            let supabase = SupabaseHub(config: hubConfig, http: hubHTTP, credentials: credentials, clock: clock,
                                       universityID: { AppContainer.currentUniversity.id })
            self.hub = supabase
            self.community = supabase
            self.market = supabase
        } else {
            let unavailable = UnavailableHub()
            self.hub = unavailable
            self.community = unavailable
            self.market = unavailable
        }
        self.googleAuth = googleAuth
        self.feedSync = FeedSyncEngine(sources: sources, database: database,
                                       engine: AnnouncementEngine(summarizer: summarizer), now: { clock.now })
    }

    var hasSISSession: Bool { cookieVault.hasSession }

    func storeSession(_ cookies: [HTTPCookie]) {
        try? cookieVault.save(cookies)
        cookies.forEach(cookieStorage.setCookie)
    }

    /// Signs in natively, stores the verified session cookies, and (optionally) the credentials in the Keychain.
    func signInToSIS(username: String, password: String, remember: Bool) async throws(SISLoginService.LoginError) {
        try await sisLogin.login(username: username, password: password)
        let cookies = cookieStorage.cookies(for: Self.sisURL) ?? []
        try? cookieVault.save(cookies)
        if remember, let data = try? JSONEncoder().encode(SISCredentials(username: username, password: password)) {
            try? credentials.set(data, for: .sisPassword)
        } else {
            try? credentials.remove(.sisPassword)
        }
    }

    var hasSavedSISCredentials: Bool { (try? credentials.data(for: .sisPassword)) != nil }

    /// Silent re-login with Keychain credentials when the SIS session expired. Wrong password → forget it.
    func reloginIfPossible() async -> Bool {
        guard let data = try? credentials.data(for: .sisPassword),
              let saved = try? JSONDecoder().decode(SISCredentials.self, from: data) else { return false }
        do {
            try await signInToSIS(username: saved.username, password: saved.password, remember: true)
            return true
        } catch .invalidCredentials {
            try? credentials.remove(.sisPassword)
            return false
        } catch {
            return false
        }
    }

    static let sisURL = URL(string: "https://sis.alasala.edu.sa")!

    /// The university chosen at onboarding (stored by `SettingsModel`). Safe to read from any thread.
    nonisolated static var currentUniversity: University {
        UniversityCatalog.university(id: UserDefaults.standard.string(forKey: University.storageKey))
    }

    func logout() async {
        await googleAuth?.signOut()
        await hub.signOut()
        cookieStorage.cookies?.forEach(cookieStorage.deleteCookie)
        try? await SecureEraser(store: credentials, eraseData: { [database] in try await database.eraseAll() }).eraseEverything()
    }
}
