#if canImport(UIKit)
import SwiftUI
import UIKit
import UnioDesignSystem
import UnioDomain

/// Student community feed: anyone signed in posts a short note (exam moved, room changed, tip...).
/// Posts show no author name. Three reports hide a post.
public struct CommunityView: View {
    @Bindable var model: CommunityViewModel
    @State private var composing = false
    @State private var courseFilter: CourseCode?
    @State private var pendingDelete: CommunityPost?

    public init(model: CommunityViewModel) { _model = Bindable(model) }

    public var body: some View {
        List {
            Section {
                Picker("المادة", selection: $courseFilter) {
                    Text("الكل").tag(CourseCode?.none)
                    ForEach(Array(Set(model.myCourses)).sorted(), id: \.self) { code in
                        Text(code.rawValue).tag(CourseCode?.some(code))
                    }
                }
                .pickerStyle(.menu)
            }
            Section {
                if model.posts.isEmpty && !model.isBusy {
                    Text("ما فيه منشورات. شارك أول معلومة.").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
                ForEach(model.posts) { post in
                    PostRow(post: post)
                        .task { await model.loadMorePostsIfNeeded(after: post) }
                        .swipeActions(edge: .trailing) {
                            if post.isMine {
                                Button("احذف", role: .destructive) { pendingDelete = post }
                            } else {
                                Button("بلّغ") { Task { await model.report(post) } }.tint(UnioColor.warning)
                            }
                        }
                        .contextMenu {
                            Button { UIPasteboard.general.string = post.body } label: { Label("انسخ النص", systemImage: "doc.on.doc") }
                            if post.isMine {
                                Button(role: .destructive) { pendingDelete = post } label: { Label("احذف المنشور", systemImage: "trash") }
                            } else {
                                Button(role: .destructive) { Task { await model.report(post) } } label: {
                                    Label("بلّغ عن المنشور", systemImage: "exclamationmark.bubble")
                                }
                            }
                        }
                }
            } footer: {
                Text("المنشورات تظهر بدون اسمك. احترم الكل، ولا تنشر بيانات أحد. المنشور ينخفي بعد 3 بلاغات.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .navigationTitle("مجتمع الطلاب")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { composing = true } label: { Label("منشور جديد", systemImage: "square.and.pencil") }
            }
        }
        .overlay { if model.isBusy && model.posts.isEmpty { SkeletonList(count: 5, rowHeight: 96).background(UnioBackground()) } }
        .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
        .refreshable { await model.loadPosts(courseCode: courseFilter) }
        .task(id: courseFilter) { await model.loadPosts(courseCode: courseFilter) }
        .sheet(isPresented: $composing) {
            ComposePostSheet(model: model, initialCourse: courseFilter)
        }
        .confirmationDialog("تحذف المنشور؟", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible, presenting: pendingDelete) { post in
            Button("احذف المنشور", role: .destructive) { Task { await model.delete(post) } }
            Button("إلغاء", role: .cancel) {}
        } message: { post in
            Text(String(post.body.prefix(80)))
        }
    }
}

struct PostRow: View {
    let post: CommunityPost

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(post.body).font(UnioFont.body).foregroundStyle(UnioColor.textPrimary)
                .textSelection(.enabled)
            HStack(spacing: UnioSpacing.xs) {
                if let code = post.courseCode { Chip(code.rawValue, tint: UnioColor.course(code.rawValue)) }
                if post.isMine { Chip("منشورك", tint: UnioColor.textSecondary) }
                Spacer(minLength: 0)
                Text(post.createdAt.formatted(.relative(presentation: .named)))
                    .font(.caption2).foregroundStyle(UnioColor.textSecondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct ComposePostSheet: View {
    @Bindable var model: CommunityViewModel
    let initialCourse: CourseCode?
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var course: CourseCode?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("وش تبي تقول؟ مثال: اختبار MATH202 انتقل للخميس", text: $text, axis: .vertical)
                        .lineLimit(4...10)
                        .focused($focused)
                } footer: {
                    Text("\(text.count)/1000")
                        .foregroundStyle(text.count > 1000 ? UnioColor.danger : UnioColor.textSecondary)
                        .monospacedDigit()
                }
                Section {
                    Picker("عن مادة", selection: $course) {
                        Text("عام").tag(CourseCode?.none)
                        ForEach(Array(Set(model.myCourses)).sorted(), id: \.self) { code in
                            Text(code.rawValue).tag(CourseCode?.some(code))
                        }
                    }
                }
            }
            .navigationTitle("منشور جديد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("انشر") {
                        Task { if await model.publish(text, courseCode: course) { dismiss() } }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 1000 || model.isBusy)
                }
            }
            .onAppear {
                course = initialCourse
                focused = true
            }
        }
        .presentationDetents([.medium, .large])
    }
}
#endif
