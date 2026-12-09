import Foundation
import Observation
import UnioCore
import UnioDomain

/// «حراج الجامعة»: browse, filter and post used items. Contact happens outside the app (WhatsApp / call / handle).
@MainActor
@Observable
public final class MarketViewModel {
    public enum Filter: Hashable, Sendable {
        case all, mine, free, category(MarketListing.Category)
    }

    public private(set) var listings: [MarketListing] = []
    public private(set) var photoURLs: [String: URL] = [:]
    public private(set) var isSignedIn = false
    public private(set) var myCourses: [CourseCode] = []
    public private(set) var hasLoaded = false
    /// False once a page comes back shorter than a full page.
    public private(set) var hasMore = true
    private var isLoadingMore = false
    /// Page size used to detect the last page; matches the server's page.
    private let pageSize: Int
    public var filter: Filter = .all
    public var search = ""
    public var isBusy = false
    public var message: String?

    private let service: any MarketService
    private let hub: any HubService
    private let schedule: any ScheduleRepository

    public init(service: any MarketService, hub: any HubService, schedule: any ScheduleRepository, pageSize: Int = 40) {
        self.service = service
        self.pageSize = pageSize
        self.hub = hub
        self.schedule = schedule
    }

    public func load() async {
        isSignedIn = hub.isConfigured ? await hub.currentUserID() != nil : false
        myCourses = (await schedule.schedule().value?.sections ?? []).map(\.course.code)
        guard isSignedIn else { hasLoaded = true; return }
        await run {
            let page = try await self.service.listings(before: nil)
            self.listings = page
            self.hasMore = page.count >= self.pageSize
            await self.refreshPhotos()
        }
        hasLoaded = true
    }

    /// Call from the last visible item's `onAppear`: fetches the next page once.
    public func loadMoreIfNeeded(after listing: MarketListing) async {
        guard hasMore, !isLoadingMore, listing.id == visibleListings.last?.id, let cursor = listings.last?.createdAt else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        guard let page = try? await service.listings(before: cursor) else { return }
        let known = Set(listings.map(\.id))
        listings.append(contentsOf: page.filter { !known.contains($0.id) })
        hasMore = page.count >= pageSize
        await refreshPhotos()
    }

    private func refreshPhotos() async {
        // Only the cover photo of each listing is needed for the grid; the detail screen asks for the rest.
        let covers = listings.compactMap(\.photoPaths.first).filter { photoURLs[$0] == nil }
        if let urls = try? await service.photoURLs(for: covers) { photoURLs.merge(urls) { $1 } }
    }

    public func loadPhotos(for listing: MarketListing) async {
        let missing = listing.photoPaths.filter { photoURLs[$0] == nil }
        guard !missing.isEmpty else { return }
        if let urls = try? await service.photoURLs(for: missing) { photoURLs.merge(urls) { $1 } }
    }

    public var visibleListings: [MarketListing] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return listings.filter { item in
            let matchesFilter: Bool = switch filter {
            case .all: !item.isSold || item.isMine
            case .mine: item.isMine
            case .free: item.isFree && !item.isSold
            case .category(let c): item.category == c && (!item.isSold || item.isMine)
            }
            guard matchesFilter else { return false }
            guard !q.isEmpty else { return true }
            return item.title.lowercased().contains(q) || item.details.lowercased().contains(q)
                || (item.courseCode?.rawValue.lowercased().contains(q) ?? false)
        }
    }

    public func publish(_ draft: MarketDraft) async -> Bool {
        if let problem = draft.problems.first {
            message = Self.describe(problem)
            return false
        }
        var ok = false
        await run {
            let created = try await self.service.createListing(draft)
            self.listings.insert(created, at: 0)
            await self.refreshPhotos()
            self.message = "نزل إعلانك في الحراج"
            ok = true
        }
        return ok
    }

    public func toggleSold(_ listing: MarketListing) async {
        await run {
            try await self.service.setSold(listing, !listing.isSold)
            if let i = self.listings.firstIndex(where: { $0.id == listing.id }) { self.listings[i].isSold.toggle() }
        }
    }

    public func delete(_ listing: MarketListing) async {
        await run {
            try await self.service.deleteListing(listing)
            self.listings.removeAll { $0.id == listing.id }
        }
    }

    public func report(_ listing: MarketListing) async {
        await run {
            try await self.service.reportListing(listing)
            self.listings.removeAll { $0.id == listing.id }
            self.message = "وصل البلاغ، ينخفي الإعلان بعد 3 بلاغات"
        }
    }

    public static func describe(_ problem: MarketDraft.Problem) -> String {
        switch problem {
        case .title: "اكتب عنوان من 3 إلى 80 حرف"
        case .details: "الوصف أطول من 1000 حرف"
        case .price: "السعر غير صحيح"
        case .contact: "اكتب رقم جوال أو حساب للتواصل"
        case .photos: "الحد 4 صور"
        }
    }

    public static func label(_ category: MarketListing.Category) -> String {
        switch category {
        case .book: "كتب"
        case .notes: "ملخصات"
        case .tools: "أدوات"
        case .electronics: "إلكترونيات"
        case .uniform: "لبس ومعطف"
        case .furniture: "أثاث"
        case .other: "أخرى"
        }
    }

    public static func symbol(_ category: MarketListing.Category) -> String {
        switch category {
        case .book: "book.closed"
        case .notes: "doc.text"
        case .tools: "pencil.and.ruler"
        case .electronics: "laptopcomputer"
        case .uniform: "tshirt"
        case .furniture: "chair.lounge"
        case .other: "shippingbox"
        }
    }

    public static func label(_ condition: MarketListing.Condition) -> String {
        switch condition {
        case .new: "جديد"
        case .likeNew: "شبه جديد"
        case .good: "مستعمل نظيف"
        case .fair: "عليه آثار استخدام"
        }
    }

    public static func price(_ listing: MarketListing) -> String {
        if listing.isFree { return "مجاناً" }
        let whole = listing.price.rounded() == listing.price
        return (whole ? String(Int(listing.price)) : String(format: "%.2f", listing.price)) + " ر.س"
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do { try await work() } catch let error as HubError {
            message = HubViewModel.describe(error)
            if error == .notSignedIn { isSignedIn = false }
        } catch {
            message = "صار خطأ، تأكد من الإنترنت"
        }
    }
}
