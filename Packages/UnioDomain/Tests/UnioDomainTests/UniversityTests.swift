import Testing
@testable import UnioDomain

@Suite struct UniversityTests {
    @Test func unknownOrMissingIdFallsBackToAlAsala() {
        #expect(UniversityCatalog.university(id: nil) == UniversityCatalog.alasala)
        #expect(UniversityCatalog.university(id: "nope").id == "alasala")
        #expect(UniversityCatalog.university(id: "ksu").hasPortalSync == false)
        #expect(UniversityCatalog.alasala.hasPortalSync)
    }

    @Test func searchMatchesArabicEnglishAndId() {
        #expect(UniversityCatalog.search("الملك سعود").map(\.id) == ["ksu"])
        #expect(UniversityCatalog.search("petroleum").map(\.id) == ["kfupm"])
        #expect(UniversityCatalog.search("KFU").map(\.id).contains("kfu"))
        #expect(UniversityCatalog.search("  ").count == UniversityCatalog.all.count)
    }

    @Test func idsAreUniqueSlugs() {
        let ids = UniversityCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy { $0.range(of: "^[a-z0-9-]{2,40}$", options: .regularExpression) != nil })
    }
}
