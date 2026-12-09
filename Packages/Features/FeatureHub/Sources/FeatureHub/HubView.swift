#if canImport(SwiftUI) && canImport(UIKit) && canImport(AuthenticationServices) && canImport(CryptoKit)
import AuthenticationServices
import CryptoKit
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain

public struct HubView: View {
    @State private var model: HubViewModel
    @State private var nonce = ""
    private let term: String
    private let community: CommunityViewModel?
    private let market: MarketViewModel?

    public init(model: HubViewModel, community: CommunityViewModel? = nil, market: MarketViewModel? = nil, currentTerm: String) {
        _model = State(initialValue: model)
        self.community = community
        self.market = market
        term = currentTerm
    }

    public var body: some View {
        Group {
            switch model.phase {
            case .unavailable:
                EmptyStateView("مكتبة المواد غير مفعّلة", message: "هذي النسخة بدون إعدادات الخادم.", symbol: .icloudSlash, bundle: .module)
            case .signedOut, .awaitingCode:
                signIn
            case .signedIn:
                spacesList
            }
        }
        .background(UnioBackground())
        .navigationTitle("مكتبة المواد")
        .overlay(alignment: .bottom) { toast }
        .task { await model.start() }
    }

    // MARK: Sign in (separate identity from the SIS)

    private var signIn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                HeroCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("مكتبة مشتركة لكل مادة", systemSymbol: .person3Fill).font(UnioFont.headline)
                        Text("أولدات، كتب، مراجع، محاضرات مسجلة، ملفات وقروبات لكل مادة، يضيف عليها كل الطلاب والدكاترة. حساب منفصل تماماً عن حساب الجامعة، وكلمة مرور SIS ما تروح هنا أبداً.")
                            .font(UnioFont.caption).opacity(0.9)
                    }
                }
                SignInWithAppleButton(.signIn) { request in
                    nonce = Self.randomNonce()
                    request.requestedScopes = [.fullName]
                    request.nonce = Self.sha256(nonce)
                } onCompletion: { result in
                    if case .failure(let error) = result,
                       (error as? ASAuthorizationError)?.code != .canceled {
                        model.message = "الدخول بأبل يحتاج نسخة موقّعة بحساب مطوّر. استخدم رمز الإيميل تحت."
                        return
                    }
                    guard case .success(let auth) = result,
                          let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                          let tokenData = credential.identityToken, let token = String(data: tokenData, encoding: .utf8) else { return }
                    Task { await model.signInWithApple(idToken: token, nonce: nonce) }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(height: 50)
                .clipShape(RoundedRectangle(cornerRadius: UnioRadius.md, style: .continuous))

                UnioCard {
                    SectionHeader("أو برمز على الإيميل", symbol: .envelopeFill, bundle: .module)
                    TextField("الإيميل", text: $model.email)
                        .textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        .textFieldStyle(.roundedBorder)
                    if model.phase == .awaitingCode {
                        TextField("الرمز أو رابط الدخول من الإيميل", text: $model.code)
                            .textContentType(.oneTimeCode).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        Text("إذا وصلك رابط بدل الرمز: اضغط عليه ضغطة طويلة، انسخه، والصقه هنا (لا تفتحه).")
                            .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                        Button("تأكيد") { Task { await model.verifyCode() } }.buttonStyle(.borderedProminent)
                    } else {
                        Button("أرسل الرمز") { Task { await model.sendCode() } }.buttonStyle(.borderedProminent)
                    }
                }
                .tint(UnioColor.brand)
                .disabled(model.isBusy)
            }
            .padding(UnioSpacing.md)
        }
    }

    // MARK: Courses (one open library per course)

    @State private var otherCode = ""
    @State private var otherCourse: CourseCode?

    private var spacesList: some View {
        List {
            Section {
                if model.registeredCourses.isEmpty {
                    Text("ما لقينا موادك للحين. اسحب للتحديث في صفحة اليوم بعد الدخول لـ SIS.")
                        .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
                ForEach(model.registeredCourses, id: \.code) { course in
                    NavigationLink {
                        CourseLibraryView(model: model, code: course.code, title: course.title)
                    } label: {
                        CourseBadgeRow(code: course.code, title: course.title)
                    }
                }
            } header: { Text("موادي") } footer: {
                Text("كل مادة لها مكتبة وحدة مشتركة لكل الطلاب والدكاترة: أولدات، كتب، مراجع، محاضرات مسجلة، ملفات وقروبات المادة. أي أحد يقدر يضيف.")
            }
            if community != nil || market != nil {
                Section {
                    if let market {
                        NavigationLink { MarketView(model: market) } label: {
                            CampusRow(title: "حراج الجامعة", subtitle: "كتب، ملخصات، أدوات، معاطف مختبر… بيع أو مجاناً",
                                      symbol: "bag.fill", tint: UnioColor.accent)
                        }
                    }
                    if let community {
                        NavigationLink { LecturersView(model: community) } label: {
                            CampusRow(title: "الدكاترة", subtitle: "الإيميل، المكتب، الساعات المكتبية، والتقييم",
                                      symbol: "person.text.rectangle.fill", tint: UnioColor.violet)
                        }
                        NavigationLink { CommunityView(model: community) } label: {
                            CampusRow(title: "مجتمع الطلاب", subtitle: "عندك معلومة أو تنبيه؟ شاركه",
                                      symbol: "bubble.left.and.bubble.right.fill", tint: UnioColor.success)
                        }
                    }
                } header: { Text("الجامعة") }
            }
            Section {
                HStack {
                    TextField("رمز المادة، مثال: MATH202", text: $otherCode)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    Button("افتح") {
                        if let code = model.normalizedCode(otherCode) { otherCourse = code } else { model.message = "اكتب رمز مادة صحيح مثل MATH202" }
                    }
                    .disabled(otherCode.isEmpty)
                }
            } header: { Text("مادة ثانية") } footer: { Text("مثلاً تبي أولدات مادة بتاخذها الترم الجاي.") }
            Section { Button("تسجيل خروج من مكتبة المواد", role: .destructive) { Task { await model.signOut() } } }
        }
        .scrollContentBackground(.hidden)
        .navigationDestination(item: $otherCourse) { code in
            CourseLibraryView(model: model, code: code, title: code.rawValue)
        }
    }

    @ViewBuilder private var toast: some View {
        if let message = model.message {
            Text(message).font(UnioFont.caption).padding(UnioSpacing.sm).unioGlass(cornerRadius: UnioRadius.md)
                .padding(.bottom, UnioSpacing.lg)
                .onTapGesture { model.message = nil }
                .task(id: message) { try? await Task.sleep(for: .seconds(4)); model.message = nil }
        }
    }

    static func randomNonce() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

struct CampusRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: UnioSpacing.sm) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: UnioRadius.sm, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(UnioFont.headline).foregroundStyle(UnioColor.textPrimary)
                Text(subtitle).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

struct CourseBadgeRow: View {
    let code: CourseCode
    let title: String

    var body: some View {
        HStack(spacing: UnioSpacing.sm) {
            Text(code.subject).font(UnioFont.caption.bold()).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(UnioColor.course(code.rawValue).gradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(UnioFont.headline).lineLimit(2)
                Text(code.rawValue).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
            }
        }
        .padding(.vertical, 2)
    }
}

#endif
