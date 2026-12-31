import Foundation
import Testing
@testable import YuriShelfCore

@Suite("購買檢查精準集數比對與作者亂碼清理測試")
struct PurchaseCheckMatcherTests {
    @Test("查詢『安達與島村 8』時應鎖定第 8 集並判為未擁有，絕不誤拿第 3 集報已經有了")
    func exactVolumeMatchAvoidsWrongVolumeVerdict() {
        let owned: [Book] = [1, 2, 3].map { vol in
            Book(title: "安達與島村", series: "安達與島村", volume: "\(vol)", author: "入間人間", publisher: "台灣角川", kind: .novel)
        }
        let catalog: [BookLookupResult] = [3, 4, 5, 6, 8].map { vol in
            BookLookupResult(
                isbn: "978000000000\(vol)",
                found: true,
                title: "安達與島村",
                series: "安達與島村",
                volume: "\(vol)",
                author: "入間人間",
                publisher: "台灣角川",
                kind: .novel,
                price: 180,
                source: "金石堂",
                isAlreadyOwned: vol <= 3
            )
        }

        let selection = PurchaseCheckMatcher.selectBestMatch(
            for: "安達與島村 8",
            from: catalog,
            ownedBooks: owned
        )

        #expect(selection.inspectedItem?.volume == "8")
        #expect(selection.matchedOwnedBook == nil)
        #expect(selection.orderedCatalogResults.first?.volume == "8")
    }

    @Test("線上書目未包含該指定集數時，不誤拿其他已擁有集數充當結果")
    func missingCatalogVolumeReturnsUnownedForRequestedVolume() {
        let owned: [Book] = [
            Book(title: "安達與島村", series: "安達與島村", volume: "3", author: "入間人間", kind: .novel)
        ]
        let catalog: [BookLookupResult] = [
            BookLookupResult(
                isbn: "9780000000003",
                found: true,
                title: "安達與島村",
                series: "安達與島村",
                volume: "3",
                author: "入間人間",
                kind: .novel,
                source: "金石堂",
                isAlreadyOwned: true
            )
        ]

        let selection = PurchaseCheckMatcher.selectBestMatch(
            for: "安達與島村 12",
            from: catalog,
            ownedBooks: owned
        )

        #expect(selection.inspectedItem?.volume == "12")
        #expect(selection.inspectedItem?.isAlreadyOwned == false)
        #expect(selection.matchedOwnedBook == nil)
    }

    @Test("清理書店編碼損毀產生的作者亂碼方塊與問號段落")
    func authorNormalizerStripsReplacementMojibake() {
        #expect(AuthorNormalizer.clean("入間人間、\u{FFFD}\u{FFFD}") == "入間人間")
        #expect(AuthorNormalizer.clean("入間人間、??") == "入間人間")
        #expect(AuthorNormalizer.clean("入間人間 / □□") == "入間人間")
        #expect(AuthorNormalizer.clean("入間人間、のん") == "入間人間、のん")
    }

    @Test("僅搜尋系列名時會將相符系列置頂於無關書目之前")
    func seriesQueryFloatsRelevantSeriesAboveUnrelatedResults() {
        let unrelated = BookLookupResult(
            isbn: "9789863195306",
            found: true,
            title: "人間紀錄超殘虐愛神",
            series: "人間紀錄超殘虐愛神",
            volume: "2",
            source: "墊腳石"
        )
        let targetVol4 = BookLookupResult(
            isbn: "9786264005258",
            found: true,
            title: "姊姊的摯友，我的戀人",
            series: "姊姊的摯友，我的戀人",
            volume: "4",
            source: "金石堂"
        )

        let selection = PurchaseCheckMatcher.selectBestMatch(
            for: "姊姊的摯友",
            from: [unrelated, targetVol4],
            ownedBooks: []
        )

        #expect(selection.orderedCatalogResults.first?.isbn == "9786264005258")
        #expect(selection.inspectedItem?.isbn == "9786264005258")
    }
}
