#if canImport(UIKit)
import QuickLook
import SwiftUI
import SFSafeSymbols
import UniformTypeIdentifiers
import UnioCore
import UnioDesignSystem
import UnioDomain

/// A course's shared library: past exams first, then books, references, recordings, files, links, notes, and group chats.
struct CourseLibraryView: View {
    @Bindable var model: HubViewModel
    let code: CourseCode
    let title: String
    @Environment(\.openURL) private var openURL
    @State private var linkKind: HubResource.Kind?
    @State private var importing = false
    @State private var uploadKind: HubResource.Kind = .pastWork
    @State private var loaded = false
    @State private var previewURL: URL?
    @State private var pendingDelete: HubResource?
    @State private var downloading: String?

    var body: some View {
        List {
            Section {
                ForEach(model.groupLinks) { item in
                    Button { if let url = item.url { openURL(url) } } label: {
                        Label(item.title, systemSymbol: .bubbleLeftAndBubbleRightFill)
                    }
                    .swipeActions { actions(for: item) }
                }
                Button { linkKind = .group } label: { Label("أضف رابط قروب (واتساب، تيليجرام...)", systemSymbol: .plusCircle) }
            } header: { Text("قروبات المادة") }

            ForEach(HubViewModel.libraryOrder, id: \.self) { kind in
                let items = model.resources(of: kind)
                Section {
                    if items.isEmpty && loaded {
                        Text("ما فيه شي للحين. كن أول من يضيف!").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                    }
                    ForEach(items) { item in
                        ResourceRow(item: item, tint: UnioColor.course(code.rawValue), isLoading: downloading == item.id) {
                            Task { await openResource(item) }
                        }
                        .swipeActions { actions(for: item) }
                        .swipeActions(edge: .leading) {
                            if model.canModerate(item) {
                                Button(item.isPinned ? "إلغاء التثبيت" : "تثبيت") { Task { await model.togglePin(item) } }.tint(UnioColor.accent)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Label(HubViewModel.label(kind), systemSymbol: ResourceRow.icon(kind))
                        Spacer()
                        Menu {
                            if kind != .note {
                                Button { uploadKind = kind; importing = true } label: { Label("رفع ملف", systemSymbol: .arrowUpDoc) }
                            }
                            Button { linkKind = kind } label: { Label("إضافة رابط", systemSymbol: .link) }
                        } label: { Image(systemSymbol: .plusCircleFill).font(.title3) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Invite classmates at the moment the library is useful: each new member makes it more useful.
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: UnioLinks.download, message: Text(UnioLinks.Invite.course(code.rawValue))) {
                    Label("ادعُ زملاءك", systemSymbol: .personBadgePlus)
                }
            }
        }
        .overlay {
            if !loaded { SkeletonList(count: 6, rowHeight: 60).background(UnioBackground()) }
        }
        .sheet(item: $linkKind) { kind in AddLinkSheet(model: model, initialKind: kind) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image, .presentation, .spreadsheet, .text, .zip, .data]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                await model.upload(kind: uploadKind, title: url.deletingPathExtension().lastPathComponent,
                                   fileName: url.lastPathComponent, mimeType: mime, data: data)
            }
        }
        .quickLookPreview($previewURL)
        .confirmationDialog("حذف «\(pendingDelete?.title ?? "")»؟", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button("احذفه للكل", role: .destructive) {
                if let item = pendingDelete { Task { await model.delete(item) } }
                pendingDelete = nil
            }
        } message: { Text("بينحذف من مكتبة المادة عند كل الطلاب.") }
        .refreshable { await model.openCourse(code: code, title: title) }
        .task {
            await model.openCourse(code: code, title: title)
            withAnimation(UnioMotion.smooth) { loaded = true }
        }
    }

    /// Uploaded files open inside the app (PDF, slides, images, docs via Quick Look); links open in the browser.
    private func openResource(_ item: HubResource) async {
        guard let url = await model.url(for: item) else { return }
        guard item.storagePath != nil else { openURL(url); return }
        downloading = item.id
        defer { downloading = nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let name = item.storagePath.map { ($0 as NSString).lastPathComponent } ?? item.title
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("UnioPreview", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent(name)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            previewURL = file
        } catch {
            openURL(url)
        }
    }

    @ViewBuilder private func actions(for item: HubResource) -> some View {
        if model.canModerate(item) {
            Button("حذف", role: .destructive) { pendingDelete = item }
        }
        Button("إبلاغ") { Task { await model.report(item) } }.tint(UnioColor.warning)
    }
}

struct ResourceRow: View {
    let item: HubResource
    let tint: Color
    var isLoading = false
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top) {
                Group {
                    if isLoading { ProgressView() } else { Image(systemSymbol: Self.icon(item.kind)).foregroundStyle(tint) }
                }
                .frame(width: 28)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        if item.isPinned { Image(systemSymbol: .pinFill).foregroundStyle(UnioColor.accent) }
                        Text(item.title).font(UnioFont.headline)
                    }
                    if !item.description.isEmpty { Text(item.description).font(UnioFont.caption).lineLimit(2) }
                    HStack {
                        if let size = item.sizeBytes { Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
                        Text(item.createdAt, format: .relative(presentation: .named))
                        if item.isHidden { Text("مخفي (بلاغات)").foregroundStyle(UnioColor.danger) }
                    }
                    .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
            }
        }
        .foregroundStyle(UnioColor.textPrimary)
    }

    static func icon(_ kind: HubResource.Kind) -> SFSymbol {
        switch kind {
        case .file: .docFill
        case .recording: .playRectangleFill
        case .link: .link
        case .book: .bookFill
        case .pastWork: .clockArrowCirclepath
        case .reference: .bookmarkFill
        case .note: .noteText
        case .group: .bubbleLeftAndBubbleRightFill
        }
    }
}

extension HubResource.Kind: @retroactive Identifiable {
    public var id: String { rawValue }
}

struct AddLinkSheet: View {
    @Bindable var model: HubViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind: HubResource.Kind

    init(model: HubViewModel, initialKind: HubResource.Kind = .recording) {
        self.model = model
        _kind = State(initialValue: initialKind)
    }
    @State private var title = ""
    @State private var details = ""
    @State private var url = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("النوع", selection: $kind) {
                    ForEach([HubResource.Kind.pastWork, .book, .reference, .recording, .group, .link], id: \.self) { Text(HubViewModel.label($0)).tag($0) }
                }
                TextField("العنوان", text: $title)
                TextField("الرابط https://", text: $url).keyboardType(.URL).textInputAutocapitalization(.never)
                TextField("وصف (اختياري)", text: $details, axis: .vertical)
            }
            .navigationTitle("إضافة رابط")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("إضافة") {
                        Task {
                            model.message = nil
                            await model.addLink(kind: kind, title: title, description: details, url: url)
                            if model.message == nil { dismiss() }
                        }
                    }
                    .disabled(title.isEmpty || url.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
#endif
