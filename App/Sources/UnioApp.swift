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

    /// "انضم الآن" straight from the notification opens Google Meet.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == NotificationScheduler.joinAction || response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let link = response.notification.request.content.userInfo["join"] as? String,
              let url = URL(string: link), url.scheme?.lowercased() == "https" else { return }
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
