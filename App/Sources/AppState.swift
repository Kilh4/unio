import AuthenticationServices
import Foundation
import Observation
import SwiftUI
import UnioCore
import UnioDomain
import UnioGoogle
import UnioPDF
import UnioPersistence
import UnioSIS
import UnioSync
import WidgetKit
import FeatureSettings

@MainActor
@Observable
final class AppState {
    enum Phase: Equatable { case onboarding, locked, ready, failed(String) }

    private(set) var phase: Phase = .onboarding
    let settings = SettingsModel()
    private(set) var container: AppContainer?
    var showSISLogin = false
    private var changeTask: Task<Void, Never>?
    private var lastForegroundSync: Date = .distantPast
    private(set) var isGoogleConnected = false
    private(set) var unreadCount = 0

    init() {
        do {
            let container = try AppContainer.shared()
            self.container = container
            let onboarded = container.hasSISSession || (settings.onboardingCompleted && !settings.university.hasPortalSync)
            phase = onboarded ? (settings.faceIDLock ? .locked : .ready) : .onboarding
            listenForChanges(container)
            Task { await refreshGoogleState() }
        } catch {
            phase = .failed("تعذّر فتح قاعدة البيانات المحلية")
        }
    }

    func unlock() async {
        guard let container else { return }
        if !settings.faceIDLock || !container.biometrics.isAvailable { phase = .ready; return }
        if await container.biometrics.authenticate(reason: "افتح Unio") { phase = .ready }
    }

    func lockIfNeeded() {
        if phase == .ready, settings.faceIDLock { phase = .locked }
    }

    func sessionCaptured(_ cookies: [HTTPCookie]) {
        container?.storeSession(cookies)
        showSISLogin = false
    }

    /// Native SIS login. Returns an Arabic error message, or nil on success.
    func signInToSIS(username: String, password: String, remember: Bool) async -> String? {
        guard let container else { return "تعذّر فتح التطبيق" }
        do {
            try await container.signInToSIS(username: username, password: password, remember: remember)
        } catch .invalidCredentials {
            return "اسم المستخدم أو كلمة المرور غلط"
        } catch .offline {
            return "ما فيه اتصال بالإنترنت"
        } catch {
            return "موقع الجامعة ما رد صح، جرّب بعد شوي"
        }
        showSISLogin = false
        if phase == .ready { Task { await foregroundRefresh(force: true) } }
        return nil
    }

    func chooseUniversity(_ university: University) {
        settings.universityID = university.id
    }

    func finishOnboarding() {
        settings.onboardingCompleted = true
        phase = .ready
        Task { await foregroundRefresh(force: true) }
    }

    func foregroundRefresh(force: Bool = false) async {
        guard let container, phase == .ready else { return }
        await refreshLiveActivity()
        // Respect the server: at most one foreground sync every 5 minutes unless forced (pull-to-refresh).
        guard force || container.clock.now.timeIntervalSince(lastForegroundSync) > 300 else { return }
        lastForegroundSync = container.clock.now
        // Portal sync only exists for universities with an adapter; everyone gets the feed (Google).
        var report = SyncEngine.Report()
        if settings.university.hasPortalSync {
            report = await container.sync.sync(force: force)
            if report.errors.contains(.sessionExpired) {
                if await container.reloginIfPossible() {
                    report = await container.sync.sync(force: true)
                } else {
                    showSISLogin = true
                }
            }
        }
        await refreshFeed(force: force)
        if !report.refreshed.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
        await rescheduleReminders()
    }

    /// Rebuilds lecture, exam and assignment reminders from local data and the saved preferences.
    func rescheduleReminders() async {
        guard let container else { return }
        var schedule: SemesterSchedule?
        if settings.university.hasPortalSync { schedule = await container.scheduleRepository.schedule().value }
        await NotificationScheduler.reschedule(schedule: schedule, exams: await container.examRepository.exams(),
                                               assignments: await container.assignmentRepository.assignments(),
                                               calendar: container.calendar, now: container.clock.now)
    }

