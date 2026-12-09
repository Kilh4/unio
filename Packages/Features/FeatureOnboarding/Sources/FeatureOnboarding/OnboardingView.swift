#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain

/// Welcome → pick your university → two short intro pages → portal login (only for universities with a
/// portal adapter) → Face ID & notifications.
public struct OnboardingView: View {
    @State private var model: OnboardingModel
    private let onCookies: @MainActor ([HTTPCookie]) -> Void
    private let onLogin: SISLoginForm.Submit
    @State private var showWebsiteLogin = false
    private let onRequestPermissions: @MainActor () async -> Void
    private let onFinish: @MainActor () -> Void
    private let onChooseUniversity: @MainActor (University) -> Void

    public init(model: OnboardingModel,
                onCookies: @escaping @MainActor ([HTTPCookie]) -> Void,
                onLogin: @escaping SISLoginForm.Submit,
                onRequestPermissions: @escaping @MainActor () async -> Void,
                onChooseUniversity: @escaping @MainActor (University) -> Void = { _ in },
                onFinish: @escaping @MainActor () -> Void) {
        _model = State(initialValue: model)
        self.onChooseUniversity = onChooseUniversity
        self.onCookies = onCookies
        self.onLogin = onLogin
        self.onRequestPermissions = onRequestPermissions
        self.onFinish = onFinish
    }

