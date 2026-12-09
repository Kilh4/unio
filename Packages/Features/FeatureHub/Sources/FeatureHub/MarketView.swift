#if canImport(UIKit)
import PhotosUI
import SFSafeSymbols
import SwiftUI
import UIKit
import UnioCore
import UnioDesignSystem
import UnioDomain

/// «حراج الجامعة»: students sell or give away books, notes, tools, electronics, lab coats...
/// The app never handles money: buyers reach the seller on WhatsApp, by phone, or by the handle they chose.
public struct MarketView: View {
    @Bindable var model: MarketViewModel
    @State private var adding = false

    public init(model: MarketViewModel) { _model = Bindable(model) }

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: UnioSpacing.sm)]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.md) {
                filterBar
                if model.hasLoaded && model.visibleListings.isEmpty {
                    EmptyStateView(LocalizedStringKey(model.filter == .mine ? "ما عندك إعلانات" : "ما فيه شي هنا للحين"),
                                   message: "عندك كتاب أو معطف مختبر أو آلة حاسبة ما تحتاجها؟ اعرضها لزملائك.",
                                   symbol: .bag, bundle: .module)
                    .padding(.top, UnioSpacing.xl)
                } else if !model.hasLoaded {
                    LazyVGrid(columns: columns, spacing: UnioSpacing.sm) {
                        ForEach(0..<6, id: \.self) { _ in SkeletonBlock(height: 230) }
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: UnioSpacing.sm) {
                        ForEach(model.visibleListings) { listing in
                            NavigationLink {
                                ListingDetailView(model: model, listing: listing)
                            } label: {
                                ListingCard(listing: listing, cover: listing.photoPaths.first.flatMap { model.photoURLs[$0] })
                            }
                            .buttonStyle(.plain)
                            .task { await model.loadMoreIfNeeded(after: listing) }
                        }
                    }
                }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .searchable(text: $model.search, prompt: "ابحث: كتاب، آلة حاسبة، رمز مادة")
        .navigationTitle("حراج الجامعة")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Label("اعرض غرض", systemImage: "plus") }
            }
        }
        .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
        .refreshable { await model.load() }
        .task { if !model.hasLoaded { await model.load() } }
        .sheet(isPresented: $adding) { AddListingSheet(model: model) }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: UnioSpacing.xs) {
                filterChip("الكل", symbol: "square.grid.2x2", .all)
                filterChip("مجاناً", symbol: "gift", .free)
                filterChip("إعلاناتي", symbol: "person", .mine)
                ForEach(MarketListing.Category.allCases) { category in
                    filterChip(MarketViewModel.label(category), symbol: MarketViewModel.symbol(category), .category(category))
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private func filterChip(_ title: String, symbol: String, _ filter: MarketViewModel.Filter) -> some View {
        let selected = model.filter == filter
        return Button {
            withAnimation(UnioMotion.snappy) { model.filter = filter }
        } label: {
            Label(title, systemImage: symbol)
                .font(UnioFont.caption)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .foregroundStyle(selected ? Color.white : UnioColor.textPrimary)
                .background(selected ? AnyShapeStyle(UnioColor.brand) : AnyShapeStyle(Material.thinMaterial), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ListingCard: View {
    let listing: MarketListing
    let cover: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: UnioSpacing.xs) {
            ZStack(alignment: .topLeading) {
                ListingPhoto(url: cover, category: listing.category)
                    .frame(height: 140)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: UnioRadius.md, style: .continuous))
                if listing.isSold {
                    Text("تم البيع").font(UnioFont.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(UnioColor.danger, in: Capsule())
                        .padding(6)
                }
            }
            Text(listing.title).font(UnioFont.headline).foregroundStyle(UnioColor.textPrimary).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text(MarketViewModel.price(listing))
                    .font(UnioFont.headline.monospacedDigit())
                    .foregroundStyle(listing.isFree ? UnioColor.success : UnioColor.brand)
                Spacer(minLength: 0)
                Text(MarketViewModel.label(listing.condition)).font(.caption2).foregroundStyle(UnioColor.textSecondary).lineLimit(1)
            }
        }
        .padding(UnioSpacing.xs)
        .unioGlass(cornerRadius: UnioRadius.lg)
        .opacity(listing.isSold ? 0.7 : 1)
        .accessibilityElement(children: .combine)
    }
}

struct ListingPhoto: View {
    let url: URL?
    let category: MarketListing.Category

    var body: some View {
        if let url {
            AsyncImage(url: url, transaction: Transaction(animation: UnioMotion.smooth)) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill().transition(.opacity)
                case .failure: placeholder
                default: ZStack { placeholder; ProgressView() }
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(UnioColor.course(category.rawValue).opacity(0.18))
            Image(systemName: MarketViewModel.symbol(category)).font(.largeTitle)
                .foregroundStyle(UnioColor.course(category.rawValue))
        }
        .accessibilityHidden(true)
    }
}

struct ListingDetailView: View {
    @Bindable var model: MarketViewModel
    let listing: MarketListing
    @State private var confirmDelete = false
    @State private var confirmReport = false
    @Environment(\.dismiss) private var dismiss

    /// The model holds the live copy (sold toggles); fall back to the one we were opened with.
    private var current: MarketListing { model.listings.first { $0.id == listing.id } ?? listing }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UnioSpacing.md) {
                gallery
                VStack(alignment: .leading, spacing: UnioSpacing.xs) {
                    Text(current.title).font(UnioFont.title).foregroundStyle(UnioColor.textPrimary)
                    Text(MarketViewModel.price(current)).font(UnioFont.number)
                        .foregroundStyle(current.isFree ? UnioColor.success : UnioColor.brand)
                    HStack(spacing: UnioSpacing.xs) {
                        Chip(MarketViewModel.label(current.category), tint: UnioColor.course(current.category.rawValue))
                        Chip(MarketViewModel.label(current.condition), tint: UnioColor.textSecondary)
                        if let code = current.courseCode { Chip(code.rawValue, tint: UnioColor.course(code.rawValue)) }
                        if current.isSold { Chip("تم البيع", tint: UnioColor.danger) }
                    }
                    Text("نُشر " + current.createdAt.formatted(.relative(presentation: .named)))
                        .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
                }
                if !current.details.isEmpty {
                    UnioCard { Text(current.details).font(UnioFont.body).textSelection(.enabled) }
                }
                if current.isMine { sellerActions } else { buyerActions }
            }
            .padding(UnioSpacing.md)
        }
        .background(UnioBackground())
        .navigationTitle(current.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: UnioLinks.download,
                          message: Text(UnioLinks.Invite.listing(title: current.title, price: MarketViewModel.price(current)))) {
                    Label("شارك الإعلان", systemSymbol: .squareAndArrowUp)
                }
            }
        }
        .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
        .task { await model.loadPhotos(for: listing) }
        .confirmationDialog("تحذف إعلان «\(current.title)»؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("احذف الإعلان", role: .destructive) {
                Task {
                    await model.delete(current)
                    dismiss()
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("ينحذف الإعلان وصوره نهائياً.") }
        .confirmationDialog("تبلّغ عن «\(current.title)»؟", isPresented: $confirmReport, titleVisibility: .visible) {
            Button("بلّغ عن الإعلان", role: .destructive) {
                Task {
                    await model.report(current)
                    dismiss()
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("للإعلانات المخالفة أو الاحتيال. ينخفي الإعلان بعد 3 بلاغات.") }
    }

    @ViewBuilder private var gallery: some View {
        let urls = current.photoPaths.map { model.photoURLs[$0] }
        if urls.isEmpty {
            ListingPhoto(url: nil, category: current.category)
                .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: UnioRadius.lg, style: .continuous))
        } else {
            TabView {
                ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                    ListingPhoto(url: url, category: current.category)
                        .accessibilityLabel("صورة \(index + 1) من \(urls.count)")
                }
            }
            .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .always : .never))
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: UnioRadius.lg, style: .continuous))
        }
    }

    private var buyerActions: some View {
        UnioCard {
            SectionHeader("تواصل مع البائع", symbol: .bubbleLeftAndBubbleRightFill, bundle: .module)
            if let wa = current.whatsAppURL {
                Link(destination: wa) {
                    Label("راسله واتساب", systemImage: "message.fill").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).tint(UnioColor.success)
            }
            let digits = current.contact.compactMap(\.wholeNumberValue).map(String.init).joined()
            if digits.count >= 9, let tel = URL(string: "tel:\(digits)") {
                Link(destination: tel) {
                    Label("اتصل", systemImage: "phone.fill").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
            Button {
                UIPasteboard.general.string = current.contact
                model.message = "انسخ: \(current.contact)"
            } label: {
                Label("انسخ التواصل: \(current.contact)", systemImage: "doc.on.doc").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            Text("قابل البائع داخل الكلية، وافحص الغرض قبل ما تدفع. لا تحوّل فلوس مقدماً.")
                .font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
            Button("بلّغ عن الإعلان", role: .destructive) { confirmReport = true }
                .font(UnioFont.caption).frame(minHeight: 44)
        }
        .tint(UnioColor.brand)
    }

    private var sellerActions: some View {
        UnioCard {
            SectionHeader("إعلانك", symbol: .personCropCircle, bundle: .module)
            Text("يشوفون التواصل: \(current.contact)").font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
            Button {
                Task { await model.toggleSold(current) }
            } label: {
                Label(current.isSold ? "رجّعه متاح" : "تم البيع", systemImage: current.isSold ? "arrow.uturn.backward" : "checkmark.seal.fill")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isBusy)
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("احذف الإعلان", systemImage: "trash").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .tint(UnioColor.brand)
    }
}

struct AddListingSheet: View {
    @Bindable var model: MarketViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("market.lastContact") private var lastContact = ""
    @State private var draft = MarketDraft()
    @State private var isFree = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var previews: [UIImage] = []
    @State private var loadingPhotos = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: MarketDraft.maxPhotos, matching: .images) {
                        Label(previews.isEmpty ? "أضف صور (حتى 4)" : "غيّر الصور", systemImage: "photo.on.rectangle.angled")
                    }
                    if loadingPhotos { ProgressView() }
                    if !previews.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: UnioSpacing.xs) {
                                ForEach(Array(previews.enumerated()), id: \.offset) { _, image in
                                    Image(uiImage: image).resizable().scaledToFill()
                                        .frame(width: 84, height: 84)
                                        .clipShape(RoundedRectangle(cornerRadius: UnioRadius.sm, style: .continuous))
                                }
                            }
                        }
                    }
                } footer: { Text("تتصغر الصور وتنشال منها بيانات الموقع قبل الرفع.") }

                Section {
                    TextField("العنوان، مثال: كتاب Calculus الطبعة 9", text: $draft.title)
                    Picker("النوع", selection: $draft.category) {
                        ForEach(MarketListing.Category.allCases) { Text(MarketViewModel.label($0)).tag($0) }
                    }
                    Picker("الحالة", selection: $draft.condition) {
                        ForEach(MarketListing.Condition.allCases) { Text(MarketViewModel.label($0)).tag($0) }
                    }
                    Picker("لمادة", selection: $draft.courseCode) {
                        Text("بدون").tag(CourseCode?.none)
                        ForEach(Array(Set(model.myCourses)).sorted(), id: \.self) { Text($0.rawValue).tag(CourseCode?.some($0)) }
                    }
                }

                Section("السعر") {
                    Toggle("مجاناً", isOn: $isFree.animation(UnioMotion.snappy))
                    if !isFree {
                        HStack {
                            TextField("السعر", value: $draft.price, format: .number)
                                .keyboardType(.decimalPad)
                            Text("ر.س").foregroundStyle(UnioColor.textSecondary)
                        }
                    }
                }

                Section {
                    TextField("الوصف (اختياري)", text: $draft.details, axis: .vertical).lineLimit(3...8)
                }

                Section {
                    TextField("جوال واتساب أو حساب، مثال: 05xxxxxxxx", text: $draft.contact)
                        .textContentType(.telephoneNumber)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: { Text("التواصل") } footer: {
                    Text("يظهر لكل الطلاب المسجلين في التطبيق. لو حطيت جوال يطلع لهم زر واتساب.")
                }
            }
            .navigationTitle("اعرض غرض")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("انشر") { Task { await publish() } }
                        .disabled(model.isBusy || loadingPhotos || draft.trimmedTitle.count < 3 || draft.trimmedContact.count < 3)
                }
            }
            .overlay { if model.isBusy { ProgressView().controlSize(.large) } }
            .overlay(alignment: .bottom) { CommunityToast(message: $model.message) }
            .onAppear { if draft.contact.isEmpty { draft.contact = lastContact } }
            .onChange(of: pickerItems) { _, items in Task { await loadPhotos(items) } }
            .interactiveDismissDisabled(model.isBusy)
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        loadingPhotos = true
        defer { loadingPhotos = false }
        var jpegs: [Data] = []
        var images: [UIImage] = []
        for item in items.prefix(MarketDraft.maxPhotos) {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let jpeg = Self.downscaledJPEG(data), let image = UIImage(data: jpeg) else { continue }
            jpegs.append(jpeg)
            images.append(image)
        }
        draft.photos = jpegs
        previews = images
    }

    private func publish() async {
        var final = draft
        if isFree { final.price = 0 }
        if await model.publish(final) {
            lastContact = final.trimmedContact
            dismiss()
        }
    }

    /// Re-encoding through UIImage drops EXIF (including GPS); the long side is capped at 1600 px.
    static func downscaledJPEG(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.75), jpeg.count <= MarketDraft.maxPhotoBytes else {
            return resized.jpegData(compressionQuality: 0.5)
        }
        return jpeg
    }
}
#endif
