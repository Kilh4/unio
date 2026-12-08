import BackgroundTasks
import UserNotifications
import SwiftUI
import UnioCore
import UnioDesignSystem
import FeatureSettings

@main
struct UnioApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(state: state)
                .preferredColorScheme(state.settings.appearance.colorScheme)
                .tint(UnioColor.brand)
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

    /// "انضم الآن" straight from the notification opens Google Meet.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == NotificationScheduler.joinAction || response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let link = response.notification.request.content.userInfo["join"] as? String,
              let url = URL(string: link) else { return }
        await MainActor.run { UIApplication.shared.open(url) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .sound] }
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
