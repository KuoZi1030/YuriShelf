import Foundation

/// 完整書庫備份封存格式（JSON，含書架、待買清單與本機封面圖檔 Base64）。
/// 專為 SideStore 側載重簽、換機遷移與 iCloud 雲碟安全備份設計。
public struct LibraryBackupArchive: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let exportedAt: Date
    public let appVersion: String
    public let books: [Book]
    public let toBuyItems: [Book]
    /// 對應 `book.coverPath` 檔名 → 圖片原始位元組（Base64 編碼）。
    public let coversBase64: [String: String]

    public init(
        schemaVersion: Int = LibraryBackupArchive.currentSchemaVersion,
        exportedAt: Date = Date(),
        appVersion: String = "1.4.0",
        books: [Book],
        toBuyItems: [Book],
        coversBase64: [String: String]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.books = books
        self.toBuyItems = toBuyItems
        self.coversBase64 = coversBase64
    }
}

public enum BackupRestoreMode: String, Sendable {
    /// 保留現有書庫，合併寫入備份中的書籍、待買與封面（相同 ID 以備份覆蓋）。
    case merge
    /// 清空現有書架與待買後，完整還原備份狀態。
    case replace
}

public struct BackupRestoreReport: Sendable, Equatable {
    public let restoredBooks: Int
    public let restoredToBuy: Int
    public let restoredCovers: Int

    public init(restoredBooks: Int, restoredToBuy: Int, restoredCovers: Int) {
        self.restoredBooks = restoredBooks
        self.restoredToBuy = restoredToBuy
        self.restoredCovers = restoredCovers
    }
}

public enum LibraryBackupError: LocalizedError, Sendable {
    case invalidArchiveFormat
    case unsupportedSchemaVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidArchiveFormat:
            return "備份檔格式不正確或已損毀，請確認是否為百合書架匯出的 JSON 備份檔。"
        case .unsupportedSchemaVersion(let version):
            return "此備份檔版本（v\(version)）較新，請先將百合書架更新至最新版本後再還原。"
        }
    }
}

public extension BookRepository {
    /// 匯出完整書庫（書架＋待買＋本機已快取封面）為 JSON Data。
    func exportBackupArchive(appVersion: String = "1.4.0") throws -> Data {
        let books = try listBooks()
        let toBuy = try listToBuyItems()

        var coverFilenames = Set<String>()
        for book in books {
            if let path = book.coverPath, !path.isEmpty {
                coverFilenames.insert(Self.sanitizedCoverFilename(path))
            }
        }
        for item in toBuy {
            if let path = item.coverPath, !path.isEmpty {
                coverFilenames.insert(Self.sanitizedCoverFilename(path))
            }
        }

        var coversBase64: [String: String] = [:]
        for filename in coverFilenames.sorted() {
            if let data = loadCoverData(filename: filename), !data.isEmpty {
                coversBase64[filename] = data.base64EncodedString()
            }
        }

        let archive = LibraryBackupArchive(
            schemaVersion: LibraryBackupArchive.currentSchemaVersion,
            exportedAt: Date(),
            appVersion: appVersion,
            books: books,
            toBuyItems: toBuy,
            coversBase64: coversBase64
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(archive)
    }

    /// 驗證並預覽備份檔內容（不修改現有資料庫）。
    func previewBackupArchive(from data: Data) throws -> LibraryBackupArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let archive = try? decoder.decode(LibraryBackupArchive.self, from: data) else {
            throw LibraryBackupError.invalidArchiveFormat
        }
        guard archive.schemaVersion <= LibraryBackupArchive.currentSchemaVersion else {
            throw LibraryBackupError.unsupportedSchemaVersion(archive.schemaVersion)
        }
        return archive
    }

    /// 從備份檔還原書架、待買與本機封面圖檔。
    @discardableResult
    func restoreBackupArchive(from data: Data, mode: BackupRestoreMode) throws -> BackupRestoreReport {
        let archive = try previewBackupArchive(from: data)

        // 先安全寫回本機封面檔（嚴格濾除路徑穿越字元）
        var restoredCoverCount = 0
        for (rawFilename, b64) in archive.coversBase64 {
            let safeName = Self.sanitizedCoverFilename(rawFilename)
            guard !safeName.isEmpty, let imgData = Data(base64Encoded: b64), !imgData.isEmpty else {
                continue
            }
            let fileURL = container.coverFileURL(named: safeName)
            try imgData.write(to: fileURL, options: .atomic)
            restoredCoverCount += 1
        }

        let sanitizedBooks = archive.books.map { book -> Book in
            var copy = book
            copy.title = EbookCleaner.clean(copy.title)
            copy.series = EbookCleaner.clean(copy.series.isEmpty ? copy.title : copy.series)
            if let coverPath = copy.coverPath {
                let safe = Self.sanitizedCoverFilename(coverPath)
                copy.coverPath = safe.isEmpty ? nil : safe
            }
            return copy
        }

        let sanitizedToBuy = archive.toBuyItems.map { item -> Book in
            var copy = item
            copy.title = EbookCleaner.clean(copy.title)
            copy.series = EbookCleaner.clean(copy.series.isEmpty ? copy.title : copy.series)
            if let coverPath = copy.coverPath {
                let safe = Self.sanitizedCoverFilename(coverPath)
                copy.coverPath = safe.isEmpty ? nil : safe
            }
            return copy
        }

        try applyRestoredRecords(books: sanitizedBooks, toBuyItems: sanitizedToBuy, mode: mode)

        // 完整覆蓋模式下，順手清理未再被引用的殘留封面檔
        if mode == .replace {
            let activeCovers = Set((sanitizedBooks + sanitizedToBuy).compactMap(\.coverPath))
            if let files = try? FileManager.default.contentsOfDirectory(at: container.coversDirectoryURL, includingPropertiesForKeys: nil) {
                for fileURL in files where !activeCovers.contains(fileURL.lastPathComponent) {
                    try? FileManager.default.removeItem(at: fileURL)
                }
            }
        }

        return BackupRestoreReport(
            restoredBooks: sanitizedBooks.count,
            restoredToBuy: sanitizedToBuy.count,
            restoredCovers: restoredCoverCount
        )
    }

    /// 計算目前書架與待買共佔用幾張本機封面檔（供備份介面顯示摘要）。
    func countLocalCovers() -> Int {
        guard let files = try? FileManager.default.contentsOfDirectory(at: container.coversDirectoryURL, includingPropertiesForKeys: nil) else {
            return 0
        }
        return files.filter { !$0.lastPathComponent.hasPrefix(".") }.count
    }

    private static func sanitizedCoverFilename(_ raw: String) -> String {
        let base = URL(fileURLWithPath: raw).lastPathComponent
        if base == "." || base == ".." || base.contains("/") || base.contains("\\") {
            return ""
        }
        return base
    }
}
