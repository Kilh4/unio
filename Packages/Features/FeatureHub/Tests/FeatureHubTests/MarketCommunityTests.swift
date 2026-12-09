import Foundation
import Testing
@testable import FeatureHub
import UnioDomain
import UnioPreviewSupport

final class FakeMarket: MarketService, @unchecked Sendable {
    var items: [MarketListing] = []
    var reported: [String] = []
    var pageLimit = 100

    func listings(before: Date?) async throws -> [MarketListing] {
        guard let before else { return Array(items.prefix(pageLimit)) }
        return Array(items.filter { $0.createdAt < before }.prefix(pageLimit))
    }
    func photoURLs(for paths: [String]) async throws -> [String: URL] {
        Dictionary(uniqueKeysWithValues: paths.map { ($0, URL(string: "https://example.invalid/\($0)")!) })
    }
    func createListing(_ draft: MarketDraft) async throws -> MarketListing {
        let l = MarketListing(id: "n\(items.count)", title: draft.trimmedTitle, details: draft.details, price: draft.price,
                              category: draft.category, condition: draft.condition, courseCode: draft.courseCode,
                              contact: draft.trimmedContact, photoPaths: draft.photos.indices.map { "u1/n/\($0).jpg" },
                              isSold: false, createdAt: Date(), isMine: true)
        items.insert(l, at: 0)
        return l
    }
    func setSold(_ listing: MarketListing, _ sold: Bool) async throws {}
    func deleteListing(_ listing: MarketListing) async throws { items.removeAll { $0.id == listing.id } }
    func reportListing(_ listing: MarketListing) async throws { reported.append(listing.id) }
}

@MainActor
@Suite struct MarketViewModelTests {
    private func item(_ id: String, price: Double, category: MarketListing.Category, sold: Bool = false, mine: Bool = false) -> MarketListing {
        MarketListing(id: id, title: "item \(id)", details: "", price: price, category: category, condition: .good, courseCode: nil,
                      contact: "0500000000", photoPaths: ["p/\(id).jpg"], isSold: sold, createdAt: Date(), isMine: mine)
    }

    @Test func filtersHideSoldExceptMine() async {
        let hub = FakeHub()
        hub.user = "u1"
        let market = FakeMarket()
        market.items = [item("a", price: 0, category: .book), item("b", price: 30, category: .tools, sold: true),
                        item("c", price: 10, category: .tools, sold: true, mine: true)]
        let model = MarketViewModel(service: market, hub: hub, schedule: MockScheduleRepository())
        await model.load()
        #expect(model.visibleListings.map(\.id) == ["a", "c"])
        model.filter = .free
        #expect(model.visibleListings.map(\.id) == ["a"])
        model.filter = .mine
        #expect(model.visibleListings.map(\.id) == ["c"])
        #expect(model.photoURLs["p/a.jpg"] != nil)
        #expect(MarketViewModel.price(market.items[0]) == "مجاناً")
        #expect(MarketViewModel.price(market.items[1]) == "30 ر.س")
    }

    @Test func pagesUntilAShortPage() async {
        let hub = FakeHub()
        hub.user = "u1"
        let market = FakeMarket()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        market.items = (0..<5).map { i in
            MarketListing(id: "l\(i)", title: "item \(i)", details: "", price: 1, category: .book, condition: .good, courseCode: nil,
                          contact: "@x", photoPaths: [], isSold: false, createdAt: now.addingTimeInterval(Double(-i * 60)), isMine: false)
        }
        market.pageLimit = 2
        let model = MarketViewModel(service: market, hub: hub, schedule: MockScheduleRepository(), pageSize: 2)
        await model.load()
        #expect(model.listings.map(\.id) == ["l0", "l1"] && model.hasMore)
        await model.loadMoreIfNeeded(after: model.listings[0])  // not the last item: ignored
        #expect(model.listings.count == 2)
        await model.loadMoreIfNeeded(after: model.listings[1])
        await model.loadMoreIfNeeded(after: model.listings[3])
        #expect(model.listings.map(\.id) == ["l0", "l1", "l2", "l3", "l4"])
        #expect(model.hasMore == false)
    }

    @Test func publishValidatesThenInserts() async {
        let hub = FakeHub()
        hub.user = "u1"
        let model = MarketViewModel(service: FakeMarket(), hub: hub, schedule: MockScheduleRepository())
        await model.load()
        var draft = MarketDraft()
        #expect(await model.publish(draft) == false)
        #expect(model.message == MarketViewModel.describe(.title))
        draft.title = "معطف مختبر"
        draft.contact = "@me"
        draft.category = .uniform
        #expect(await model.publish(draft))
        #expect(model.listings.first?.title == "معطف مختبر")
    }

    @Test func signedOutDoesNotLoad() async {
        let model = MarketViewModel(service: FakeMarket(), hub: FakeHub(), schedule: MockScheduleRepository())
        await model.load()
        #expect(model.isSignedIn == false && model.hasLoaded)
    }
}

final class FakeCommunity: CommunityService, @unchecked Sendable {
    var people: [Lecturer] = [Lecturer(id: "l1", name: "Dr. Sara Ali", department: "Math")]
    var feed: [CommunityPost] = []
    func lecturers() async throws -> [Lecturer] { people }
    func saveLecturer(_ lecturer: Lecturer) async throws -> Lecturer {
        let saved = Lecturer(id: lecturer.id.isEmpty ? "l\(people.count + 1)" : lecturer.id, name: lecturer.name)
        people.append(saved)
        return saved
    }
    func lecturerSummaries() async throws -> [String: LecturerSummary] {
        ["l1": LecturerSummary(lecturerID: "l1", count: 1, explanation: 5, grading: 4, manner: 3)]
    }
    func reviews(for lecturer: Lecturer) async throws -> [LecturerReview] { [] }
    func rate(_ lecturer: Lecturer, scores: LecturerScores, courseCode: CourseCode?, comment: String) async throws {}
    func posts(courseCode: CourseCode?, before: Date?) async throws -> [CommunityPost] { feed }
    func publish(_ body: String, courseCode: CourseCode?) async throws -> CommunityPost {
        CommunityPost(id: "p\(feed.count)", courseCode: courseCode, body: body, createdAt: Date(), isMine: true)
    }
    func deletePost(_ post: CommunityPost) async throws {}
    func reportPost(_ post: CommunityPost) async throws {}
}

@MainActor
@Suite struct CommunityViewModelTests {
    @Test func directorySearchRatingAndFeed() async {
        let hub = FakeHub()
        hub.user = "u1"
        let model = CommunityViewModel(service: FakeCommunity(), hub: hub, schedule: MockScheduleRepository())
        await model.loadLecturers()
        #expect(model.lecturers.count == 1 && model.summaries["l1"]?.average == 4)
        model.search = "math"
        #expect(model.filteredLecturers.count == 1)
        model.search = "physics"
        #expect(model.filteredLecturers.isEmpty)
        let bad = await model.rate(model.lecturers[0], scores: LecturerScores(explanation: 0, grading: 3, manner: 3),
                                   courseCode: nil, comment: "")
        #expect(bad == false)
        #expect(await model.rate(model.lecturers[0], scores: LecturerScores(explanation: 5, grading: 3, manner: 3),
                                 courseCode: nil, comment: ""))
        #expect(await model.publish("   ", courseCode: nil) == false)
        #expect(await model.publish("القاعة تغيّرت", courseCode: CourseCode("MATH202")))
        #expect(model.posts.first?.isMine == true)
        await model.report(model.posts[0])
        #expect(model.posts.isEmpty)
    }
}
