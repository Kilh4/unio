import AuthenticationServices
import SwiftUI
import SFSafeSymbols
import UniformTypeIdentifiers
import UnioCore
import UnioDesignSystem
import UnioDomain
import FeatureCourses
import FeatureExams
import FeatureFinance
import FeatureGrades
import FeatureHub
import FeatureInbox
import FeatureSchedule
import FeatureSettings
import FeatureToday

/// Top-level tabs. SIS-backed tabs only appear for universities with a portal adapter.
/// A tapped notification sets `NotificationRouter.route`; this view switches to the matching tab or screen.
struct MainTabView: View {
    enum AppTab: Hashable { case today, schedule, inbox, hub, more }

    /// Screens inside «المزيد», pushed by value so notifications can open them directly.
    enum MoreScreen: Hashable { case exams, grades, finance, courses, settings }

    @Bindable var state: AppState
    let container: AppContainer
    @Environment(\.openURL) private var openURL
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var router = NotificationRouter.shared
    @State private var tab: AppTab
    @State private var morePath: [MoreScreen] = []
    @State private var importing = false
    @State private var importIsConflict = false
    @State private var importMessage: String?
    @State private var hubModel: HubViewModel
    @State private var community: CommunityViewModel
    @State private var market: MarketViewModel

    init(state: AppState, container: AppContainer) {
        _state = Bindable(state)
        self.container = container
        _tab = State(initialValue: state.settings.university.hasPortalSync ? .today : .hub)
        _hubModel = State(initialValue: HubViewModel(hub: container.hub, schedule: container.scheduleRepository))
        _community = State(initialValue: CommunityViewModel(service: container.community, hub: container.hub,
                                                            schedule: container.scheduleRepository))
        _market = State(initialValue: MarketViewModel(service: container.market, hub: container.hub,
                                                      schedule: container.scheduleRepository))
    }

    private var hasPortal: Bool { state.settings.university.hasPortalSync }

