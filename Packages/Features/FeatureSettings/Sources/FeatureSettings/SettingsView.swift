#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain

public struct SettingsView: View {
    @State private var model: SettingsModel
    @State private var confirmLogout = false
    @State private var confirmChangeUniversity = false
    private let onLogout: @MainActor () async -> Void
    private let onSISLogin: () -> Void
    private let google: GoogleAccountControls?
    private let notifications: NotificationSettingsView.Controls

    /// Google connection controls. `nil` when no OAuth client ID is configured in this build.
    public struct GoogleAccountControls {
        public var isConnected: Bool
        public var connect: @MainActor () async -> String?
        public var disconnect: @MainActor () async -> Void
        public init(isConnected: Bool, connect: @escaping @MainActor () async -> String?, disconnect: @escaping @MainActor () async -> Void) {
            self.isConnected = isConnected
            self.connect = connect
            self.disconnect = disconnect
        }
    }

    @State private var googleConnected = false
    @State private var googleError: String?

    public init(model: SettingsModel, google: GoogleAccountControls? = nil,
                notifications: NotificationSettingsView.Controls = .inactive, onSISLogin: @escaping () -> Void,
                onLogout: @escaping @MainActor () async -> Void) {
        _model = State(initialValue: model)
        self.notifications = notifications
        _googleConnected = State(initialValue: google?.isConnected ?? false)
        self.google = google
        self.onSISLogin = onSISLogin
        self.onLogout = onLogout
    }

    public var body: some View {
        Form {
            Section {
                Picker(selection: $model.appearance) {
                    Text("تلقائي", bundle: .module).tag(SettingsModel.Appearance.system)
                    Text("فاتح", bundle: .module).tag(SettingsModel.Appearance.light)
                    Text("داكن", bundle: .module).tag(SettingsModel.Appearance.dark)
                } label: { Label { Text("المظهر", bundle: .module) } icon: { Image(systemSymbol: .circleLefthalfFilled) } }
                VStack(alignment: .leading, spacing: 10) {
                    Text("لون التطبيق", bundle: .module)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(UnioTheme.allCases) { theme in
                                Button {
                                    withAnimation(UnioMotion.bouncy) { model.themeID = theme.rawValue }
                                } label: {
                                    VStack(spacing: 6) {
                                        Circle().fill(theme.hero).frame(width: 44, height: 44)
                                            .overlay {
                                                if model.themeID == theme.rawValue {
                                                    Image(systemSymbol: .checkmark).font(.headline.bold()).foregroundStyle(.white)
                                                        .transition(.scale.combined(with: .opacity))
                                                }
                                            }
                                            .scaleEffect(model.themeID == theme.rawValue ? 1.12 : 1)
                                        Text(theme.title).font(.caption2).foregroundStyle(UnioColor.textSecondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(theme.title))
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .sensoryFeedback(.selection, trigger: model.themeID)
                }
                Toggle(isOn: $model.animatedIntro) { Text("أنميشن عند فتح التطبيق", bundle: .module) }
                Toggle(isOn: $model.showHijri) { Text("إظهار التاريخ الهجري", bundle: .module) }
                Toggle(isOn: $model.westernDigits) { Text("أرقام إنجليزية (123)", bundle: .module) }
                Button { openSystemLanguage() } label: { Label { Text("اللغة", bundle: .module) } icon: { Image(systemSymbol: .globe) } }
            } header: { Text("العرض", bundle: .module) }

            Section {
                Toggle(isOn: $model.faceIDLock) { Label { Text("قفل بـ Face ID", bundle: .module) } icon: { Image(systemSymbol: .faceid) } }
            } header: { Text("الأمان", bundle: .module) }

            Section {
                NavigationLink {
                    NotificationSettingsView(model: model, controls: notifications)
                } label: {
                    Label { Text("التنبيهات", bundle: .module) } icon: { Image(systemSymbol: .bellBadgeFill) }
                }
            }

            Section {
                LabeledContent {
                    Text(model.university.nameAR)
                } label: {
                    Label { Text("الجامعة", bundle: .module) } icon: { Image(systemSymbol: .buildingColumnsFill) }
                }
                Button { confirmChangeUniversity = true } label: { Text("تغيير الجامعة", bundle: .module) }
                if model.university.hasPortalSync {
                    Button(action: onSISLogin) { Label { Text("إعادة تسجيل دخول SIS", bundle: .module) } icon: { Image(systemSymbol: .arrowClockwise) } }
                }
                if let google {
                    if googleConnected {
                        Toggle(isOn: $model.googleGmail) { Label { Text("إعلانات الإيميل", bundle: .module) } icon: { Image(systemSymbol: .envelopeFill) } }
                        Toggle(isOn: $model.googleClassroom) { Label { Text("Google Classroom", bundle: .module) } icon: { Image(systemSymbol: .studentdesk) } }
                        Button(role: .destructive) {
                            Task { await google.disconnect(); googleConnected = false }
                        } label: { Text("فصل حساب قوقل", bundle: .module) }
                    } else {
                        Button {
                            Task {
                                googleError = await google.connect()
                                googleConnected = googleError == nil
                            }
                        } label: { Label { Text("ربط حساب قوقل (قراءة فقط)", bundle: .module) } icon: { Image(systemSymbol: .link) } }
                        if let googleError { Text(googleError).font(UnioFont.caption).foregroundStyle(UnioColor.danger) }
                    }
                } else {
                    LabeledContent { Text("غير مفعّل في هذي النسخة", bundle: .module) } label: { Text("Google (Classroom والإيميل)", bundle: .module) }
                }
                Button(role: .destructive) { confirmLogout = true } label: {
                    Label { Text("تسجيل خروج ومسح كل البيانات", bundle: .module) } icon: { Image(systemSymbol: .trashFill) }
                }
            } header: { Text("الحسابات", bundle: .module) }

            Section {
                Text("Unio تطبيق غير رسمي وغير تابع لأي جامعة، ومنها \(model.university.nameAR). بيانات حسابك الجامعي تبقى على جهازك.", bundle: .module)
                    .font(UnioFont.caption)
                ForEach(SettingsModel.licenses, id: \.name) { item in
                    LabeledContent(item.name, value: item.license)
                }
            } header: { Text("عن التطبيق", bundle: .module) }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .confirmationDialog(Text("متأكد؟ بيتم مسح الجلسة وكل البيانات المحفوظة على الجهاز.", bundle: .module),
                            isPresented: $confirmLogout, titleVisibility: .visible) {
            Button(role: .destructive) { Task { await onLogout() } } label: { Text("امسح وسجّل خروج", bundle: .module) }
        }
        .confirmationDialog(Text("تغيير الجامعة يمسح بيانات حسابك الحالي من الجهاز، وترجع لشاشة البداية تختار جامعتك.", bundle: .module),
                            isPresented: $confirmChangeUniversity, titleVisibility: .visible) {
            Button(role: .destructive) { Task { await onLogout() } } label: { Text("امسح واختر جامعة ثانية", bundle: .module) }
        }
    }

    private func openSystemLanguage() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #endif
    }
}

#Preview("الإعدادات") {
    NavigationStack { SettingsView(model: SettingsModel(), onSISLogin: {}, onLogout: {}) }
        .environment(\.layoutDirection, .rightToLeft)
}
#endif
