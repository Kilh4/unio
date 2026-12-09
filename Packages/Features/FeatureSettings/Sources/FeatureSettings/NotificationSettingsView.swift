#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioDesignSystem
import UnioDomain

/// Everything about alerts on one screen: which kinds, lead times, quiet hours and a test button.
/// Works the same on iPhone and iPad (alerts are local, scheduled on the device).
public struct NotificationSettingsView: View {
    /// Hooks into the app's notification layer, so this package does not import UserNotifications.
    public struct Controls {
        public var isAuthorized: @MainActor () async -> Bool
        public var requestAuthorization: @MainActor () async -> Void
        public var sendTest: @MainActor () async -> Void
        public var preferencesChanged: @MainActor () async -> Void

        public init(isAuthorized: @escaping @MainActor () async -> Bool,
                    requestAuthorization: @escaping @MainActor () async -> Void,
                    sendTest: @escaping @MainActor () async -> Void,
                    preferencesChanged: @escaping @MainActor () async -> Void) {
            self.isAuthorized = isAuthorized
            self.requestAuthorization = requestAuthorization
            self.sendTest = sendTest
            self.preferencesChanged = preferencesChanged
        }

        /// Does nothing; for previews and tests.
        public static var inactive: Controls {
            Controls(isAuthorized: { true }, requestAuthorization: {}, sendTest: {}, preferencesChanged: {})
        }
    }

    @Bindable private var model: SettingsModel
    private let controls: Controls
    @State private var authorized = true
    @State private var testSent = false

    public init(model: SettingsModel, controls: Controls) {
        _model = Bindable(model)
        self.controls = controls
    }

    public var body: some View {
        Form {
            if !authorized {
                Section {
                    Label { Text("التنبيهات مقفلة لـ Unio", bundle: .module) } icon: { Image(systemSymbol: .bellSlashFill) }
                        .foregroundStyle(UnioColor.danger)
                    Button { openSystemSettings() } label: { Text("افتح إعدادات الجهاز وفعّلها", bundle: .module) }
                }
            }

            Section {
                ForEach(NotificationKind.allCases, id: \.self) { kind in
                    Toggle(isOn: enabled(kind)) {
                        Label { Text(kind.arabicTitle) } icon: { Image(systemSymbol: kind.symbol) }
                    }
                }
            } header: { Text("وش ينبهك", bundle: .module) }

            Section {
                Stepper(value: $model.notifications.lectureLeadMinutes, in: 5...60, step: 5) {
                    Text("قبل المحاضرة بـ \(model.notifications.lectureLeadMinutes) دقيقة", bundle: .module)
                }
                Stepper(value: $model.notifications.onlineLeadMinutes, in: 5...30, step: 5) {
                    Text("قبل الكلاس الأونلاين بـ \(model.notifications.onlineLeadMinutes) دقيقة", bundle: .module)
                }
                Picker(selection: $model.notifications.examLeadHours) {
                    Text("الليلة اللي قبل + قبل ساعتين", bundle: .module).tag([20, 2])
                    Text("قبل يومين + الليلة اللي قبل + قبل ساعتين", bundle: .module).tag([44, 20, 2])
                    Text("الليلة اللي قبل فقط", bundle: .module).tag([20])
                } label: { Text("الاختبارات", bundle: .module) }
                Picker(selection: $model.notifications.assignmentLeadHours) {
                    ForEach([6, 12, 24, 48], id: \.self) { hours in Text("قبل \(hours) ساعة", bundle: .module).tag(hours) }
                } label: { Text("التسليمات", bundle: .module) }
                Toggle(isOn: $model.liveActivities) { Text("Live Activity للمحاضرة الجاية", bundle: .module) }
            } header: { Text("التوقيت", bundle: .module) }

            Section {
                Toggle(isOn: quietEnabled) { Text("ساعات الهدوء", bundle: .module) }
                if let quiet = model.notifications.quietHours {
                    DatePicker(selection: time(\.start, fallback: quiet.start), displayedComponents: .hourAndMinute) {
                        Text("من", bundle: .module)
                    }
                    DatePicker(selection: time(\.end, fallback: quiet.end), displayedComponents: .hourAndMinute) {
                        Text("إلى", bundle: .module)
                    }
                }
            } header: { Text("الهدوء", bundle: .module) } footer: {
                Text("في ساعات الهدوء توصلك التنبيهات بدون صوت. تذكير المحاضرات والاختبارات يرن دايم.", bundle: .module)
            }

            Section {
                Button {
                    Task { await controls.sendTest(); testSent = true }
                } label: { Label { Text("جرّب تنبيه الحين", bundle: .module) } icon: { Image(systemSymbol: .bellBadgeFill) } }
                .sensoryFeedback(.success, trigger: testSent)
            } footer: {
                Text("التنبيهات تنحسب على جهازك وتشتغل على الآيفون والآيباد. تنبيهات المحاضرات والاختبارات وتغيير القاعة تطلع حتى لو مفعّل وضع التركيز إذا سمحت للتنبيهات المهمة بالوقت.", bundle: .module)
            }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .navigationTitle(Text("التنبيهات", bundle: .module))
        .task { authorized = await controls.isAuthorized() }
        .onChange(of: model.notifications) { _, _ in Task { await controls.preferencesChanged() } }
    }

    private func enabled(_ kind: NotificationKind) -> Binding<Bool> {
        Binding(get: { model.notifications.allows(kind) },
                set: { on in
                    if on { model.notifications.enabled.insert(kind) } else { model.notifications.enabled.remove(kind) }
                })
    }

    private var quietEnabled: Binding<Bool> {
        Binding(get: { model.notifications.quietHours != nil },
                set: { model.notifications.quietHours = $0 ? .night : nil })
    }

    private func time(_ key: WritableKeyPath<QuietHours, TimeOfDay>, fallback: TimeOfDay) -> Binding<Date> {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: .now)
        return Binding(
            get: {
                let value = model.notifications.quietHours?[keyPath: key] ?? fallback
                return midnight.addingTimeInterval(TimeInterval(value.minutes * 60))
            },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                model.notifications.quietHours?[keyPath: key] = TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            })
    }

    private func openSystemSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
        #endif
    }
}

extension NotificationKind {
    var symbol: SFSymbol {
        switch self {
        case .lecture: .buildingColumnsFill
        case .onlineClass: .videoFill
        case .exam: .pencilAndListClipboard
        case .scheduleChange: .arrowTriangle2CirclepathCircleFill
        case .grade: .chartBarFill
        case .announcement: .megaphoneFill
        case .assignment: .trayFullFill
        case .weeklyRecap: .calendarBadgeClock
        }
    }
}

#Preview("التنبيهات") {
    NavigationStack { NotificationSettingsView(model: SettingsModel(), controls: .inactive) }
        .environment(\.layoutDirection, .rightToLeft)
}
#endif
