import Foundation

/// 書籍與快取資料存取層（對應規格書第 6 節 Repository Actions）。
/// - 永遠從空白書庫開始，不預填任何範例書。
/// - 讀取時若發現殘留電子書字樣，僅自動清理書名與系列名，不動其他欄位與封面。
/// - 每次異動同步輸出 `widget_snapshot.json` 供 WidgetKit 零延遲讀取。
public final class BookRepository: @unchecked Sendable {
    public let container: AppGroupContainer
    private let db: SQLiteDatabase

    public init(container: AppGroupContainer = AppGroupContainer()) throws {
        self.container = container
        self.db = try SQLiteDatabase(path: container.databaseURL.path)
    }

    // MARK: - Books CRUD

    public func listBooks() throws -> [Book] {
        let rawBooks: [Book] = try db.read { conn in
            try conn.query("""
            SELECT id, title, series, volume, author, publisher, edition, isbn, kind,
                   cover_path, cover_url, description, description_source, price, price_note,
                   notes, created_at, updated_at
            FROM books;
            """) { row in
                Book(
                    id: UUID(uuidString: row.text(0)) ?? UUID(),
                    title: row.text(1),
                    series: row.text(2),
                    volume: row.text(3),
                    author: row.text(4),
                    publisher: row.text(5),
                    edition: row.optionalText(6),
                    isbn: row.text(7),
                    kind: BookKind(rawValue: row.text(8)) ?? .unknown,
                    coverPath: row.optionalText(9),
                    coverURL: row.optionalText(10),
                    description: row.optionalText(11),
                    descriptionSource: row.optionalText(12),
                    price: row.optionalInt(13),
                    priceNote: row.optionalText(14),
                    notes: row.optionalText(15),
                    createdAt: Date(timeIntervalSince1970: row.double(16)),
                    updatedAt: Date(timeIntervalSince1970: row.double(17)),
                    allowEmptySeries: true
                )
            }
        }

        // 規格 4.2：若已入庫資料殘留電子書字樣，僅自動清理書名與系列名，不動封面與其他欄位
        try sanitizeStoredEbookMarkersIfNeeded()

        return VolumeSorter.sort(rawBooks)
    }

    private func sanitizeStoredEbookMarkersIfNeeded() throws {
        let rowsToFix: [(id: String, title: String, series: String)] = try db.read { conn in
            try conn.query("SELECT id, title, series FROM books;") { row in
                (row.text(0), row.text(1), row.text(2))
            }.filter { EbookCleaner.containsEbookMarker($0.title) || EbookCleaner.containsEbookMarker($0.series) }
        }
        guard !rowsToFix.isEmpty else { return }
        try db.withTransaction { conn in
            for item in rowsToFix {
                try conn.run(
                    "UPDATE books SET title = ?, series = ? WHERE id = ?;",
                    bindings: [
                        .text(EbookCleaner.clean(item.title)),
                        .text(EbookCleaner.clean(item.series)),
                        .text(item.id)
                    ]
                )
            }
        }
    }

    @discardableResult
    public func addBook(_ book: Book) throws -> Book {
        var toInsert = book
        toInsert.title = EbookCleaner.clean(toInsert.title)
        toInsert.series = EbookCleaner.clean(toInsert.series.isEmpty ? toInsert.title : toInsert.series)
        toInsert.updatedAt = Date()

        try db.withTransaction { conn in
            try insertOrReplace(toInsert, on: conn)
        }
        try syncWidgetSnapshot()
        return toInsert
    }

    @discardableResult
    public func addBooksBatch(_ books: [Book]) throws -> [Book] {
        guard !books.isEmpty else { return [] }
        let now = Date()
        let cleaned = books.map { item -> Book in
            var copy = item
            copy.title = EbookCleaner.clean(copy.title)
            copy.series = EbookCleaner.clean(copy.series.isEmpty ? copy.title : copy.series)
            copy.updatedAt = now
            return copy
        }
        try db.withTransaction { conn in
            for book in cleaned {
                try insertOrReplace(book, on: conn)
            }
        }
        try syncWidgetSnapshot()
        return cleaned
    }

