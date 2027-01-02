import Foundation
import Testing
@testable import YuriShelfCore

@Suite("v1.9.0 Sorting, Paid Price, Tags & Migration Tests")
struct SortingAndPaidPriceTests {
    @Test("BookRepository persists paidPrice, publishedYear, purchaseChannel, purchaseDate & tags")
    func repositoryRoundTripNewFields() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("YuriShelfCore-v190-\(UUID().uuidString)", isDirectory: true)
        let container = AppGroupContainer(customRootURL: dir)
        let repo = try BookRepository(container: container)

        let boughtAt = Date(timeIntervalSince1970: 1_750_000_000)
        let book = Book(
            title: "上伊那牡丹，醉姿如百合",
            series: "上伊那牡丹，醉姿如百合",
            volume: "3",
            author: "塀",
            publisher: "東立",
            edition: "首刷限定版",
            isbn: "9786260280369",
            kind: .manga,
            price: 160,
            paidPrice: 126,
            publishedYear: 2024,
            purchaseChannel: "墊腳石",
            purchaseDate: boughtAt,
            tags: ["#神作", "首刷收藏", "神作"]
        )
        try repo.addBook(book)

        let loaded = try repo.listBooks()
        #expect(loaded.count == 1)
        let first = try #require(loaded.first)
        #expect(first.price == 160)
        #expect(first.paidPrice == 126)
        #expect(first.publishedYear == 2024)
        #expect(first.purchaseChannel == "墊腳石")
        #expect(first.purchaseDate != nil)
        #expect(first.tags == ["神作", "首刷收藏"])
    }

    @Test("LibrarySortOrder sorts by added time, published year, effective price & series count")
    func sortOrdersWorkCorrectly() {
        let t1 = Date(timeIntervalSince1970: 1_000)
        let t2 = Date(timeIntervalSince1970: 2_000)
        let t3 = Date(timeIntervalSince1970: 3_000)

        let b1 = Book(title: "A系列", volume: "1", author: "甲", publisher: "東立", kind: .manga, price: 140, paidPrice: 110, publishedYear: 2021, createdAt: t1)
        let b2 = Book(title: "B系列", volume: "1", author: "乙", publisher: "台灣角川", kind: .novel, price: 240, paidPrice: nil, publishedYear: 2025, createdAt: t3)
        let b3 = Book(title: "A系列", volume: "2", author: "甲", publisher: "東立", kind: .manga, price: 150, paidPrice: 199, publishedYear: 2023, createdAt: t2)

        let byAddedNewest = VolumeSorter.sort([b1, b2, b3], by: .addedNewest)
        #expect(byAddedNewest.map(\.id) == [b2.id, b3.id, b1.id])

        let byPublishedNewest = VolumeSorter.sort([b1, b2, b3], by: .publishedNewest)
        #expect(byPublishedNewest.map(\.id) == [b2.id, b3.id, b1.id])

        let byPriceDesc = VolumeSorter.sort([b1, b2, b3], by: .priceHighToLow)
        #expect(byPriceDesc.map(\.id) == [b2.id, b3.id, b1.id])

        let bySeriesCount = VolumeSorter.groupBySeries([b1, b2, b3], order: .seriesVolumeCountDesc)
        #expect(bySeriesCount.first?.key.series == "A系列")
        #expect(bySeriesCount.first?.count == 2)
    }

    @Test("PriceSummaryCalculator computes actualPaid basis and savings vs list price")
    func actualPaidBasisAndSavings() {
        let discounted = Book(title: "折價書", volume: "1", kind: .manga, price: 200, paidPrice: 158)
        let premium = Book(title: "絕版特裝", volume: "1", kind: .novel, price: 300, paidPrice: 450)
        let listOnly = Book(title: "原價書", volume: "1", kind: .manga, price: 140)

        let listSummary = PriceSummaryCalculator.calculate(from: [discounted, premium, listOnly], basis: .listPrice)
        #expect(listSummary.totalPrice == 640)

        let paidSummary = PriceSummaryCalculator.calculate(from: [discounted, premium, listOnly], basis: .actualPaid)
        #expect(paidSummary.totalPrice == 158 + 450 + 140)
        #expect(paidSummary.paidRecordedCount == 2)
        // Savings: (200 - 158) + (300 - 450) = +42 - 150 = -108 (net premium of 108)
        #expect(paidSummary.totalSavingsVsList == -108)
    }

    @Test("LibraryFilterEngine filters by custom tags")
    func tagFilteringWorks() {
        let b1 = Book(title: "書一", volume: "1", tags: ["神作", "簽名本"])
        let b2 = Book(title: "書二", volume: "1", tags: ["已完結"])
        var criteria = LibraryFilterCriteria()
        criteria.selectedTags = ["簽名本"]
        let filtered = LibraryFilterEngine.apply(criteria, to: [b1, b2])
        #expect(filtered.map(\.id) == [b1.id])
    }

    @Test("Pinned books and pinned series always float to top regardless of sort order")
    func pinnedBooksFloatToTop() {
        let a = Book(title: "A書", volume: "1", price: 300, isPinned: false)
        let zPinned = Book(title: "Z書", volume: "1", price: 100, isPinned: true)

        let sortedDefault = VolumeSorter.sort([a, zPinned], by: .seriesDefault)
        #expect(sortedDefault.first?.id == zPinned.id)

        let sortedByPrice = VolumeSorter.sort([a, zPinned], by: .priceHighToLow)
        #expect(sortedByPrice.first?.id == zPinned.id)

        let groups = VolumeSorter.groupBySeries([a, zPinned], order: .priceHighToLow)
        #expect(groups.first?.books.first?.id == zPinned.id)
    }

    @Test("Kingstone & Kadokawa scrapers extract publishedYear from real HTML layouts")
    func scrapersExtractPublishedYear() {
        let ksHTML = """
        <script type="application/ld+json">
        {"@type":"Book","name":"上伊那牡丹，醉姿如百合 1","isbn":"9786260251444","author":{"name":"塀"},"publisher":{"name":"東立"}}
        </script>
        <ul><li><span class="title_basic">出版日：</span>2026/12/25 </li></ul>
        """
        let ksParsed = KingstoneScraper.parseProductPage(html: ksHTML, expectedISBN: "9786260251444")
        #expect(ksParsed?.publishedYear == 2026)

        let kadoHTML = """
        <meta property="og:title" content="人妻教師與班上女高中生陷入愛戀 1" />
        <script type="application/ld+json">
        {"@type":"Product","name":"人妻教師與班上女高中生陷入愛戀 1","description":"作者：入間人間\\n上市日期：2025/04/10","offers":{"price":250}}
        </script>
        """
        let kadoParsed = KadokawaScraper.parseProductPage(html: kadoHTML, isbn: "9786264452205")
        #expect(kadoParsed?.publishedYear == 2025)
    }
}
