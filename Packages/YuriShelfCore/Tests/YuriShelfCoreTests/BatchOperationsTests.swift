import Foundation
import Testing
@testable import YuriShelfCore

@Suite("批量管理功能驗收測試")
struct BatchOperationsTests {
    private func makeTempRepository() throws -> (BookRepository, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("YuriShelfBatchTest-\(UUID().uuidString)", isDirectory: true)
        let container = AppGroupContainer(customRootURL: dir)
        let repo = try BookRepository(container: container)
        return (repo, dir)
    }

    @Test("驗收 1：批量編輯僅修改有填／有選欄位，未碰欄位保持原值，並支援各欄位清除")
    func batchEditPartialUpdateAndClear() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        let book1 = Book(
            title: "上伊那牡丹，醉姿如百合",
            series: "上伊那牡丹，醉姿如百合",
            volume: "1",
            author: "塀",
            publisher: "舊出版社",
            edition: "首刷限定版",
            isbn: "9786260251444",
            kind: .unknown,
            price: 150,
            notes: "保留備註"
        )
        let book2 = Book(
            title: "上伊那牡丹，醉姿如百合",
            series: "上伊那牡丹，醉姿如百合",
            volume: "2",
            author: "塀",
            publisher: "舊出版社",
            edition: nil,
            isbn: "9786260251451",
            kind: .unknown,
            price: 150
        )
        try repo.addBooksBatch([book1, book2])

        // 僅修改類型為漫畫＋出版社為東立；作者、版本、定價、備註應完全保留
        let patch1 = BatchEditPatch(kind: .set(.manga), publisher: .set("東立"))
        let res1 = repo.batchUpdateBooks(ids: [book1.id], patch: patch1)
        #expect(res1.isFullSuccess)
        #expect(res1.succeededCount == 1)

        let after1 = try repo.listBooks()
        let updated1 = try #require(after1.first(where: { $0.id == book1.id }))
        let untouched2 = try #require(after1.first(where: { $0.id == book2.id }))

        #expect(updated1.kind == .manga)
        #expect(updated1.publisher == "東立")
        #expect(updated1.author == "塀")
        #expect(updated1.edition == "首刷限定版")
        #expect(updated1.price == 150)
        #expect(updated1.notes == "保留備註")
        #expect(untouched2.publisher == "舊出版社")
        #expect(untouched2.kind == .unknown)

        // 測試清除各欄位
        let clearPatch = BatchEditPatch(
            kind: .clear,
            publisher: .clear,
            author: .clear,
            series: .clear,
            edition: .clear,
            price: .clear
        )
        let res2 = repo.batchUpdateBooks(ids: [book1.id], patch: clearPatch)
        #expect(res2.isFullSuccess)