    @discardableResult
    public func updateBook(_ book: Book) throws -> Book {
        var updated = book
        updated.title = EbookCleaner.clean(updated.title)
        updated.series = EbookCleaner.clean(updated.series.isEmpty ? updated.title : updated.series)
        updated.updatedAt = Date()

        try db.withTransaction { conn in
            try insertOrReplace(updated, on: conn)
        }
        try syncWidgetSnapshot()
        return updated
    }

    public func deleteBook(id: UUID) throws {
        let existingCover: String? = try db.read { conn in
            try conn.query("SELECT cover_path FROM books WHERE id = ?;", bindings: [.text(id.uuidString)]) { row in
                row.optionalText(0)
            }.first ?? nil
        }

        try db.withTransaction { conn in
            try conn.run("DELETE FROM books WHERE id = ?;", bindings: [.text(id.uuidString)])
        }

        if let existingCover, !existingCover.isEmpty {
            let isUsedByToBuy: Bool = (try? db.read { conn in
                try conn.query("SELECT id FROM to_buy_items WHERE cover_path = ? LIMIT 1;", bindings: [.text(existingCover)]) { $0.text(0) }
            }.isEmpty == false) ?? false
            if !isUsedByToBuy {
                let url = container.coverFileURL(named: existingCover)
                try? FileManager.default.removeItem(at: url)
            }
        }
        try syncWidgetSnapshot()
    }

    // MARK: - Batch Operations (Edit / Delete with partial-failure reporting)

    /// 批量更新多本書籍：只套用有修改／清除的欄位；每本獨立回報成功或失敗，絕不假裝成功。
    @discardableResult
    public func batchUpdateBooks(ids: Set<UUID>, patch: BatchEditPatch) -> BatchOperationResult {
        guard !ids.isEmpty, patch.hasAnyChange else {
            return BatchOperationResult(succeededIDs: [], failures: [])
        }

        let currentBooks: [Book]
        do {
            currentBooks = try listBooks()
        } catch {
            let failures = ids.map {
                BatchOperationFailure(id: $0, bookTitle: "未知書籍", reason: "讀取書庫失敗：\(error.localizedDescription)")
            }
            return BatchOperationResult(succeededIDs: [], failures: failures)
        }

        let booksByID = Dictionary(uniqueKeysWithValues: currentBooks.map { ($0.id, $0) })
        let orderedTargets = VolumeSorter.sort(ids.compactMap { booksByID[$0] })
        let missingIDs = ids.filter { booksByID[$0] == nil }

        var succeeded: [UUID] = []
        var failures: [BatchOperationFailure] = missingIDs.map {
            BatchOperationFailure(id: $0, bookTitle: "找不到書籍", reason: "書庫中已不存在此筆資料")
        }

        let now = Date()
        for book in orderedTargets {
            let updated = patch.apply(to: book, now: now)
            do {
                try db.withTransaction { conn in
                    try insertOrReplace(updated, on: conn)
                }
                succeeded.append(book.id)
            } catch {
                failures.append(
                    BatchOperationFailure(
                        id: book.id,
                        bookTitle: book.displayTitleWithVolume,
                        reason: error.localizedDescription
                    )
                )
            }
        }

        if !succeeded.isEmpty {
            try? syncWidgetSnapshot()
        }
        return BatchOperationResult(succeededIDs: succeeded, failures: failures)
    }

