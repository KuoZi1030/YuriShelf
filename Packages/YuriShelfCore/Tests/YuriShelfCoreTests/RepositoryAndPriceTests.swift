import Foundation
import Testing
@testable import YuriShelfCore

@Suite("SQLite 儲存、價格統計與篩選測試")
struct RepositoryAndPriceTests {
    private func makeTempRepository() throws -> (BookRepository, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("YuriShelfTest-\(UUID().uuidString)", isDirectory: true)
        let container = AppGroupContainer(customRootURL: dir)
        let repo = try BookRepository(container: container)
        return (repo, dir)
    }

    @Test("空白啟動、CRUD、電子書清理與 Widget 快照同步")
    func startsEmptyAndPersistsCRUD() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(try repo.listBooks().isEmpty)

        let b1 = Book(title: "【電子書】上伊那牡丹，醉姿如百合", series: "【電子書】上伊那牡丹，醉姿如百合", volume: "4", author: "塀", publisher: "東立", edition: "首刷限定版", isbn: "9786260290498", kind: .manga, price: 170)
        let b2 = Book(title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合", volume: "1", author: "塀", publisher: "東立", isbn: "9786260251444", kind: .manga, price: 140)

        try repo.addBooksBatch([b1, b2])
        let listed = try repo.listBooks()
        #expect(listed.count == 2)
        #expect(listed[0].title == "上伊那牡丹，醉姿如百合")
        #expect(listed.map(\.volume) == ["1", "4"])

        let snapshot = BookRepository.loadWidgetSnapshot(container: repo.container)
        #expect(snapshot.totalCount == 2)
        #expect(snapshot.recentBooks.count == 2)

        try repo.deleteBook(id: b1.id)
        #expect(try repo.listBooks().count == 1)
    }

    @Test("Widget 快照支援大尺寸小工具最多同步 6 張近期封面")
    func widgetSnapshotCapsAtSixRecentCovers() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        let books = (1...8).map { i in
            Book(title: "百合作品", series: "百合作品", volume: "\(i)", kind: .manga)
        }
        try repo.addBooksBatch(books)

