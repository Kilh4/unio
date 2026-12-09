#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem

/// Native SIS sign-in in Unio's own design. The password goes straight to the university over HTTPS;
/// with "تذكرني" it is kept only in this iPhone's Keychain to renew the session silently.
public struct SISLoginForm: View {
    public typealias Submit = @MainActor (_ username: String, _ password: String, _ remember: Bool) async -> String?

    private let onSubmit: Submit
    private let onUseWebsite: (@MainActor () -> Void)?
    private let onDark: Bool
    @State private var username = ""
    @State private var password = ""
    @State private var remember = true
    @State private var showPassword = false
    @State private var isBusy = false
    @State private var error: String?
    @State private var shake = 0
    @FocusState private var focus: Field?
    private enum Field { case username, password }

    public init(onDark: Bool = true, onSubmit: @escaping Submit, onUseWebsite: (@MainActor () -> Void)? = nil) {
        self.onDark = onDark
        self.onSubmit = onSubmit
        self.onUseWebsite = onUseWebsite
    }

    public var body: some View {
        VStack(spacing: UnioSpacing.md) {
            VStack(spacing: UnioSpacing.sm) {
                field(symbol: .personFill) {
                    TextField(text: $username) { Text("الرقم الجامعي / اسم المستخدم", bundle: .module) }
                        .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.asciiCapable).focused($focus, equals: .username).submitLabel(.next)
                        .onSubmit { focus = .password }
                }
                field(symbol: .lockFill) {
                    Group {
                        if showPassword {
                            TextField(text: $password) { Text("كلمة المرور", bundle: .module) }
                        } else {
                            SecureField(text: $password) { Text("كلمة المرور", bundle: .module) }
                        }
                    }
                    .textContentType(.password).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focus, equals: .password).submitLabel(.go).onSubmit(submit)
                    Button { showPassword.toggle() } label: {
                        Image(systemSymbol: showPassword ? .eyeSlashFill : .eyeFill).foregroundStyle(UnioColor.textSecondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(showPassword ? "إخفاء كلمة المرور" : "إظهار كلمة المرور", bundle: .module))
                }
            }
            .keyframeAnimator(initialValue: 0.0, trigger: shake) { content, x in
                content.offset(x: x)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-12, duration: 0.06)
                    CubicKeyframe(10, duration: 0.08)
                    CubicKeyframe(-6, duration: 0.08)
                    CubicKeyframe(0, duration: 0.08)
                }
            }

            Toggle(isOn: $remember) {
                Text("تذكرني (يتجدد الدخول تلقائياً)", bundle: .module).font(UnioFont.caption)
            }
            .tint(UnioColor.accent)
            .foregroundStyle(onDark ? .white : UnioColor.textPrimary)

            if let error {
                Label(error, systemSymbol: .exclamationmarkCircleFill)
                    .font(UnioFont.caption).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(UnioColor.danger.opacity(0.85), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
            }

            Button(action: submit) {
                ZStack {
                    Text("تسجيل الدخول", bundle: .module).opacity(isBusy ? 0 : 1)
                    if isBusy { ProgressView().tint(UnioColor.brand) }
                }
                .font(UnioFont.headline).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent).tint(onDark ? .white : UnioColor.brand)
            .foregroundStyle(onDark ? UnioColor.brand : .white)
            .clipShape(Capsule())
            .disabled(isBusy || username.isEmpty || password.isEmpty)
            .sensoryFeedback(.error, trigger: shake)

            Label {
                Text("كلمة المرور تروح لموقع الجامعة مباشرة عبر HTTPS، وتنحفظ (إذا اخترت تذكرني) في Keychain جوالك فقط.", bundle: .module)
            } icon: { Image(systemSymbol: .lockShieldFill) }
            .font(UnioFont.caption).foregroundStyle(onDark ? .white.opacity(0.85) : UnioColor.textSecondary)

            if let onUseWebsite {
                Button { onUseWebsite() } label: { Text("أو ادخل من صفحة الجامعة", bundle: .module).font(UnioFont.caption).underline() }
                    .foregroundStyle(onDark ? .white.opacity(0.9) : UnioColor.brand)
            }
        }
        .animation(UnioMotion.snappy, value: error)
        .onChange(of: username) { error = nil }
        .onChange(of: password) { error = nil }
        .onAppear { focus = .username }
    }

    private func field(symbol: SFSymbol, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 10) {
            Image(systemSymbol: symbol).foregroundStyle(UnioColor.brand).frame(width: 22)
            content()
        }
        .padding(.horizontal, 14).frame(minHeight: 52)
        .background(.background, in: RoundedRectangle(cornerRadius: UnioRadius.md, style: .continuous))
        .environment(\.layoutDirection, .leftToRight)
    }

    private func submit() {
        guard !isBusy, !username.isEmpty, !password.isEmpty else { return }
        focus = nil
        isBusy = true
        error = nil
        Task {
            let message = await onSubmit(username, password, remember)
            isBusy = false
            if let message {
                error = message
                shake += 1
            } else {
                password = ""
            }
        }
    }
}

#endif