    /// 批量刪除多本書籍（含移除本地封面快取並同步小工具）；明確回報成功與失敗明細。
    @discardableResult
    public func batchDeleteBooks(ids: Set<UUID>) -> BatchOperationResult {
        guard !ids.isEmpty else {
            return BatchOperationResult(succeededIDs: [], failures: [])
        }

        let currentBooks: [Book]
        do {
            currentBooks = try listBooks()
        } catch {
            let failures = ids.map {
                BatchOperationFailure(id: $0, bookTitle: "未知書籍", reason: "讀取書庫失敗：\(error.localizedDescription)")
            }
            return BatchOperationResult(succeededIDs: [], failures: failures)
        }

        let booksByID = Dictionary(uniqueKeysWithValues: currentBooks.map { ($0.id, $0) })
        let orderedTargets = VolumeSorter.sort(ids.compactMap { booksByID[$0] })
        let missingIDs = ids.filter { booksByID[$0] == nil }

        var succeeded: [UUID] = []
        var failures: [BatchOperationFailure] = missingIDs.map {
            BatchOperationFailure(id: $0, bookTitle: "找不到書籍", reason: "書庫中已不存在此筆資料")
        }

        for book in orderedTargets {
            do {
                try db.withTransaction { conn in
                    try conn.run("DELETE FROM books WHERE id = ?;", bindings: [.text(book.id.uuidString)])
                }
                if let coverPath = book.coverPath, !coverPath.isEmpty {
                    let isUsedByToBuy: Bool = (try? db.read { conn in
                        try conn.query("SELECT id FROM to_buy_items WHERE cover_path = ? LIMIT 1;", bindings: [.text(coverPath)]) { $0.text(0) }
                    }.isEmpty == false) ?? false
                    if !isUsedByToBuy {
                        let url = container.coverFileURL(named: coverPath)
                        try? FileManager.default.removeItem(at: url)
                    }
                }
                succeeded.append(book.id)
            } catch {
                failures.append(
                    BatchOperationFailure(
                        id: book.id,
                        bookTitle: book.displayTitleWithVolume,
                        reason: error.localizedDescription
                    )
                )
            }
        }

        if !succeeded.isEmpty {
            try? syncWidgetSnapshot()
        }
        return BatchOperationResult(succeededIDs: succeeded, failures: failures)
    }

