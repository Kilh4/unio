#if canImport(SwiftUI)
import SwiftUI
import SFSafeSymbols
import UnioCore
import UnioDesignSystem
import UnioDomain
import UnioPreviewSupport

public struct InboxView: View {
    @State private var model: InboxViewModel
    @Environment(\.openURL) private var openURL
    private let onConnectGoogle: () -> Void

    public init(model: InboxViewModel, onConnectGoogle: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.onConnectGoogle = onConnectGoogle
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: UnioSpacing.sm) {
                if !model.isGoogleConnected {
                    StatusBanner(.info, text: "اربط حساب قوقل الجامعي (قراءة فقط) عشان تجيك إعلانات الإيميل والكلاس روم هنا.",
                                 actionTitle: "ربط", action: onConnectGoogle)
                }
                if !model.pendingAssignments.isEmpty {
                    SectionHeader("الواجبات", symbol: .checklist, bundle: .module)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: UnioSpacing.sm) {
                            ForEach(model.pendingAssignments) { item in
                                AssignmentCard(item: item, overdue: model.isOverdue(item))
                                    .onTapGesture { if let link = item.link { openURL(link) } }
                            }
                        }
                    }
                }
                filterBar
                if model.visible.isEmpty {
                    EmptyStateView("ما فيه إعلانات", message: "أول ما يوصل شي جديد بيطلع هنا مرتب حسب الأهمية.",
                                   symbol: .trayFill, bundle: .module)
                        .padding(.top, UnioSpacing.xl)
                }
                ForEach(model.visible) { item in
                    AnnouncementRow(item: item)
                        .onTapGesture {
                            Task { await model.markRead(item) }
                            if let link = item.originalLink { openURL(link) }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(UnioSpacing.md)
            .animation(UnioMotion.snappy, value: model.visible.map(\.id))
        }
        .background(UnioBackground())
        .navigationTitle("الإعلانات")
        .toolbar {
            if model.unreadCount > 0 {
                Button("قراءة الكل") { Task { await model.markAllRead() } }
            }
        }
        .refreshable { await model.pullToRefresh() }
        .task { await model.start() }
        .task { await model.observeAnnouncements() }
        .task { await model.observeAssignments() }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: UnioSpacing.xs) {
                filterChip("الكل", .all)
                filterChip("غير مقروء (\(model.unreadCount))", .unread)
                filterChip("عاجل", .urgent)
                ForEach(model.courses, id: \.self) { code in
                    Button {
                        model.filter = .course
                        model.selectedCourse = code
                    } label: {
                        Chip(code.rawValue, tint: model.filter == .course && model.selectedCourse == code
                             ? UnioColor.course(code.rawValue) : UnioColor.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func filterChip(_ title: String, _ filter: InboxViewModel.Filter) -> some View {
        Button { model.filter = filter; model.selectedCourse = nil } label: {
            Chip(title, tint: model.filter == filter ? UnioColor.brand : UnioColor.textSecondary)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: model.filter)
    }
}

struct AnnouncementRow: View {
    let item: Announcement

    private var tint: Color {
        switch item.priority {
        case .urgent: UnioColor.danger
        case .important: UnioColor.warning
        case .normal: UnioColor.textSecondary
        }
    }

    private var symbol: SFSymbol {
        switch item.source {
        case .email: .envelopeFill
        case .classroom: .studentdesk
        case .sis: .buildingColumnsFill
        case .calendar: .calendar
        case .manual: .pencil
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: UnioSpacing.sm) {
            Circle().fill(item.isRead ? .clear : tint).frame(width: 8, height: 8).padding(.top, 8)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Chip(InboxViewModel.label(for: item.category), tint: tint)
                    if let code = item.courseCode { Chip(code.rawValue, tint: UnioColor.course(code.rawValue)) }
                    Spacer()
                    Text(item.receivedAt, format: .relative(presentation: .named))
                        .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
                Text(item.title).font(UnioFont.headline).lineLimit(2)
                if let summary = item.summary {
                    Text(summary).font(UnioFont.body).foregroundStyle(UnioColor.textSecondary).lineLimit(3)
                }
                if let sender = item.sender {
                    Label(sender, systemSymbol: symbol).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
            }
        }
        .padding(UnioSpacing.md)
        .unioGlass(cornerRadius: UnioRadius.lg)
        .opacity(item.isRead ? 0.75 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct AssignmentCard: View {
    let item: Assignment
    let overdue: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let code = item.courseCode { Chip(code.rawValue, tint: UnioColor.course(code.rawValue)) }
            Text(item.title).font(UnioFont.headline).lineLimit(2)
            if let due = item.dueDate {
                Label {
                    Text(due, format: .relative(presentation: .named))
                } icon: { Image(systemSymbol: overdue ? .exclamationmarkTriangleFill : .clock) }
                    .font(UnioFont.caption)
                    .foregroundStyle(overdue ? UnioColor.danger : UnioColor.textSecondary)
            }
        }
        .frame(width: 180, alignment: .leading)
        .padding(UnioSpacing.md)
        .unioGlass(cornerRadius: UnioRadius.md)
    }
}

#Preview {
    NavigationStack {
        InboxView(model: InboxViewModel(announcements: MockAnnouncementRepository(), assignments: MockAssignmentRepository(),
                                        clock: SystemDateProvider(), isGoogleConnected: false))
    }
    .environment(\.layoutDirection, .rightToLeft)
}
#endif