    var body: some View {
        TabView(selection: $tab) {
            if hasPortal {
                NavigationStack {
                    TodayView(model: TodayViewModel(dependencies: .init(
                        schedule: container.scheduleRepository, transcript: container.transcriptRepository,
                        student: container.studentRepository, exams: container.examRepository, sync: container.sync,
                        clock: container.clock, calendar: container.calendar)),
                              onJoin: { openURL($0) }, onLogin: { state.showSISLogin = true })
                }
                .tabItem { Label("اليوم", systemSymbol: .sunMaxFill) }
                .tag(AppTab.today)

                NavigationStack {
                    ScheduleView(model: ScheduleViewModel(repository: container.scheduleRepository, clock: container.clock,
                                                          calendar: container.calendar))
                        .navigationTitle("الجدول")
                }
                .tabItem { Label("الجدول", systemSymbol: .calendar) }
                .tag(AppTab.schedule)
            }

            NavigationStack {
                InboxView(model: InboxViewModel(announcements: container.announcementRepository,
                                                assignments: container.assignmentRepository, clock: container.clock,
                                                isGoogleConnected: state.isGoogleConnected,
                                                refresh: { [state] in await state.refreshFeed(force: true) }),
                          onConnectGoogle: { Task { _ = await state.connectGoogle(using: webAuthenticationSession) } })
            }
            .tabItem { Label("الإعلانات", systemSymbol: .bellFill) }
            .badge(state.unreadCount)
            .tag(AppTab.inbox)

            NavigationStack {
                HubView(model: hubModel, community: community, market: market, currentTerm: "")
            }
            .tabItem { Label("المواد", systemSymbol: .booksVerticalFill) }
            .tag(AppTab.hub)

            NavigationStack(path: $morePath) {
                List {
                    if hasPortal {
                        NavigationLink(value: MoreScreen.exams) { Label("الاختبارات", systemSymbol: .pencilAndListClipboard) }
                        NavigationLink(value: MoreScreen.grades) { Label("الدرجات والمعدل", systemSymbol: .chartBarFill) }
                        NavigationLink(value: MoreScreen.finance) { Label("المالية", systemSymbol: .creditcardFill) }
                        NavigationLink(value: MoreScreen.courses) { Label("مقرراتي والغياب", systemSymbol: .personCropCircleBadgeCheckmark) }
                    }
                    NavigationLink(value: MoreScreen.settings) { Label("الإعدادات", systemSymbol: .gearshapeFill) }
                    Section {
                        ShareLink(item: UnioLinks.download, message: Text(UnioLinks.Invite.general)) {
                            Label("ادعُ زملاءك لـ Unio", systemSymbol: .personBadgePlus)
                        }
                    } footer: {
                        Text("كل ما زاد الطلاب من دفعتك، زادت الأولدات والمراجع في موادك.")
                    }
                }
                .navigationTitle("المزيد")
                .navigationDestination(for: MoreScreen.self) { screen in destination(screen) }
            }
            .tabItem { Label("المزيد", systemSymbol: .ellipsisCircleFill) }
            .tag(AppTab.more)
        }
        .sensoryFeedback(.selection, trigger: tab)
        .onChange(of: router.route) { _, route in
            guard let route else { return }
            open(route)
            router.route = nil
        }
        .onAppear { if let route = router.route { open(route); router.route = nil } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                importMessage = await state.importExamPDF(data, isConflictSchedule: importIsConflict)
            }
        }
        .alert(importMessage ?? "", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("تم") { importMessage = nil }
        }
    }

    @ViewBuilder
    private func destination(_ screen: MoreScreen) -> some View {
        switch screen {
        case .exams:
            ExamsView(model: ExamsViewModel(exams: container.examRepository, schedule: container.scheduleRepository,
                                            clock: container.clock, calendar: container.calendar)) {
                importing = true
            }
            .navigationTitle("الاختبارات")
            .toolbar {
                Menu {
                    Button("جدول الاختبارات النهائية (PDF)") { importIsConflict = false; importing = true }
                    Button("جدول التعارضات (PDF)") { importIsConflict = true; importing = true }
                } label: { Image(systemSymbol: .squareAndArrowDown) }
            }
        case .grades:
            GradesView(model: GradesViewModel(transcript: container.transcriptRepository, schedule: container.scheduleRepository))
                .navigationTitle("الدرجات")
        case .finance:
            FinanceView(model: FinanceViewModel(repository: container.financeRepository)).navigationTitle("المالية")
        case .courses:
            CoursesView(model: CoursesViewModel(schedule: container.scheduleRepository, attendance: container.attendanceRepository,
                                                clock: container.clock, calendar: container.calendar))
                .navigationTitle("مقرراتي")
        case .settings:
            SettingsView(model: state.settings,
                         google: state.isGoogleAvailable ? .init(
                             isConnected: state.isGoogleConnected,
                             connect: { await state.connectGoogle(using: webAuthenticationSession) },
                             disconnect: { await state.disconnectGoogle() }) : nil,
                         notifications: .init(isAuthorized: { await NotificationScheduler.isAuthorized() },
                                              requestAuthorization: { await NotificationScheduler.requestAuthorization() },
                                              sendTest: { await NotificationScheduler.sendTest() },
                                              preferencesChanged: { await state.rescheduleReminders() }),
                         onSISLogin: { state.showSISLogin = true },
                         onLogout: { await state.logout() })
                .navigationTitle("الإعدادات")
        }
    }

    /// Opens the screen a notification points at. SIS screens fall back to the hub for other universities.
    private func open(_ route: NotificationRoute) {
        let portalOnly: Set<NotificationRoute> = [.today, .schedule, .exams, .grades, .courses]
        guard hasPortal || !portalOnly.contains(route) else { tab = .hub; return }
        switch route {
        case .today: tab = .today
        case .schedule: tab = .schedule
        case .inbox: tab = .inbox
        case .hub: tab = .hub
        case .exams: tab = .more; morePath = [.exams]
        case .grades: tab = .more; morePath = [.grades]
        case .courses: tab = .more; morePath = [.courses]
        case .settings: tab = .more; morePath = [.settings]
        }
    }
}