        let snapshot = BookRepository.loadWidgetSnapshot(container: repo.container)
        #expect(snapshot.totalCount == 8)
        #expect(snapshot.recentBooks.count == 6)
    }

    @Test("價格整理與蝦皮全站搜尋網址")
    func priceSummaryAndShopeeURL() {
        let books = [
            Book(title: "安達與島村", series: "安達與島村", volume: "1", publisher: "台灣角川", kind: .novel, price: 240),
            Book(title: "安達與島村", series: "安達與島村", volume: "1", publisher: "台灣角川", kind: .manga, price: 140),
            Book(title: "未定價書", series: "未定價書", volume: "1", publisher: "東立", kind: .manga, price: nil)
        ]

        let summary = PriceSummaryCalculator.calculate(from: books)
        #expect(summary.totalPrice == 380)
        #expect(summary.pricedBooksCount == 2)
        #expect(summary.averagePrice == 190)
        #expect(summary.novelTotalPrice == 240)
        #expect(summary.mangaTotalPrice == 140)
        #expect(summary.unpricedBooks.count == 1)
        #expect(PriceSummaryCalculator.formatNTD(1280) == "NT$1,280")

        let titleURL = ShopeeSearchURLBuilder.searchURL(title: "上伊那牡丹，醉姿如百合", volume: "4", isbn: "9786260290498", mode: .titleAndVolume)
        let isbnURL = ShopeeSearchURLBuilder.searchURL(title: "上伊那牡丹，醉姿如百合", volume: "4", isbn: "9786260290498", mode: .isbn)
        #expect(titleURL?.absoluteString.hasPrefix("https://shopee.tw/search?keyword=") == true)
        #expect(isbnURL?.absoluteString == "https://shopee.tw/search?keyword=9786260290498")
    }

    @Test("篩選合併截斷作者名")
    func filterMergesTruncatedAuthor() {
        let books = [
            Book(title: "作品A", series: "作品A", volume: "1", author: "備前やすのり", publisher: "東立", kind: .manga),
            Book(title: "作品A", series: "作品A", volume: "2", author: "備前やすの", publisher: "東立", kind: .manga)
        ]
        let options = LibraryFilterEngine.buildOptions(from: books)
        #expect(options.authors.count == 1)
        #expect(options.authors.first?.label == "備前やすのり")
        #expect(options.authors.first?.count == 2)

        var criteria = LibraryFilterCriteria()
        criteria.selectedAuthors = ["備前やすのり"]
        let filtered = LibraryFilterEngine.apply(criteria, to: books, authorCanonicalMap: options.authorCanonicalMap)
        #expect(filtered.count == 2)
    }

    @Test("重複判定支援前導零集數比對，且金額千分位格式化精準")
    func duplicateLeadingZeroAndNTDFormatting() {
        let existing = [
            Book(title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合", volume: "04", kind: .manga)
        ]
        let dup = DuplicateDetector.findDuplicate(
            isbn: "",
            series: "上伊那牡丹，醉姿如百合",
            volume: "4",
            kind: .manga,
            in: existing
        )
        #expect(dup != nil)
        #expect(dup?.reason == .sameSeriesVolumeAndKind)

        // 同名不同類型（小說 4 vs 漫畫 04）仍不可誤判重複
        let diffKind = DuplicateDetector.findDuplicate(
            isbn: "",
            series: "上伊那牡丹，醉姿如百合",
            volume: "4",
            kind: .novel,
            in: existing
        )
        #expect(diffKind == nil)

        #expect(PriceSummaryCalculator.formatNTD(0) == "NT$0")
        #expect(PriceSummaryCalculator.formatNTD(140) == "NT$140")
        #expect(PriceSummaryCalculator.formatNTD(1280) == "NT$1,280")
        #expect(PriceSummaryCalculator.formatNTD(1234567) == "NT$1,234,567")
    }

    @Test("搜尋結果智慧合併墊腳石（原價＋ISBN）與金石堂（作者＋出版社＋售價），且區分限定版")
    func catalogSearchMergesTcsbAndKingstoneProperly() {
        let tcsbVol1 = BookLookupResult(
            isbn: "9786260251444", found: true, title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合",
            volume: "1", author: "", publisher: "", edition: nil, kind: .unknown,
            coverURL: "https://www.tcsb.com.tw/cover1.webp", price: 140, priceNote: nil, source: "墊腳石"
        )
        let ksVol1 = BookLookupResult(
            isbn: "", found: true, title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合",
            volume: "01", author: "塀", publisher: "東立", edition: nil, kind: .manga,
            coverURL: "https://assets.kingstone.com.tw/cover1.jpg", price: 133, priceNote: "售價", source: "金石堂"
        )
        let tcsbVol4Limited = BookLookupResult(
            isbn: "9786260290498", found: true, title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合",
            volume: "4", author: "", publisher: "", edition: "首刷限定版", kind: .manga,
            coverURL: nil, price: 170, priceNote: nil, source: "墊腳石"
        )
        let ksVol4Normal = BookLookupResult(
            isbn: "", found: true, title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合",
            volume: "4", author: "塀", publisher: "東立", edition: nil, kind: .manga,
            coverURL: nil, price: 142, priceNote: "售價", source: "金石堂"
        )

        let merged = TaiwanBookLookupService.mergeSearchResults([tcsbVol1, ksVol1, tcsbVol4Limited, ksVol4Normal])
        #expect(merged.count == 3)

        let vol1 = merged.first { $0.volume == "1" }
        #expect(vol1?.isbn == "9786260251444")
        #expect(vol1?.author == "塀")
        #expect(vol1?.publisher == "東立")
        #expect(vol1?.kind == .manga)
        #expect(vol1?.price == 140)
        #expect(vol1?.priceNote == nil)
        #expect(vol1?.source == "墊腳石 / 金石堂")
    }
}