    func refreshLiveActivity() async {
        #if canImport(ActivityKit)
        guard let container else { return }
        let links = (try? await container.database.load(FeedState.self, key: .feed)?.value.onlineLinks) ?? [:]
        await LiveActivityManager.refresh(schedule: await container.scheduleRepository.schedule().value, onlineLinks: links,
                                          now: container.clock.now, calendar: container.calendar,
                                          enabled: settings.liveActivities)
        #endif
    }

    // MARK: Google (read-only)

    var isGoogleAvailable: Bool { container?.googleAuth != nil }

    func refreshGoogleState() async {
        isGoogleConnected = await container?.googleAuth?.isSignedIn ?? false
        unreadCount = (await container?.announcementRepository.announcements() ?? []).filter { !$0.isRead }.count
        await NotificationScheduler.setBadge(unreadCount)
    }

    /// Runs the OAuth flow in an ephemeral browser session. Returns an Arabic error message, or nil on success.
    func connectGoogle(using session: WebAuthenticationSession) async -> String? {
        guard let auth = container?.googleAuth, let config = GoogleOAuthConfig.fromBundle() else {
            return "ربط قوقل غير مفعّل في هذي النسخة"
        }
        do {
            let url = await auth.beginAuthorization()
            let callback = try await session.authenticate(using: url, callbackURLScheme: config.redirectScheme,
                                                          preferredBrowserSession: .ephemeral)
            try await auth.completeAuthorization(callback: callback)
            await refreshGoogleState()
            await refreshFeed(force: true)
            return nil
        } catch let error as GoogleAuthError {
            switch error {
            case .missingScopes: return "لازم توافق على كل صلاحيات القراءة عشان يشتغل الربط"
            case .denied: return "انلغى الربط"
            default: return "ما قدرنا نكمل الربط، جرّب مرة ثانية"
            }
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return "انلغى الربط"
        } catch {
            return "صار خطأ في الربط، تأكد من الإنترنت وجرّب مرة ثانية"
        }
    }

    func disconnectGoogle() async {
        await container?.googleAuth?.signOut()
        await refreshGoogleState()
    }

    func refreshFeed(force: Bool) async {
        guard let container, isGoogleConnected || force else { return }
        let report = await container.feedSync.sync(force: force)
        if !report.newItems.isEmpty {
            await NotificationScheduler.notify(announcements: report.newItems, calendar: container.calendar)
        }
        await refreshGoogleState()
    }

    func importExamPDF(_ data: Data, isConflictSchedule: Bool) async -> String {
        guard let container else { return "" }
        guard let text = PDFTextExtractor.text(from: data) else { return "ما قدرنا نقرأ الملف" }
        let registered = Set((await container.scheduleRepository.schedule().value?.sections ?? []).map(\.course.code))
        let parser = ExamScheduleTextParser(source: isConflictSchedule ? .conflictSchedulePDF : .finalSchedulePDF)
        let parsed = parser.parse(text: text, registered: registered)
        var exams = await container.examRepository.exams()
        if isConflictSchedule {
            exams = ExamConflictEngine.resolve(exams: exams, alternatives: parsed.value).exams
        } else {
            exams = parsed.value
            // If a conflict schedule was imported earlier, keep its alternatives applied.
        }
        try? await container.examRepository.save(exams: exams)
        WidgetCenter.shared.reloadAllTimelines()
        await rescheduleReminders()
        return parsed.value.isEmpty ? "ما لقينا مقرراتك في الملف — تأكد إنه جدول الاختبارات" : "تم تحديث \(parsed.value.count) اختبار"
    }

    func logout() async {
        #if canImport(ActivityKit)
        await LiveActivityManager.endAll()
        #endif
        await container?.logout()
        NotificationScheduler.removeAll()
        WidgetCenter.shared.reloadAllTimelines()
        settings.onboardingCompleted = false
        phase = .onboarding
    }

    private func listenForChanges(_ container: AppContainer) {
        changeTask = Task {
            for await changes in await container.sync.changes() {
                await NotificationScheduler.notify(changes: changes, calendar: container.calendar)
            }
        }
    }
}