    public var body: some View {
        ZStack {
            UnioColor.heroGradient.ignoresSafeArea()
            OrbField(opacity: 0.6).ignoresSafeArea()
            VStack(spacing: UnioSpacing.lg) {
                ProgressView(value: model.progress).tint(.white).padding(.horizontal, UnioSpacing.xl)
                Group {
                    switch model.step {
                    case .welcome:
                        VStack(spacing: UnioSpacing.md) {
                            UnioLogoMark().frame(width: 110, height: 110)
                            Text("أهلاً في Unio", bundle: .module).font(UnioFont.hero).multilineTextAlignment(.center)
                            Text("جدولك، موادك، أولداتك، دكاترتك وزملاءك. كلها في مكان واحد.", bundle: .module)
                                .font(UnioFont.body).multilineTextAlignment(.center).opacity(0.9)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.white)
                        .frame(maxHeight: .infinity)
                    case .university:
                        universityPicker
                    case .unofficial:
                        page(symbol: .infoCircleFill, title: "تطبيق غير رسمي",
                             text: "Unio تطبيق غير رسمي وغير تابع لأي جامعة، ومنها \(model.university.nameAR). بياناتك الجامعية تُقرأ من حسابك أنت فقط.")
                    case .privacy:
                        if model.university.hasPortalSync {
                            page(symbol: .lockShieldFill, title: "بياناتك تبقى على جوالك",
                                 text: "كلمة المرور تروح لموقع جامعتك مباشرة فقط، وتنحفظ في Keychain جهازك إذا اخترت «تذكرني». لا خادم وسيط ولا تحليلات، والتطبيق مقفل بـ Face ID.")
                        } else {
                            page(symbol: .person3Fill, title: "مكتبة طلاب جامعتك",
                                 text: "أولدات وكتب ومراجع لكل مادة، دليل الدكاترة وتقييمهم، مجتمع الطلاب، وحراج الجامعة. ربط الجدول والدرجات لجامعتك بيجي لاحقاً.")
                        }
                    case .sisLogin:
                        VStack(spacing: UnioSpacing.sm) {
                            Text("سجّل دخولك بحساب الجامعة", bundle: .module).font(UnioFont.hero).foregroundStyle(.white)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            if let error = model.loginError {
                                Text(error).font(UnioFont.caption).foregroundStyle(.white).padding(8)
                                    .background(.red.opacity(0.4), in: Capsule())
                            }
                            ScrollView {
                                SISLoginForm(onSubmit: { username, password, remember in
                                    let error = await onLogin(username, password, remember)
                                    if error == nil { model.loginSucceeded() }
                                    return error
                                }, onUseWebsite: { showWebsiteLogin = true })
                                .padding(.top, UnioSpacing.md)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                        }
                    case .permissions:
                        page(symbol: .faceid, title: "آخر خطوة",
                             text: "فعّل Face ID لقفل التطبيق، والتنبيهات عشان يوصلك تغيير القاعة والدرجة الجديدة ورابط الكلاس أول بأول.")
                    case .done:
                        page(symbol: .checkmarkSealFill, title: "جاهز!", text: "نجيب بياناتك الحين…")
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                .padding(.horizontal, UnioSpacing.lg)

                if model.step != .sisLogin && model.step != .university {
                    Spacer(minLength: 0)
                    primaryButton
                }
            }
            .padding(.vertical, UnioSpacing.lg)
            .animation(UnioMotion.smooth, value: model.step)
        }
        #if os(iOS)
        .sheet(isPresented: $showWebsiteLogin) {
            SISLoginWebView { cookies in
                onCookies(cookies)
                showWebsiteLogin = false
                model.loginFinished(cookieNames: cookies.map(\.name))
            }
            .ignoresSafeArea(edges: .bottom)
        }
        #endif
    }

    private var primaryButton: some View {
        Button {
            Task {
                switch model.step {
                case .permissions:
                    await onRequestPermissions()
                    model.next()
                    onFinish()
                case .done: onFinish()
                default: model.next()
                }
            }
        } label: {
            Text(model.step == .permissions ? "فعّل وكمّل" : "التالي", bundle: .module)
                .font(UnioFont.headline).frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(UnioColor.brand)
        .clipShape(Capsule())
        .padding(.horizontal, UnioSpacing.lg)
        .sensoryFeedback(.impact, trigger: model.step)
    }

    private var universityPicker: some View {
        VStack(spacing: UnioSpacing.sm) {
            Text("وين تدرس؟", bundle: .module).font(UnioFont.hero).foregroundStyle(.white)
            TextField(text: $model.universitySearch) { Text("ابحث باسم الجامعة", bundle: .module) }
                .textFieldStyle(.plain)
                .padding(UnioSpacing.sm)
                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: UnioRadius.md, style: .continuous))
                .foregroundStyle(.white)
                .autocorrectionDisabled()
            ScrollView {
                LazyVStack(spacing: UnioSpacing.xs) {
                    ForEach(model.universityResults) { university in
                        Button {
                            onChooseUniversity(university)
                            model.choose(university)
                        } label: {
                            HStack(spacing: UnioSpacing.sm) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(university.nameAR).font(UnioFont.headline)
                                    Text(university.hasPortalSync ? "الجدول والدرجات + مكتبة الطلاب" : "مكتبة الطلاب، الدكاترة، المجتمع، الحراج")
                                        .font(UnioFont.caption).opacity(0.8)
                                }
                                Spacer(minLength: 0)
                                Image(systemSymbol: .chevronForward).font(.footnote.bold()).opacity(0.7)
                                    .flipsForRightToLeftLayoutDirection(true)
                            }
                            .foregroundStyle(.white)
                            .padding(UnioSpacing.sm)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: UnioRadius.md, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func page(symbol: SFSymbol, title: LocalizedStringKey, text: LocalizedStringKey) -> some View {
        VStack(spacing: UnioSpacing.md) {
            Image(systemSymbol: symbol).font(.system(size: 64, weight: .semibold)).foregroundStyle(.white)
                .symbolEffect(.bounce, value: model.step)
            Text(title, bundle: .module).font(UnioFont.hero).multilineTextAlignment(.center)
                .minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
            Text(text, bundle: .module).font(UnioFont.body).multilineTextAlignment(.center).opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxHeight: .infinity)
    }
}

#Preview("ترحيب") {
    OnboardingView(model: OnboardingModel(), onCookies: { _ in }, onLogin: { _, _, _ in nil }, onRequestPermissions: {},
                   onFinish: {})
        .environment(\.layoutDirection, .rightToLeft)
}
#endif
