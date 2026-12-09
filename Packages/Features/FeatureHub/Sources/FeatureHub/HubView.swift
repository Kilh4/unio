#if canImport(SwiftUI) && canImport(UIKit) && canImport(AuthenticationServices) && canImport(CryptoKit)
import AuthenticationServices
import CryptoKit
import QuickLook
import SwiftUI
import SFSafeSymbols
import UniformTypeIdentifiers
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
        .overlay {
            if !loaded { ProgressView().controlSize(.large) }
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
