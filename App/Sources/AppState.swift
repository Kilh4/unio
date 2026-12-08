import Foundation
import Observation
import SwiftUI
import UnioCore
import UnioDomain
import UnioPDF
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

    init() {
        do {
            let container = try AppContainer.shared()
            self.container = container
            phase = container.hasSISSession ? (settings.faceIDLock ? .locked : .ready) : .onboarding
            listenForChanges(container)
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

    func finishOnboarding() {
        phase = .ready
        Task { await foregroundRefresh(force: true) }
    }

    func foregroundRefresh(force: Bool = false) async {
        guard let container, phase == .ready else { return }
        // Respect the server: at most one foreground sync every 5 minutes unless forced (pull-to-refresh).
        guard force || container.clock.now.timeIntervalSince(lastForegroundSync) > 300 else { return }
        lastForegroundSync = container.clock.now
        let report = await container.sync.sync(force: force)
        if report.errors.contains(.sessionExpired) { showSISLogin = true }
        if !report.refreshed.isEmpty {
            WidgetCenter.shared.reloadAllTimelines()
            if let schedule = await container.scheduleRepository.schedule().value {
                await NotificationScheduler.scheduleLectureReminders(schedule, leadMinutes: settings.lectureReminderMinutes,
                                                                     onlineLeadMinutes: settings.onlineClassReminderMinutes)
            }
        }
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
        await NotificationScheduler.scheduleExamReminders(exams, calendar: container.calendar)
        return parsed.value.isEmpty ? "ما لقينا مقرراتك في الملف — تأكد إنه جدول الاختبارات" : "تم تحديث \(parsed.value.count) اختبار"
    }

    func logout() async {
        await container?.logout()
        NotificationScheduler.removeAll()
        WidgetCenter.shared.reloadAllTimelines()
        phase = .onboarding
    }

    private func listenForChanges(_ container: AppContainer) {
        changeTask = Task {
            for await changes in await container.sync.changes() {
                await NotificationScheduler.notify(changes: changes)
            }
        }
    }
}
