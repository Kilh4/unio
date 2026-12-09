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
                               onChooseUniversity: { state.chooseUniversity($0) },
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
                UnioLogoMark().frame(width: 96, height: 96)
                Text(verbatim: "unio").font(.system(size: 44, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Button { Task { await unlock() } } label: {
                    Label("افتح بـ Face ID", systemSymbol: .faceid).font(UnioFont.headline).frame(minWidth: 220, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(UnioColor.brand).clipShape(Capsule())
            }
        }
        .task { await unlock() }
    }
}