    private func insertOrReplace(_ book: Book, on conn: SQLiteConnection) throws {
        try conn.run("""
        INSERT OR REPLACE INTO books (
            id, title, series, volume, author, publisher, edition, isbn, kind,
            cover_path, cover_url, description, description_source, price, price_note,
            notes, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, bindings: [
            .text(book.id.uuidString),
            .text(book.title),
            .text(book.series),
            .text(book.volume),
            .text(book.author),
            .text(book.publisher),
            .optionalText(book.edition),
            .text(book.isbn),
            .text(book.kind.rawValue),
            .optionalText(book.coverPath),
            .optionalText(book.coverURL),
            .optionalText(book.description),
            .optionalText(book.descriptionSource),
            .optionalInt(book.price),
            .optionalText(book.priceNote),
            .optionalText(book.notes),
            .double(book.createdAt.timeIntervalSince1970),
            .double(book.updatedAt.timeIntervalSince1970)
        ])
    }

    // MARK: - To-Buy Wishlist CRUD & Check-to-Bookshelf Move

    public func listToBuyItems() throws -> [Book] {
        let items: [Book] = try db.read { conn in
            try conn.query("""
            SELECT id, title, series, volume, author, publisher, edition, isbn, kind,
                   cover_path, cover_url, description, description_source, price, price_note,
                   notes, created_at, updated_at
            FROM to_buy_items;
            """) { row in
                Book(
                    id: UUID(uuidString: row.text(0)) ?? UUID(),
                    title: row.text(1),
                    series: row.text(2),
                    volume: row.text(3),
                    author: row.text(4),
                    publisher: row.text(5),
                    edition: row.optionalText(6),
                    isbn: row.text(7),
                    kind: BookKind(rawValue: row.text(8)) ?? .unknown,
                    coverPath: row.optionalText(9),
                    coverURL: row.optionalText(10),
                    description: row.optionalText(11),
                    descriptionSource: row.optionalText(12),
                    price: row.optionalInt(13),
                    priceNote: row.optionalText(14),
                    notes: row.optionalText(15),
                    createdAt: Date(timeIntervalSince1970: row.double(16)),
                    updatedAt: Date(timeIntervalSince1970: row.double(17)),
                    allowEmptySeries: true
                )
            }
        }
        return VolumeSorter.sort(items)
    }

    @discardableResult
    public func addToBuyItem(_ book: Book) throws -> Book {
        var toInsert = book
        toInsert.title = EbookCleaner.clean(toInsert.title)
        toInsert.series = EbookCleaner.clean(toInsert.series.isEmpty ? toInsert.title : toInsert.series)
        toInsert.updatedAt = Date()

        try db.withTransaction { conn in
            try insertOrReplaceToBuy(toInsert, on: conn)
        }
        return toInsert
    }

    @discardableResult
    public func addToBuyItemsBatch(_ books: [Book]) throws -> [Book] {
        guard !books.isEmpty else { return [] }
        let now = Date()
        let cleaned = books.map { item -> Book in
            var copy = item
            copy.title = EbookCleaner.clean(copy.title)
            copy.series = EbookCleaner.clean(copy.series.isEmpty ? copy.title : copy.series)
            copy.updatedAt = now
            return copy
        }
        try db.withTransaction { conn in
            for book in cleaned {
                try insertOrReplaceToBuy(book, on: conn)
            }
        }
        return cleaned
    }

    @discardableResult
    public func updateToBuyItem(_ book: Book) throws -> Book {
        var updated = book
        updated.title = EbookCleaner.clean(updated.title)
        updated.series = EbookCleaner.clean(updated.series.isEmpty ? updated.title : updated.series)
        updated.updatedAt = Date()

        try db.withTransaction { conn in
            try insertOrReplaceToBuy(updated, on: conn)
        }
        return updated
    }

    public func deleteToBuyItem(id: UUID, removeCoverFile: Bool = true) throws {
        let existingCover: String? = try db.read { conn in
            try conn.query("SELECT cover_path FROM to_buy_items WHERE id = ?;", bindings: [.text(id.uuidString)]) { row in
                row.optionalText(0)
            }.first ?? nil
        }

        try db.withTransaction { conn in
            try conn.run("DELETE FROM to_buy_items WHERE id = ?;", bindings: [.text(id.uuidString)])
        }

        if removeCoverFile, let existingCover, !existingCover.isEmpty {
            let isUsedByBooks: Bool = (try? db.read { conn in
                try conn.query("SELECT id FROM books WHERE cover_path = ? LIMIT 1;", bindings: [.text(existingCover)]) { $0.text(0) }
            }.isEmpty == false) ?? false
            if !isUsedByBooks {
                let url = container.coverFileURL(named: existingCover)
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    /// 將待買清單書籍以原子交易移入「我的書架」（保留本地封面檔並同步小工具）。
    @discardableResult
    public func moveToBuyItemToBookshelf(id: UUID) throws -> Book? {
        let moved: Book? = try db.withTransaction { conn in
            let matches: [Book] = try conn.query("""
            SELECT id, title, series, volume, author, publisher, edition, isbn, kind,
                   cover_path, cover_url, description, description_source, price, price_note,
                   notes, created_at, updated_at
            FROM to_buy_items
            WHERE id = ?
            LIMIT 1;
            """, bindings: [.text(id.uuidString)]) { row in
                Book(
                    id: UUID(uuidString: row.text(0)) ?? UUID(),
                    title: row.text(1),
                    series: row.text(2),
                    volume: row.text(3),
                    author: row.text(4),
                    publisher: row.text(5),
                    edition: row.optionalText(6),
                    isbn: row.text(7),
                    kind: BookKind(rawValue: row.text(8)) ?? .unknown,
                    coverPath: row.optionalText(9),
                    coverURL: row.optionalText(10),
                    description: row.optionalText(11),
                    descriptionSource: row.optionalText(12),
                    price: row.optionalInt(13),
                    priceNote: row.optionalText(14),
                    notes: row.optionalText(15),
                    createdAt: Date(timeIntervalSince1970: row.double(16)),
                    updatedAt: Date(),
                    allowEmptySeries: true
                )
            }
            guard var target = matches.first else { return nil }
            target.title = EbookCleaner.clean(target.title)
            target.series = EbookCleaner.clean(target.series.isEmpty ? target.title : target.series)
            target.createdAt = Date()
            target.updatedAt = Date()
            try insertOrReplace(target, on: conn)
            try conn.run("DELETE FROM to_buy_items WHERE id = ?;", bindings: [.text(id.uuidString)])
            return target
        }

        if moved != nil {
            try syncWidgetSnapshot()
        }
        return moved
    }

    /// 復原剛剛「勾選移入書架」的動作：從書架安全退回待買清單，保留封面檔。
    public func undoMoveToBuyItemToBookshelf(book: Book) throws {
        var restored = book
        restored.updatedAt = Date()
        try db.withTransaction { conn in
            try conn.run("DELETE FROM books WHERE id = ?;", bindings: [.text(book.id.uuidString)])
            try insertOrReplaceToBuy(restored, on: conn)
        }
        try syncWidgetSnapshot()
    }

    private func insertOrReplaceToBuy(_ book: Book, on conn: SQLiteConnection) throws {
        try conn.run("""
        INSERT OR REPLACE INTO to_buy_items (
            id, title, series, volume, author, publisher, edition, isbn, kind,
            cover_path, cover_url, description, description_source, price, price_note,
            notes, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, bindings: [
            .text(book.id.uuidString),
            .text(book.title),
            .text(book.series),
            .text(book.volume),
            .text(book.author),
            .text(book.publisher),
            .optionalText(book.edition),
            .text(book.isbn),
            .text(book.kind.rawValue),
            .optionalText(book.coverPath),
            .optionalText(book.coverURL),
            .optionalText(book.description),
            .optionalText(book.descriptionSource),
            .optionalInt(book.price),
            .optionalText(book.priceNote),
            .optionalText(book.notes),
            .double(book.createdAt.timeIntervalSince1970),
            .double(book.updatedAt.timeIntervalSince1970)
        ])
    }

    internal func applyRestoredRecords(books: [Book], toBuyItems: [Book], mode: BackupRestoreMode) throws {
        try db.withTransaction { conn in
            if mode == .replace {
                try conn.run("DELETE FROM books;")
                try conn.run("DELETE FROM to_buy_items;")
            }
            for book in books {
                try insertOrReplace(book, on: conn)
            }
            for item in toBuyItems {
                try insertOrReplaceToBuy(item, on: conn)
            }
        }
        try syncWidgetSnapshot()
    }

    // MARK: - Cover Local Cache (uploadCover / removeCover)

    public func saveCoverData(_ data: Data, for bookID: UUID) throws -> String {
        let filename = "\(bookID.uuidString).jpg"
        let fileURL = container.coverFileURL(named: filename)
        try data.write(to: fileURL, options: .atomic)
        return filename
    }

    public func loadCoverData(filename: String?) -> Data? {
        guard let filename, !filename.isEmpty else { return nil }
        let fileURL = container.coverFileURL(named: filename)
        return try? Data(contentsOf: fileURL)
    }

    public func removeCoverFile(filename: String?) {
        guard let filename, !filename.isEmpty else { return }
        let fileURL = container.coverFileURL(named: filename)
        try? FileManager.default.removeItem(at: fileURL)
    }

    public func uploadCover(_ data: Data, for bookID: UUID) throws -> Book? {
        let books = try listBooks()
        guard var target = books.first(where: { $0.id == bookID }) else { return nil }
        let filename = try saveCoverData(data, for: bookID)
        target.coverPath = filename
        return try updateBook(target)
    }

    public func removeCover(for bookID: UUID) throws -> Book? {
        let books = try listBooks()
        guard var target = books.first(where: { $0.id == bookID }) else { return nil }
        removeCoverFile(filename: target.coverPath)
        target.coverPath = nil
        target.coverURL = nil
        return try updateBook(target)
    }

    // MARK: - Series Latest Cache

    public func listSeriesLatest() throws -> [SeriesLatest] {
        try db.read { conn in
            try conn.query("SELECT series, kind, latest_volume, source, checked_at FROM series_latest;") { row in
                SeriesLatest(
                    series: row.text(0),
                    kind: BookKind(rawValue: row.text(1)) ?? .unknown,
                    latestVolume: row.int(2),
                    source: row.text(3),
                    checkedAt: Date(timeIntervalSince1970: row.double(4))
                )
            }
        }
    }

    /// 規格 3.2：查不到的系列不可寫入，僅在 `latestVolume > 0` 且有查證來源時寫入。
    public func upsertSeriesLatest(_ item: SeriesLatest) throws {
        guard item.latestVolume > 0, !item.series.isEmpty else { return }
        try db.withTransaction { conn in
            try conn.run("""
            INSERT OR REPLACE INTO series_latest (series, kind, latest_volume, source, checked_at)
            VALUES (?, ?, ?, ?, ?);
            """, bindings: [
                .text(item.series),
                .text(item.kind.rawValue),
                .int(item.latestVolume),
                .text(item.source),
                .double(item.checkedAt.timeIntervalSince1970)
            ])
        }
    }

    // MARK: - Discover Items

    public func listDiscoverItems() throws -> [DiscoverItem] {
        try db.read { conn in
            try conn.query("""
            SELECT id, title, series, author, publisher, kind, latest_volume, volume_label,
                   price, cover_url, source, description, isbn, data_date
            FROM discover_items;
            """) { row in
                DiscoverItem(
                    id: row.text(0),
                    title: row.text(1),
                    series: row.text(2),
                    author: row.text(3),
                    publisher: row.text(4),
                    kind: BookKind(rawValue: row.text(5)) ?? .unknown,
                    latestVolume: row.optionalInt(6),
                    volumeLabel: row.optionalText(7),
                    price: row.optionalInt(8),
                    coverURL: row.optionalText(9),
                    source: row.text(10),
                    description: row.optionalText(11),
                    isbn: row.optionalText(12),
                    dataDate: row.text(13)
                )
            }
        }
    }

    public func replaceDiscoverItems(_ items: [DiscoverItem], refreshedAt: Date = Date()) throws {
        try db.withTransaction { conn in
            try conn.run("DELETE FROM discover_items;")
            for item in items {
                try conn.run("""
                INSERT OR REPLACE INTO discover_items (
                    id, title, series, author, publisher, kind, latest_volume, volume_label,
                    price, cover_url, source, description, isbn, data_date
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                """, bindings: [
                    .text(item.id),
                    .text(item.title),
                    .text(item.series),
                    .text(item.author),
                    .text(item.publisher),
                    .text(item.kind.rawValue),
                    .optionalInt(item.latestVolume),
                    .optionalText(item.volumeLabel),
                    .optionalInt(item.price),
                    .optionalText(item.coverURL),
                    .text(item.source),
                    .optionalText(item.description),
                    .optionalText(item.isbn),
                    .text(item.dataDate)
                ])
            }
            try conn.run(
                "INSERT OR REPLACE INTO app_meta (key, value) VALUES (?, ?);",
                bindings: [.text("discover_last_refreshed"), .text(String(refreshedAt.timeIntervalSince1970))]
            )
        }
    }

    public func lastDiscoverRefreshDate() throws -> Date? {
        try db.read { conn in
            let rows = try conn.query(
                "SELECT value FROM app_meta WHERE key = ?;",
                bindings: [.text("discover_last_refreshed")]
            ) { $0.text(0) }
            guard let raw = rows.first, let ts = Double(raw) else { return nil }
            return Date(timeIntervalSince1970: ts)
        }
    }

    // MARK: - Widget Snapshot Sync

    public func syncWidgetSnapshot() throws {
        let allBooks: [Book] = try db.read { conn in
            try conn.query("""
            SELECT id, title, series, volume, author, publisher, edition, isbn, kind,
                   cover_path, cover_url, description, description_source, price, price_note,
                   notes, created_at, updated_at
            FROM books
            ORDER BY created_at DESC;
            """) { row in
                Book(
                    id: UUID(uuidString: row.text(0)) ?? UUID(),
                    title: row.text(1),
                    series: row.text(2),
                    volume: row.text(3),
                    author: row.text(4),
                    publisher: row.text(5),
                    edition: row.optionalText(6),
                    isbn: row.text(7),
                    kind: BookKind(rawValue: row.text(8)) ?? .unknown,
                    coverPath: row.optionalText(9),
                    coverURL: row.optionalText(10),
                    description: row.optionalText(11),
                    descriptionSource: row.optionalText(12),
                    price: row.optionalInt(13),
                    priceNote: row.optionalText(14),
                    notes: row.optionalText(15),
                    createdAt: Date(timeIntervalSince1970: row.double(16)),
                    updatedAt: Date(timeIntervalSince1970: row.double(17)),
                    allowEmptySeries: true
                )
            }
        }

        let recent3 = Array(allBooks.prefix(3)).map { book in
            WidgetShelfSnapshot.RecentBookCover(
                id: book.id.uuidString,
                title: book.title,
                volume: book.volume,
                coverFilename: book.coverPath
            )
        }
        let snapshot = WidgetShelfSnapshot(totalCount: allBooks.count, recentBooks: recent3, updatedAt: Date())
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: container.widgetSnapshotURL, options: .atomic)
    }

    public static func loadWidgetSnapshot(container: AppGroupContainer = AppGroupContainer()) -> WidgetShelfSnapshot {
        guard let data = try? Data(contentsOf: container.widgetSnapshotURL),
              let snapshot = try? JSONDecoder().decode(WidgetShelfSnapshot.self, from: data) else {
            return .empty
        }
        return snapshot
    }
}
