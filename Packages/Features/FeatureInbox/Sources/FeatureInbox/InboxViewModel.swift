import Foundation
import Observation
import UnioCore
import UnioDomain

@MainActor
@Observable
public final class InboxViewModel {
    public enum Filter: Hashable, Sendable, CaseIterable {
        case all, unread, urgent, course
    }

    public private(set) var all: [Announcement] = []
    public private(set) var assignments: [Assignment] = []
    public var filter: Filter = .all
    public var selectedCourse: CourseCode?
    public var isGoogleConnected: Bool

    private let announcementsRepo: any AnnouncementRepository
    private let assignmentsRepo: any AssignmentRepository
    private let clock: any DateProvider
    private let refresh: @Sendable () async -> Void

    public init(announcements: any AnnouncementRepository, assignments: any AssignmentRepository, clock: any DateProvider,
                isGoogleConnected: Bool, refresh: @escaping @Sendable () async -> Void = {}) {
        self.announcementsRepo = announcements
        self.assignmentsRepo = assignments
        self.clock = clock
        self.isGoogleConnected = isGoogleConnected
        self.refresh = refresh
    }

    public var visible: [Announcement] {
        all.filter { item in
            switch filter {
            case .all: true
            case .unread: !item.isRead
            case .urgent: item.priority == .urgent
            case .course: selectedCourse == nil || item.courseCode == selectedCourse
            }
        }
    }

    public var unreadCount: Int { all.filter { !$0.isRead }.count }
    public var courses: [CourseCode] { Array(Set(all.compactMap(\.courseCode))).sorted() }

    /// Open assignments, nearest due first; overdue ones flagged by the view.
    public var pendingAssignments: [Assignment] {
        assignments.filter { $0.state != .turnedIn }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    public func isOverdue(_ assignment: Assignment) -> Bool {
        guard let due = assignment.dueDate else { return false }
        return due < clock.now
    }

    public func start() async {
        all = await announcementsRepo.announcements()
        assignments = await assignmentsRepo.assignments()
    }

    /// Live updates from the database; call from `.task` (cancelled with the view).
    public func observeAnnouncements() async {
        for await items in announcementsRepo.announcementUpdates() { all = items }
    }

    public func observeAssignments() async {
        for await items in assignmentsRepo.assignmentUpdates() { assignments = items }
    }

    public func pullToRefresh() async {
        await refresh()
        await start()
    }

    public func markRead(_ item: Announcement) async {
        guard !item.isRead else { return }
        try? await announcementsRepo.markRead(id: item.id)
        if let i = all.firstIndex(where: { $0.id == item.id }) { all[i].isRead = true }
    }

    public func markAllRead() async {
        for item in all where !item.isRead { await markRead(item) }
    }

    public static func label(for category: AnnouncementCategory) -> String {
        switch category {
        case .exam: "اختبار"
        case .grade: "درجات"
        case .assignment: "واجب"
        case .onlineClass: "أونلاين"
        case .roomOrTimeChange: "تغيير قاعة/موعد"
        case .cancellation: "إلغاء"
        case .registration: "تسجيل"
        case .finance: "مالية"
        case .academicWarning: "إنذار"
        case .remoteStudy: "دراسة عن بعد"
        case .event: "فعالية"
        case .general: "عام"
        }
    }
}
