import BackgroundTasks
import Foundation
import WidgetKit
import UnioDomain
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
                guard let container = try? AppContainer.shared() else { bgTask.setTaskCompleted(success: true); return }
                var report = SyncEngine.Report()
                // Portal sync only for universities with an adapter and a saved session; the feed runs for everyone.
                if container.hasSISSession && AppContainer.currentUniversity.hasPortalSync {
                    report = await container.sync.sync()
                    if report.errors.contains(.sessionExpired), await container.reloginIfPossible() {
                        report = await container.sync.sync(force: true)
                    }
                    if !report.changes.isEmpty { await NotificationScheduler.notify(changes: report.changes, calendar: container.calendar) }
                    if !report.refreshed.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
                }
                let feed = await container.feedSync.sync()
                if !feed.newItems.isEmpty { await NotificationScheduler.notify(announcements: feed.newItems, calendar: container.calendar) }
                // New assignments or exams may need reminders even when the app is not opened.
                var schedule: SemesterSchedule?
                if AppContainer.currentUniversity.hasPortalSync { schedule = await container.scheduleRepository.schedule().value }
                await NotificationScheduler.reschedule(schedule: schedule, exams: await container.examRepository.exams(),
                                                       assignments: await container.assignmentRepository.assignments(),
                                                       calendar: container.calendar, now: container.clock.now)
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