        let afterClear = try #require(try repo.listBooks().first(where: { $0.id == book1.id }))
        #expect(afterClear.kind == .unknown)
        #expect(afterClear.publisher == "")
        #expect(afterClear.author == "")
        #expect(afterClear.series == "")
        #expect(afterClear.edition == nil)
        #expect(afterClear.price == nil)
        #expect(afterClear.notes == "保留備註")
    }

    @Test("驗收 2 & 3：全選與取消全選僅作用於當前篩選後可見書籍")
    func selectAllRespectsVisibleFilter() {
        let books = [
            Book(title: "安達與島村", series: "安達與島村", volume: "1", publisher: "台灣角川", kind: .novel),
            Book(title: "安達與島村", series: "安達與島村", volume: "2", publisher: "台灣角川", kind: .novel),
            Book(title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合", volume: "1", publisher: "東立", kind: .manga)
        ]

        // 無篩選時全選 -> 3 本；再按取消全選 -> 0 本
        let allSelected = BatchSelectionHelper.toggleSelectAllVisible(visibleBooks: books, currentSelection: [])
        #expect(allSelected.count == 3)
        #expect(BatchSelectionHelper.areAllVisibleSelected(visibleBooks: books, selection: allSelected))

        let cleared = BatchSelectionHelper.toggleSelectAllVisible(visibleBooks: books, currentSelection: allSelected)
        #expect(cleared.isEmpty)

        // 篩選只剩東立 (1 本) -> 全選只勾到這 1 本
        var criteria = LibraryFilterCriteria()
        criteria.selectedPublishers = ["東立"]
        let options = LibraryFilterEngine.buildOptions(from: books)
        let visible = LibraryFilterEngine.apply(criteria, to: books, authorCanonicalMap: options.authorCanonicalMap)
        #expect(visible.count == 1)

        let filteredSelected = BatchSelectionHelper.toggleSelectAllVisible(visibleBooks: visible, currentSelection: [])
        #expect(filteredSelected == Set(visible.map(\.id)))
        #expect(filteredSelected.count == 1)
    }

    @Test("驗收 4：同名小說與漫畫整組勾選互不跨類型干擾，且刪除清單依系列與集數排序")
    func groupSelectionDoesNotCrossKindsAndDeleteSummaryIsSorted() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        let novel1 = Book(title: "安達與島村", series: "安達與島村", volume: "1", kind: .novel)
        let novel2 = Book(title: "安達與島村", series: "安達與島村", volume: "2", kind: .novel)
        let manga4 = Book(title: "安達與島村", series: "安達與島村", volume: "4", kind: .manga)
        let manga1 = Book(title: "安達與島村", series: "安達與島村", volume: "1", kind: .manga)
        let manga2 = Book(title: "安達與島村", series: "安達與島村", volume: "2", kind: .manga)
        try repo.addBooksBatch([novel1, novel2, manga4, manga1, manga2])

        let listed = try repo.listBooks()
        let groups = VolumeSorter.groupBySeries(listed)
        #expect(groups.count == 2)

        let mangaGroup = try #require(groups.first(where: { $0.key.kind == .manga }))
        let novelGroup = try #require(groups.first(where: { $0.key.kind == .novel }))

        // 勾選 1 本漫畫 -> 應顯示 partial(1/3)
        let partialSel: Set<UUID> = [manga1.id]
        #expect(BatchSelectionHelper.groupSelectionState(for: mangaGroup, selection: partialSel) == .partial(selected: 1, total: 3))
        #expect(BatchSelectionHelper.groupSelectionState(for: novelGroup, selection: partialSel) == .none(total: 2))

        // 整組勾選漫畫組 -> 只勾到漫畫 3 本，不跨類型勾小說
        let afterGroupToggle = BatchSelectionHelper.toggleGroupSelection(for: mangaGroup, currentSelection: partialSel)
        #expect(afterGroupToggle == Set([manga1.id, manga2.id, manga4.id]))
        #expect(BatchSelectionHelper.groupSelectionState(for: mangaGroup, selection: afterGroupToggle) == .all(total: 3))
        #expect(BatchSelectionHelper.groupSelectionState(for: novelGroup, selection: afterGroupToggle) == .none(total: 2))

        // 驗證刪除確認清單依集數由小到大排序
        let toDelete = listed.filter { afterGroupToggle.contains($0.id) }
        let summaryLines = BatchDeleteSummaryFormatter.summarize(toDelete)
        #expect(summaryLines.count == 1)
        #expect(summaryLines[0].displayLine == "安達與島村 1、2、4")
        #expect(summaryLines[0].bookCount == 3)

        // 執行批量刪除 -> 總本數從 5 減為 2，小說兩本完整保留
        let deleteResult = repo.batchDeleteBooks(ids: afterGroupToggle)
        #expect(deleteResult.isFullSuccess)
        #expect(deleteResult.succeededCount == 3)
        let remaining = try repo.listBooks()
        #expect(remaining.count == 2)
        #expect(remaining.allSatisfy { $0.kind == .novel })
    }

    @Test("批量修改系列與類型後分組與集數排序即時更新，且能回報部分失敗")
    func batchEditReordersSeriesAndReportsPartialFailure() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        let b3 = Book(title: "測試作品", series: "舊系列", volume: "3", kind: .novel)
        let b1 = Book(title: "測試作品", series: "舊系列", volume: "1", kind: .novel)
        try repo.addBooksBatch([b3, b1])

        let nonexistentID = UUID()
        let patch = BatchEditPatch(kind: .set(.manga), series: .set("新系列"))
        let result = repo.batchUpdateBooks(ids: [b3.id, b1.id, nonexistentID], patch: patch)

        #expect(result.isPartialSuccess)
        #expect(result.succeededCount == 2)
        #expect(result.failedCount == 1)
        #expect(result.failures.first?.id == nonexistentID)

        let groups = VolumeSorter.groupBySeries(try repo.listBooks())
        #expect(groups.count == 1)
        #expect(groups[0].key.series == "新系列")
        #expect(groups[0].key.kind == .manga)
        #expect(groups[0].books.map(\.volume) == ["1", "3"])
    }
}
