import BackgroundTasks
import Foundation
import WidgetKit
import UnioPersistence
import UnioSync

/// Periodic background sync. iOS decides the exact time; we ask for >= 30 minutes (server-friendly).
enum BackgroundRefresh {
    static let identifier = "app.unio.ios.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else { return }
            nonisolated(unsafe) let bgTask = refresh
            schedule()
            let work = Task { @MainActor in
                guard let container = try? AppContainer.shared(), container.hasSISSession else { bgTask.setTaskCompleted(success: true); return }
                var report = await container.sync.sync()
                if report.errors.contains(.sessionExpired), await container.reloginIfPossible() {
                    report = await container.sync.sync(force: true)
                }
                if !report.changes.isEmpty { await NotificationScheduler.notify(changes: report.changes) }
                if !report.refreshed.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
                let feed = await container.feedSync.sync()
                let important = feed.newItems.filter { $0.priority >= .important }
                if !important.isEmpty { await NotificationScheduler.notify(announcements: important) }
                bgTask.setTaskCompleted(success: report.errors.isEmpty)
            }
            bgTask.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}
