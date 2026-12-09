import AuthenticationServices
import SwiftUI
import SFSafeSymbols
import UniformTypeIdentifiers
import UnioDesignSystem
import UnioDomain
import FeatureCourses
import FeatureExams
import FeatureFinance
import FeatureGrades
import FeatureHub
import FeatureInbox
import FeatureOnboarding
import FeatureSchedule
import FeatureSettings
import FeatureToday

struct RootView: View {
    @Bindable var state: AppState

    var body: some View {
        Group {
            switch state.phase {
            case .onboarding:
                OnboardingView(model: OnboardingModel(), onCookies: state.sessionCaptured,
                               onLogin: { username, password, remember in
                                   await state.signInToSIS(username: username, password: password, remember: remember)
                               },
                               onRequestPermissions: { await NotificationScheduler.requestAuthorization() },
                               onFinish: state.finishOnboarding)
            case .locked:
                LockView { await state.unlock() }
            case .ready:
                if let container = state.container { MainTabView(state: state, container: container) }
            case .failed(let message):
                EmptyStateView(LocalizedStringKey(message), message: "أعد تشغيل التطبيق", symbol: .exclamationmarkTriangleFill)
            }
        }
        .environment(\.layoutDirection, Locale.current.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)
        .animation(UnioMotion.smooth, value: state.phase)
        .sheet(isPresented: $state.showSISLogin) {
            NavigationStack {
                ScrollView {
                    SISLoginForm(onDark: false, onSubmit: { username, password, remember in
                        await state.signInToSIS(username: username, password: password, remember: remember)
                    })
                    .padding(UnioSpacing.lg)
                }
                .background(UnioBackground())
                .navigationTitle("تسجيل دخول SIS")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.large])
        }
    }
}

struct LockView: View {
    let unlock: @MainActor () async -> Void

    var body: some View {
        ZStack {
            UnioColor.heroGradient.ignoresSafeArea()
            OrbField(opacity: 0.6).ignoresSafeArea()
            VStack(spacing: UnioSpacing.lg) {
                Text("Unio").font(.system(size: 54, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Button { Task { await unlock() } } label: {
                    Label("افتح بـ Face ID", systemSymbol: .faceid).font(UnioFont.headline).frame(minWidth: 220, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(UnioColor.brand).clipShape(Capsule())
            }
        }
        .task { await unlock() }
    }
}

struct MainTabView: View {
    @Bindable var state: AppState
    let container: AppContainer
    @Environment(\.openURL) private var openURL
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var importing = false
    @State private var importIsConflict = false
    @State private var importMessage: String?
    @State private var hubModel: HubViewModel
    @State private var community: CommunityViewModel
    @State private var market: MarketViewModel

    init(state: AppState, container: AppContainer) {
        _state = Bindable(state)
        self.container = container
        _hubModel = State(initialValue: HubViewModel(hub: container.hub, schedule: container.scheduleRepository))
        _community = State(initialValue: CommunityViewModel(service: container.community, hub: container.hub,
                                                            schedule: container.scheduleRepository))
        _market = State(initialValue: MarketViewModel(service: container.market, hub: container.hub,
                                                      schedule: container.scheduleRepository))
    }

    var body: some View {
        TabView {
            NavigationStack {
                TodayView(model: TodayViewModel(dependencies: .init(
                    schedule: container.scheduleRepository, transcript: container.transcriptRepository,
                    student: container.studentRepository, exams: container.examRepository, sync: container.sync,
                    clock: container.clock, calendar: container.calendar)),
                          onJoin: { openURL($0) }, onLogin: { state.showSISLogin = true })
            }
            .tabItem { Label("اليوم", systemSymbol: .sunMaxFill) }

            NavigationStack {
                ScheduleView(model: ScheduleViewModel(repository: container.scheduleRepository, clock: container.clock,
                                                      calendar: container.calendar))
                    .navigationTitle("الجدول")
            }
            .tabItem { Label("الجدول", systemSymbol: .calendar) }

            NavigationStack {
                InboxView(model: InboxViewModel(announcements: container.announcementRepository,
                                                assignments: container.assignmentRepository, clock: container.clock,
                                                isGoogleConnected: state.isGoogleConnected,
                                                refresh: { [state] in await state.refreshFeed(force: true) }),
                          onConnectGoogle: { Task { _ = await state.connectGoogle(using: webAuthenticationSession) } })
            }
            .tabItem { Label("الإعلانات", systemSymbol: .bellFill) }
            .badge(state.unreadCount)


            NavigationStack {
                HubView(model: hubModel, community: community, market: market, currentTerm: "")
            }
            .tabItem { Label("المواد", systemSymbol: .booksVerticalFill) }

            NavigationStack {
                List {
                    NavigationLink {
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
                    } label: { Label("الاختبارات", systemSymbol: .pencilAndListClipboard) }
                    NavigationLink {
                        GradesView(model: GradesViewModel(transcript: container.transcriptRepository, schedule: container.scheduleRepository))
                            .navigationTitle("الدرجات")
                    } label: { Label("الدرجات والمعدل", systemSymbol: .chartBarFill) }
                    NavigationLink {
                        FinanceView(model: FinanceViewModel(repository: container.financeRepository)).navigationTitle("المالية")
                    } label: { Label("المالية", systemSymbol: .creditcardFill) }
                    NavigationLink { CoursesView(model: CoursesViewModel(schedule: container.scheduleRepository,
                                                                         attendance: container.attendanceRepository,
                                                                         clock: container.clock, calendar: container.calendar))
                        .navigationTitle("مقرراتي") } label: { Label("مقرراتي والغياب", systemSymbol: .personCropCircleBadgeCheckmark) }
                    NavigationLink { SettingsView(model: state.settings,
                                                  google: state.isGoogleAvailable ? .init(
                                                      isConnected: state.isGoogleConnected,
                                                      connect: { await state.connectGoogle(using: webAuthenticationSession) },
                                                      disconnect: { await state.disconnectGoogle() }) : nil,
                                                  onSISLogin: { state.showSISLogin = true },
                                                  onLogout: { await state.logout() }).navigationTitle("الإعدادات") }
                        label: { Label("الإعدادات", systemSymbol: .gearshapeFill) }
                }
                .navigationTitle("المزيد")
            }
            .tabItem { Label("المزيد", systemSymbol: .ellipsisCircleFill) }
        }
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
}
