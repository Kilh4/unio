#if canImport(SwiftUI) && canImport(AuthenticationServices) && canImport(CryptoKit)
import AuthenticationServices
import CryptoKit
import SwiftUI
import SFSafeSymbols
import UniformTypeIdentifiers
import UnioDesignSystem
import UnioDomain

public struct HubView: View {
    @State private var model: HubViewModel
    @State private var nonce = ""
    private let term: String

    public init(model: HubViewModel, currentTerm: String) {
        _model = State(initialValue: model)
        term = currentTerm
    }

    public var body: some View {
        Group {
            switch model.phase {
            case .unavailable:
                EmptyStateView("مساحة المواد غير مفعّلة", message: "هذي النسخة بدون إعدادات الخادم.", symbol: .icloudSlash, bundle: .module)
            case .signedOut, .awaitingCode:
                signIn
            case .signedIn:
                spacesList
            }
        }
        .background(UnioBackground())
        .navigationTitle("مساحة المواد")
        .overlay(alignment: .bottom) { toast }
        .task { await model.start() }
    }

    // MARK: Sign in (separate identity from the SIS)

    private var signIn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.lg) {
                HeroCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("مساحة مشتركة لكل مادة", systemSymbol: .person3Fill).font(UnioFont.headline)
                        Text("ملفات، محاضرات مسجلة، مراجع، كتب ونماذج سابقة. حساب منفصل تماماً عن حساب الجامعة، وكلمة مرور SIS ما تروح هنا أبداً.")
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

    // MARK: Spaces

    private var spacesList: some View {
        List {
            if !model.spaces.isEmpty {
                Section("مساحاتي") {
                    ForEach(model.spaces) { space in
                        NavigationLink {
                            SpaceDetailView(model: model, space: space)
                        } label: {
                            HStack {
                                Text(space.courseCode.subject).font(UnioFont.caption.bold()).foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(UnioColor.course(space.courseCode.rawValue).gradient, in: RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading) {
                                    Text(space.title).font(UnioFont.headline)
                                    Text("\(space.courseCode.rawValue) · \(space.term)").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                                }
                            }
                        }
                        .swipeActions { Button("مغادرة", role: .destructive) { Task { await model.leave(space) } } }
                    }
                }
            }
            Section("انضم بكود") {
                HStack {
                    TextField("مثال: AB12CD34", text: $model.joinCode).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    Button("انضم") { Task { await model.join() } }.disabled(model.isBusy)
                }
            }
            if !model.coursesWithoutSpace.isEmpty {
                Section {
                    ForEach(model.coursesWithoutSpace, id: \.code) { course in
                        Button {
                            Task { await model.createSpace(for: course, term: term) }
                        } label: { Label("\(course.code.rawValue) · \(course.title)", systemSymbol: .plusCircleFill) }
                    }
                } header: { Text("أنشئ مساحة لمادة") } footer: {
                    Text("اللي ينشئ المساحة يقدر يعطي الدكتور صلاحية مشرف.")
                }
            }
            Section { Button("تسجيل خروج من مساحة المواد", role: .destructive) { Task { await model.signOut() } } }
        }
        .scrollContentBackground(.hidden)
        .refreshable { await model.reloadSpaces() }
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

struct SpaceDetailView: View {
    @Bindable var model: HubViewModel
    let space: HubSpace
    @Environment(\.openURL) private var openURL
    @State private var filter: HubResource.Kind?
    @State private var showAddLink = false
    @State private var importing = false
    @State private var uploadKind: HubResource.Kind = .file

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        chip(nil, "الكل")
                        ForEach(HubResource.Kind.allCases, id: \.self) { chip($0, HubViewModel.label($0)) }
                    }
                }
                .listRowBackground(Color.clear)
            }
            ForEach(model.resources(of: filter)) { item in
                Button { Task { if let url = await model.url(for: item) { openURL(url) } } } label: {
                    HStack(alignment: .top) {
                        Image(systemSymbol: icon(item.kind)).foregroundStyle(UnioColor.course(space.courseCode.rawValue)).frame(width: 28)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if item.isPinned { Image(systemSymbol: .pinFill).foregroundStyle(UnioColor.accent) }
                                Text(item.title).font(UnioFont.headline)
                            }
                            if !item.description.isEmpty { Text(item.description).font(UnioFont.caption).lineLimit(2) }
                            HStack {
                                Text(HubViewModel.label(item.kind))
                                if let size = item.sizeBytes { Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
                                Text(item.createdAt, format: .relative(presentation: .named))
                                if item.isHidden { Text("مخفي (بلاغات)").foregroundStyle(UnioColor.danger) }
                            }
                            .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                        }
                    }
                }
                .foregroundStyle(UnioColor.textPrimary)
                .swipeActions {
                    if model.canModerate(item) {
                        Button("حذف", role: .destructive) { Task { await model.delete(item) } }
                    }
                    Button("إبلاغ") { Task { await model.report(item) } }.tint(UnioColor.warning)
                }
                .swipeActions(edge: .leading) {
                    if model.canModerate(item) {
                        Button(item.isPinned ? "إلغاء التثبيت" : "تثبيت") { Task { await model.togglePin(item) } }.tint(UnioColor.accent)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(UnioBackground())
        .navigationTitle(space.courseCode.rawValue)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showAddLink = true } label: { Label("رابط (محاضرة مسجلة، مرجع...)", systemSymbol: .link) }
                    ForEach([HubResource.Kind.file, .book, .pastWork, .reference], id: \.self) { kind in
                        Button { uploadKind = kind; importing = true } label: { Label("رفع \(HubViewModel.label(kind))", systemSymbol: .arrowUpDoc) }
                    }
                    ShareLink(item: "انضم لمساحة \(space.courseCode.rawValue) في Unio بالكود: \(space.joinCode)") {
                        Label("مشاركة كود الانضمام", systemSymbol: .squareAndArrowUp)
                    }
                } label: { Image(systemSymbol: .plusCircleFill) }
            }
        }
        .sheet(isPresented: $showAddLink) { AddLinkSheet(model: model) }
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
        .refreshable { await model.open(space) }
        .task { await model.open(space) }
    }

    private func chip(_ kind: HubResource.Kind?, _ title: String) -> some View {
        Button { filter = kind } label: { Chip(title, tint: filter == kind ? UnioColor.brand : UnioColor.textSecondary) }
            .buttonStyle(.plain)
    }

    private func icon(_ kind: HubResource.Kind) -> SFSymbol {
        switch kind {
        case .file: .docFill
        case .recording: .playRectangleFill
        case .link: .link
        case .book: .bookFill
        case .pastWork: .clockArrowCirclepath
        case .reference: .bookmarkFill
        case .note: .noteText
        }
    }
}

struct AddLinkSheet: View {
    @Bindable var model: HubViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind: HubResource.Kind = .recording
    @State private var title = ""
    @State private var details = ""
    @State private var url = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("النوع", selection: $kind) {
                    ForEach([HubResource.Kind.recording, .link, .reference, .book, .pastWork], id: \.self) { Text(HubViewModel.label($0)).tag($0) }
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
