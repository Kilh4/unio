import BackgroundTasks
import UserNotifications
import SwiftUI
import UnioCore
import UnioDesignSystem
import UnioDomain
import FeatureSettings

@main
struct UnioApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showIntro = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView(state: state)
                    .tint(UnioColor.brand)
                    .id(state.settings.themeID)
                if showIntro && state.settings.animatedIntro {
                    UnioIntroView { showIntro = false }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .preferredColorScheme(state.settings.appearance.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                state.lockIfNeeded()
                BackgroundRefresh.schedule()
            case .active:
                Task { await state.foregroundRefresh() }
            default: break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        BackgroundRefresh.register()
        NotificationScheduler.registerCategories()
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// Handles taps and the quick actions on Unio notifications.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        let info = content.userInfo
        let action = NotificationScheduler.Action(rawValue: response.actionIdentifier)
        switch action {
        case .snooze:
            await NotificationScheduler.snooze(content, minutes: 10)
        case .remindLater:
            await NotificationScheduler.snooze(content, minutes: 60)
        case .attended:
            guard let course = info["course"] as? String else { return }
            await NotificationActions.logAttendance(course: CourseCode(course))
        case .markRead:
            guard let id = info["announcement"] as? String else { return }
            await NotificationActions.markRead(id: id)
        case .join, .openLink:
            let key = action == .join ? "join" : "link"
            guard let link = info[key] as? String, let url = URL(string: link), url.scheme?.lowercased() == "https" else { return }
            await MainActor.run { UIApplication.shared.open(url) }
        case nil:
            // Plain tap: an online class opens its meeting, everything else opens its screen.
            if let link = info["join"] as? String, let url = URL(string: link), url.scheme?.lowercased() == "https" {
                await MainActor.run { UIApplication.shared.open(url) }
            } else if let raw = info["route"] as? String, let route = NotificationRoute(rawValue: raw) {
                await MainActor.run { NotificationRouter.shared.route = route }
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        // In the app, quiet (passive) alerts go straight to the list; the rest show a banner.
        notification.request.content.interruptionLevel == .passive ? [.list] : [.banner, .list, .sound]
    }

    /// "Unio notification settings" link in iOS Settings opens our own screen.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        Task { @MainActor in NotificationRouter.shared.route = .settings }
    }
}

/// Background work triggered from notification actions (no UI is shown).
@MainActor
enum NotificationActions {
    /// Awaited by the delegate so iOS keeps the app alive until the write finishes.
    static func logAttendance(course: CourseCode) async {
        guard let container = try? AppContainer.shared() else { return }
        let today = container.calendar.dateComponents([.year, .month, .day], from: container.clock.now)
        try? await container.attendanceRepository.log(AttendanceEntry(courseCode: course, date: today, status: .present))
    }

    static func markRead(id: String) async {
        guard let container = try? AppContainer.shared() else { return }
        try? await container.announcementRepository.markRead(id: id)
        let unread = (await container.announcementRepository.announcements()).filter { !$0.isRead }.count
        await NotificationScheduler.setBadge(unread)
    }
}

extension SettingsModel.Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
