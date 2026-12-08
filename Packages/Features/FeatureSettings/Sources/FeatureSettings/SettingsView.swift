#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem

public struct SettingsView: View {
    @State private var model: SettingsModel
    @State private var confirmLogout = false
    private let onLogout: () async -> Void
    private let onSISLogin: () -> Void

    public init(model: SettingsModel, onSISLogin: @escaping () -> Void, onLogout: @escaping () async -> Void) {
        _model = State(initialValue: model)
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
                Toggle(isOn: $model.showHijri) { Text("إظهار التاريخ الهجري", bundle: .module) }
                Toggle(isOn: $model.westernDigits) { Text("أرقام إنجليزية (123)", bundle: .module) }
                Button { openSystemLanguage() } label: { Label { Text("اللغة", bundle: .module) } icon: { Image(systemSymbol: .globe) } }
            } header: { Text("العرض", bundle: .module) }

            Section {
                Toggle(isOn: $model.faceIDLock) { Label { Text("قفل بـ Face ID", bundle: .module) } icon: { Image(systemSymbol: .faceid) } }
            } header: { Text("الأمان", bundle: .module) }

            Section {
                Stepper(value: $model.lectureReminderMinutes, in: 0...60, step: 5) {
                    Text("تنبيه قبل المحاضرة: \(model.lectureReminderMinutes) دقيقة", bundle: .module)
                }
                Stepper(value: $model.onlineClassReminderMinutes, in: 0...30, step: 5) {
                    Text("تنبيه قبل الكلاس الأونلاين: \(model.onlineClassReminderMinutes) دقيقة", bundle: .module)
                }
            } header: { Text("التنبيهات", bundle: .module) }

            Section {
                Button(action: onSISLogin) { Label { Text("إعادة تسجيل دخول SIS", bundle: .module) } icon: { Image(systemSymbol: .arrowClockwise) } }
                LabeledContent { Text("قريباً", bundle: .module) } label: { Text("Google (Classroom والإيميل)", bundle: .module) }
                Button(role: .destructive) { confirmLogout = true } label: {
                    Label { Text("تسجيل خروج ومسح كل البيانات", bundle: .module) } icon: { Image(systemSymbol: .trashFill) }
                }
            } header: { Text("الحسابات", bundle: .module) }

            Section {
                Text("Unio تطبيق شخصي غير رسمي، غير تابع لكليات الأصالة. كل البيانات تبقى على جهازك.", bundle: .module)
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
