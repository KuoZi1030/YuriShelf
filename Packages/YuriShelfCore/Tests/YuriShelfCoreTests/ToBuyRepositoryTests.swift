import Foundation
import Testing
@testable import YuriShelfCore

@Suite("待買清單資料庫與勾選移入書架測試")
struct ToBuyRepositoryTests {
    private func makeTempRepository() throws -> (BookRepository, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("YuriShelfToBuyTest_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let container = AppGroupContainer(customRootURL: dir)
        let repo = try BookRepository(container: container)
        return (repo, dir)
    }

    @Test("待買清單新增、編輯、排序與刪除")
    func toBuyCRUDAndSorting() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        let v3 = Book(title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合", volume: "3", kind: .manga, price: 160)
        let v1 = Book(title: "上伊那牡丹，醉姿如百合", series: "上伊那牡丹，醉姿如百合", volume: "1", kind: .manga, price: 140)
        try repo.addToBuyItem(v3)
        try repo.addToBuyItem(v1)

        let listed = try repo.listToBuyItems()
        #expect(listed.count == 2)
        #expect(listed.map(\.volume) == ["1", "3"])
        #expect(try repo.listBooks().isEmpty)

        var edited = v1
        edited.price = 150
        try repo.updateToBuyItem(edited)
        #expect(try repo.listToBuyItems().first(where: { $0.id == v1.id })?.price == 150)

        try repo.deleteToBuyItem(id: v3.id)
        #expect(try repo.listToBuyItems().count == 1)
    }

    @Test("勾選待買書籍移入書架與復原，本地封面檔絕不遺失")
    func moveToBookshelfAndUndoPreservesCover() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        var item = Book(
            title: "安達與島村",
            series: "安達與島村",
            volume: "13",
            author: "入間人間",
            publisher: "台灣角川",
            isbn: "9786264455183",
            kind: .novel,
            price: 320
        )
        let coverFilename = try repo.saveCoverData(Data([0xFF, 0xD8, 0xFF, 0xD9]), for: item.id)
        item.coverPath = coverFilename
        try repo.addToBuyItem(item)

        // 勾選移入書架
        let moved = try repo.moveToBuyItemToBookshelf(id: item.id)
        #expect(moved != nil)
        #expect(try repo.listToBuyItems().isEmpty)
        let shelfBooks = try repo.listBooks()
        #expect(shelfBooks.count == 1)
        #expect(shelfBooks[0].id == item.id)
        #expect(shelfBooks[0].coverPath == coverFilename)
        #expect(repo.loadCoverData(filename: coverFilename) != nil)

        // 重複呼叫移入（防連點）應安全回傳 nil 不重複寫入
        let duplicateMove = try repo.moveToBuyItemToBookshelf(id: item.id)
        #expect(duplicateMove == nil)
        #expect(try repo.listBooks().count == 1)

        // 復原退回待買清單
        try repo.undoMoveToBuyItemToBookshelf(book: moved!)
        #expect(try repo.listBooks().isEmpty)
        #expect(try repo.listToBuyItems().count == 1)
        #expect(repo.loadCoverData(filename: coverFilename) != nil)
    }
}
