import Foundation
import Testing
@testable import YuriShelfCore

@Suite("完整備份與還原測試")
struct LibraryBackupTests {
    private func makeTempRepository() throws -> (BookRepository, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("YuriShelfBackupTest-\(UUID().uuidString)", isDirectory: true)
        let container = AppGroupContainer(customRootURL: dir)
        let repo = try BookRepository(container: container)
        return (repo, dir)
    }

    @Test("完整匯出與覆蓋還原可保留書架、待買清單與本機封面檔")
    func roundTripExportAndReplaceRestore() throws {
        let (sourceRepo, sourceDir) = try makeTempRepository()
        let (targetRepo, targetDir) = try makeTempRepository()
        defer {
            try? FileManager.default.removeItem(at: sourceDir)
            try? FileManager.default.removeItem(at: targetDir)
        }

        let shelfID = UUID()
        let coverBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x11, 0x22, 0x33])
        let coverFilename = try sourceRepo.saveCoverData(coverBytes, for: shelfID)

        let shelfBook = Book(
            id: shelfID,
            title: "終將成為妳",
            series: "終將成為妳",
            volume: "1",
            author: "仲谷鳰",
            publisher: "台灣角川",
            edition: "首刷限定版",
            isbn: "9789864734528",
            kind: .manga,
            coverPath: coverFilename,
            price: 140
        )
        let toBuyBook = Book(
            title: "上伊那牡丹，醉姿如百合",
            series: "上伊那牡丹，醉姿如百合",
            volume: "5",
            author: "塀",
            publisher: "東立",
            kind: .manga,
            price: 160
        )
        try sourceRepo.addBook(shelfBook)
        try sourceRepo.addToBuyItem(toBuyBook)

        let backupData = try sourceRepo.exportBackupArchive(appVersion: "1.4.0")
        let preview = try targetRepo.previewBackupArchive(from: backupData)
        #expect(preview.books.count == 1)
        #expect(preview.toBuyItems.count == 1)
        #expect(preview.coversBase64.count == 1)

        // 先放一本舊書在目標庫，確認 replace 會覆蓋清除
        try targetRepo.addBook(Book(title: "舊資料", volume: "1"))
        let report = try targetRepo.restoreBackupArchive(from: backupData, mode: .replace)

        #expect(report.restoredBooks == 1)
        #expect(report.restoredToBuy == 1)
        #expect(report.restoredCovers == 1)

        let restoredBooks = try targetRepo.listBooks()
        let restoredToBuy = try targetRepo.listToBuyItems()
        #expect(restoredBooks.count == 1)
        #expect(restoredBooks.first?.id == shelfID)
        #expect(restoredBooks.first?.edition == "首刷限定版")
        #expect(restoredToBuy.count == 1)
        #expect(restoredToBuy.first?.volume == "5")
        #expect(targetRepo.loadCoverData(filename: coverFilename) == coverBytes)
    }

    @Test("合併模式會保留現有書籍並補入備份書籍")
    func mergeRestorePreservesExistingBooks() throws {
        let (sourceRepo, sourceDir) = try makeTempRepository()
        let (targetRepo, targetDir) = try makeTempRepository()
        defer {
            try? FileManager.default.removeItem(at: sourceDir)
            try? FileManager.default.removeItem(at: targetDir)
        }

        try sourceRepo.addBook(Book(title: "安達與島村", volume: "1", kind: .novel))
        let backupData = try sourceRepo.exportBackupArchive(appVersion: "1.4.0")

        try targetRepo.addBook(Book(title: "終將成為妳", volume: "1", kind: .manga))
        _ = try targetRepo.restoreBackupArchive(from: backupData, mode: .merge)

        let merged = try targetRepo.listBooks()
        #expect(merged.count == 2)
        #expect(merged.contains { $0.title == "終將成為妳" })
        #expect(merged.contains { $0.title == "安達與島村" })
    }

    @Test("非法路徑檔名不會寫出封面目錄且損毀檔案會正確報錯")
    func rejectsCorruptArchiveAndSanitizesTraversalFilename() throws {
        let (repo, dir) = try makeTempRepository()
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(throws: LibraryBackupError.self) {
            _ = try repo.previewBackupArchive(from: Data("not-json".utf8))
        }

        let maliciousArchive = LibraryBackupArchive(
            books: [Book(title: "測試書", volume: "1", coverPath: "../../evil.jpg")],
            toBuyItems: [],
            coversBase64: ["../../evil.jpg": Data([0x01, 0x02]).base64EncodedString()]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(maliciousArchive)

        _ = try repo.restoreBackupArchive(from: encoded, mode: .replace)
        let restored = try repo.listBooks()
        #expect(restored.first?.coverPath == "evil.jpg")
        #expect(repo.loadCoverData(filename: "evil.jpg") == Data([0x01, 0x02]))
    }
}
