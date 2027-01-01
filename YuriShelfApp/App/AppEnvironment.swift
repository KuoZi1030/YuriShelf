import Foundation
import SwiftUI
import WidgetKit
import YuriShelfCore

/// 全域 App 狀態與服務容器：統一管理書庫、最新集數、市面百合作品、顯示偏好與背景補齊。
@MainActor
final class AppEnvironment: ObservableObject {
    enum MainTab: String, CaseIterable {
        case bookshelf = "書架"
        case toBuy = "待買清單"
        case purchaseCheck = "購買檢查"
    }

    enum ShelfGroupingMode: String {
        case all = "all"
        case series = "series"
    }

    enum ShelfLayoutMode: String {
        case list = "list"
        case coverWall = "coverWall"
    }

    struct BookshelfDisplayOptions: Equatable, Codable {
        var showKindTag: Bool = true
        var showAuthor: Bool = true
        var showPublisher: Bool = true
        var showEdition: Bool = true
        var showEditionBadge: Bool = true
        var showISBN: Bool = false
        var showPrice: Bool = false
        var coverWallColumns: Int = 3

        init(
            showKindTag: Bool = true,
            showAuthor: Bool = true,
            showPublisher: Bool = true,
            showEdition: Bool = true,
            showEditionBadge: Bool = true,
            showISBN: Bool = false,
            showPrice: Bool = false,
            coverWallColumns: Int = 3
        ) {
            self.showKindTag = showKindTag
            self.showAuthor = showAuthor
            self.showPublisher = showPublisher
            self.showEdition = showEdition
            self.showEditionBadge = showEditionBadge
            self.showISBN = showISBN
            self.showPrice = showPrice
            self.coverWallColumns = min(max(coverWallColumns, 2), 4)
        }

        enum CodingKeys: String, CodingKey {
            case showKindTag, showAuthor, showPublisher, showEdition, showEditionBadge, showISBN, showPrice, coverWallColumns
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            showKindTag = try c.decodeIfPresent(Bool.self, forKey: .showKindTag) ?? true
            showAuthor = try c.decodeIfPresent(Bool.self, forKey: .showAuthor) ?? true
            showPublisher = try c.decodeIfPresent(Bool.self, forKey: .showPublisher) ?? true
            showEdition = try c.decodeIfPresent(Bool.self, forKey: .showEdition) ?? true
            showEditionBadge = try c.decodeIfPresent(Bool.self, forKey: .showEditionBadge) ?? true
            showISBN = try c.decodeIfPresent(Bool.self, forKey: .showISBN) ?? false
            showPrice = try c.decodeIfPresent(Bool.self, forKey: .showPrice) ?? false
            let cols = try c.decodeIfPresent(Int.self, forKey: .coverWallColumns) ?? 3
            coverWallColumns = min(max(cols, 2), 4)
        }

        var isCustomized: Bool {
            self != BookshelfDisplayOptions()
        }
    }

    struct BatchFeedback: Identifiable, Equatable {
        enum Kind: Equatable {
            case success
            case partial
            case error
        }

        let id = UUID()
        let kind: Kind
        let title: String
        let detail: String?
    }

    let container: AppGroupContainer
    let repository: BookRepository
    let lookupService: TaiwanBookLookupService

    @Published var selectedTab: MainTab = .bookshelf {
        didSet {
            if selectedTab != .bookshelf && isBatchManaging {
                exitBatchMode()
            }
        }
    }
    @Published var books: [Book] = []
    @Published var toBuyItems: [Book] = []
    @Published var seriesLatest: [SeriesLatest] = []
    @Published var discoverItems: [DiscoverItem] = []
    @Published var lastMovedToBookshelf: Book?
    private var lastMovedToastToken: UUID?
    @Published var lastDeletedBook: Book?
    private var lastDeletedCoverData: Data?
    private var lastDeletedToastToken: UUID?

    // 系統設定（外觀、強調色、手勢、觸覺、掃碼音效、啟動預設分頁）
    @Published var appearanceMode: YuriAppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "yuri.appearanceMode") }
    }
    @Published var accentTheme: YuriAccentTheme {
        didSet {
            YuriTheme.activeAccentTheme = accentTheme
            UserDefaults.standard.set(accentTheme.rawValue, forKey: "yuri.accentTheme")
        }
    }
    @Published var isSwipeDeleteEnabled: Bool {
        didSet { UserDefaults.standard.set(isSwipeDeleteEnabled, forKey: "yuri.swipeDeleteEnabled") }
    }
    @Published var isHapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(isHapticsEnabled, forKey: "yuri.hapticsEnabled") }
    }
    @Published var isScanSoundEnabled: Bool {
        didSet { UserDefaults.standard.set(isScanSoundEnabled, forKey: "yuri.scanSoundEnabled") }
    }
    @Published var defaultLaunchTab: MainTab {
        didSet { UserDefaults.standard.set(defaultLaunchTab.rawValue, forKey: "yuri.defaultLaunchTab") }
    }

    // B3 一鍵滑回頂部訊號 ＋ B5 購買檢查最近搜尋紀錄 ＋ A5 一鍵補齊封面簡介狀態
    @Published var scrollToTopToken = UUID()
    @Published var recentPurchaseQueries: [String] {
        didSet { UserDefaults.standard.set(recentPurchaseQueries, forKey: "yuri.recentPurchaseQueries") }
    }
    @Published var isEnrichingMissingMetadata = false
    @Published var enrichProgressText: String?

    // 批量管理模式狀態
    @Published var isBatchManaging = false
    @Published var selectedBookIDs: Set<UUID> = []
    @Published var batchFeedback: BatchFeedback?

    // 持久化記憶使用者選擇的清單／封面牆與分組模式（下拉重新整理時保留）
    @Published var groupingMode: ShelfGroupingMode {
        didSet { UserDefaults.standard.set(groupingMode.rawValue, forKey: "yuri.groupingMode") }
    }
    @Published var layoutMode: ShelfLayoutMode {
        didSet { UserDefaults.standard.set(layoutMode.rawValue, forKey: "yuri.layoutMode") }
    }
    @Published var bookshelfDisplayOptions: BookshelfDisplayOptions {
        didSet {
            if let data = try? JSONEncoder().encode(bookshelfDisplayOptions) {
                UserDefaults.standard.set(data, forKey: "yuri.bookshelfDisplayOptions")
            }
        }
    }
    @Published var collapsedSeriesKeys: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(collapsedSeriesKeys).sorted(), forKey: "yuri.collapsedSeriesKeys")
        }
    }

    // 搜尋與篩選狀態（重新整理時保留）；變更時即時刷新快取（P1）
    @Published var filterCriteria = LibraryFilterCriteria() {
        didSet {
            if filterCriteria != oldValue {
                recomputeFilteredCaches()
            }
        }
    }
    @Published var isSearchExpanded = false

    // P1：快取衍生資料（只在書庫或篩選條件變更時重算，避免每次畫面微動重跑排序與分組）
    @Published private(set) var filterOptions: LibraryFilterOptions = LibraryFilterEngine.buildOptions(from: [])
    @Published private(set) var filteredBooks: [Book] = []
    @Published private(set) var groupedFilteredBooks: [SeriesGroup] = []
    @Published private(set) var priceSummary: PriceSummary = PriceSummaryCalculator.calculate(from: [])

    // 缺集書籍補充資訊快取（key: "series|kind|vol"）
    @Published var missingDetailsCache: [String: BookLookupResult] = [:]

    @Published var isRefreshing = false
    @Published var isRefreshingDiscover = false
    @Published var isCheckingLatestVolumes = false
    @Published var statusToast: String?

    init() {
        let container = AppGroupContainer()
        self.container = container
        self.repository = (try? BookRepository(container: container)) ?? {
            let fallback = AppGroupContainer(customRootURL: FileManager.default.temporaryDirectory.appendingPathComponent("YuriShelfFallback", isDirectory: true))
            return try! BookRepository(container: fallback)
        }()
        self.lookupService = TaiwanBookLookupService()

        let savedGrouping = UserDefaults.standard.string(forKey: "yuri.groupingMode") ?? ShelfGroupingMode.all.rawValue
        let savedLayout = UserDefaults.standard.string(forKey: "yuri.layoutMode") ?? ShelfLayoutMode.list.rawValue
        self.groupingMode = ShelfGroupingMode(rawValue: savedGrouping) ?? .all
        self.layoutMode = ShelfLayoutMode(rawValue: savedLayout) ?? .list
        if let rawData = UserDefaults.standard.data(forKey: "yuri.bookshelfDisplayOptions"),
           let decoded = try? JSONDecoder().decode(BookshelfDisplayOptions.self, from: rawData) {
            self.bookshelfDisplayOptions = decoded
        } else {
            self.bookshelfDisplayOptions = BookshelfDisplayOptions()
        }
        if let savedCollapsed = UserDefaults.standard.stringArray(forKey: "yuri.collapsedSeriesKeys") {
            self.collapsedSeriesKeys = Set(savedCollapsed)
        } else {
            self.collapsedSeriesKeys = []
        }

        let savedAppearance = UserDefaults.standard.string(forKey: "yuri.appearanceMode") ?? YuriAppearanceMode.dark.rawValue
        self.appearanceMode = YuriAppearanceMode(rawValue: savedAppearance) ?? .dark

        let savedAccent = UserDefaults.standard.string(forKey: "yuri.accentTheme") ?? YuriAccentTheme.rose.rawValue
        let resolvedAccent = YuriAccentTheme(rawValue: savedAccent) ?? .rose
        YuriTheme.activeAccentTheme = resolvedAccent
        self.accentTheme = resolvedAccent

        if UserDefaults.standard.object(forKey: "yuri.swipeDeleteEnabled") == nil {
            self.isSwipeDeleteEnabled = true
        } else {
            self.isSwipeDeleteEnabled = UserDefaults.standard.bool(forKey: "yuri.swipeDeleteEnabled")
        }

        if UserDefaults.standard.object(forKey: "yuri.hapticsEnabled") == nil {
            self.isHapticsEnabled = true
        } else {
            self.isHapticsEnabled = UserDefaults.standard.bool(forKey: "yuri.hapticsEnabled")
        }

        self.isScanSoundEnabled = UserDefaults.standard.bool(forKey: "yuri.scanSoundEnabled")

        let savedLaunchTab = UserDefaults.standard.string(forKey: "yuri.defaultLaunchTab") ?? MainTab.bookshelf.rawValue
        let resolvedLaunchTab = MainTab(rawValue: savedLaunchTab) ?? .bookshelf
        self.defaultLaunchTab = resolvedLaunchTab
        self.selectedTab = resolvedLaunchTab

        self.recentPurchaseQueries = UserDefaults.standard.stringArray(forKey: "yuri.recentPurchaseQueries") ?? []

        reloadFromDisk()
    }

    // MARK: - Derived Properties (P1 Cached + Light Helpers)

    private func recomputeLibraryCaches() {
        let options = LibraryFilterEngine.buildOptions(from: books)
        self.filterOptions = options
        self.priceSummary = PriceSummaryCalculator.calculate(from: books)
        recomputeFilteredCaches(using: options)
    }

    private func recomputeFilteredCaches(using options: LibraryFilterOptions? = nil) {
        let resolvedOptions = options ?? filterOptions
        let filtered = LibraryFilterEngine.apply(
            filterCriteria,
            to: books,
            authorCanonicalMap: resolvedOptions.authorCanonicalMap
        )
        self.filteredBooks = filtered
        self.groupedFilteredBooks = VolumeSorter.groupBySeries(filtered)
    }

    var missingSeriesItems: [MissingSeriesItem] {
        MissingVolumeCalculator.calculate(
            books: books,
            seriesLatest: seriesLatest,
            detailsBySeriesAndVolume: missingDetailsCache
        )
    }

    var visibleDiscoverItems: [DiscoverItem] {
        let ownedKeys = Set(books.map { "\(DuplicateDetector.normalizeForMatch($0.series))|\($0.kind.rawValue)" })
        let ownedSeries = Set(books.map { DuplicateDetector.normalizeForMatch($0.series) })
        return discoverItems.filter { item in
            if NonBookFilter.isNonBook(title: item.title) || NonBookFilter.isNonBook(title: item.series) {
                return false
            }
            let norm = DuplicateDetector.normalizeForMatch(item.series)
            let key = "\(norm)|\(item.kind.rawValue)"
            return !ownedKeys.contains(key) && (item.kind.isKnown || !ownedSeries.contains(norm))
        }
    }

    var selectedBooks: [Book] {
        VolumeSorter.sort(books.filter { selectedBookIDs.contains($0.id) })
    }

    var areAllVisibleSelected: Bool {
        BatchSelectionHelper.areAllVisibleSelected(visibleBooks: filteredBooks, selection: selectedBookIDs)
    }

    // MARK: - Persistence Actions

    func reloadFromDisk() {
        books = (try? repository.listBooks()) ?? []
        toBuyItems = (try? repository.listToBuyItems()) ?? []
        seriesLatest = (try? repository.listSeriesLatest()) ?? []
        discoverItems = (try? repository.listDiscoverItems()) ?? []
        recomputeLibraryCaches()
        let validIDs = Set(books.map(\.id))
        if !selectedBookIDs.isSubset(of: validIDs) {
            selectedBookIDs.formIntersection(validIDs)
        }
    }

    func refreshAllPreservingState() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        reloadFromDisk()

        // 背景回填缺漏欄位（封面、簡介、定價、類型）
        let updated = await lookupService.backfillBooks(books, repository: repository)
        if updated > 0 {
            reloadFromDisk()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    @discardableResult
    func addBook(_ book: Book, coverImageData: Data? = nil) async -> Book {
        var toSave = book
        if let coverImageData, let filename = try? repository.saveCoverData(coverImageData, for: toSave.id) {
            toSave.coverPath = filename
        }
        let saved = (try? repository.addBook(toSave)) ?? toSave
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()

        // 若有遠端封面尚未快取至本地，背景下載快取讓 Widget 離線也能呈現
        if saved.coverPath == nil && saved.coverURL != nil {
            let cached = await lookupService.cacheCoverIfNeeded(for: saved, repository: repository)
            if cached.coverPath != nil {
                reloadFromDisk()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        return saved
    }

    func addBooksBatch(_ newBooks: [Book]) async {
        guard !newBooks.isEmpty else { return }
        let saved = (try? repository.addBooksBatch(newBooks)) ?? []
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()

        for book in saved where book.coverPath == nil && book.coverURL != nil {
            _ = await lookupService.cacheCoverIfNeeded(for: book, repository: repository)
        }
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func updateBook(_ book: Book, newCoverData: Data? = nil, removeCover: Bool = false) async {
        var toUpdate = book
        if removeCover {
            if let oldPath = toUpdate.coverPath, !oldPath.isEmpty {
                CoverImageCache.shared.removeImages(forLocalCoverPath: oldPath)
            }
            repository.removeCoverFile(filename: toUpdate.coverPath)
            toUpdate.coverPath = nil
            toUpdate.coverURL = nil
        } else if let newCoverData, let filename = try? repository.saveCoverData(newCoverData, for: toUpdate.id) {
            CoverImageCache.shared.removeImages(forLocalCoverPath: filename)
            toUpdate.coverPath = filename
        }
        _ = try? repository.updateBook(toUpdate)
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func deleteBook(_ book: Book) {
        if let oldPath = book.coverPath, !oldPath.isEmpty {
            CoverImageCache.shared.removeImages(forLocalCoverPath: oldPath)
        }
        try? repository.deleteBook(id: book.id)
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 書架清單左滑快速移除（保留封面位元組於記憶體 4 秒，讓使用者誤觸可一鍵復原）。
    func quickDeleteBookWithUndo(_ book: Book) {
        let backupCoverBytes = repository.loadCoverData(filename: book.coverPath)
        deleteBook(book)

        let token = UUID()
        lastDeletedToastToken = token
        lastDeletedCoverData = backupCoverBytes
        lastDeletedBook = book

        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if lastDeletedToastToken == token {
                lastDeletedBook = nil
                lastDeletedCoverData = nil
            }
        }
    }

    func undoQuickDeleteBook() {
        guard var book = lastDeletedBook else { return }
        let coverBytes = lastDeletedCoverData
        lastDeletedToastToken = nil
        lastDeletedBook = nil
        lastDeletedCoverData = nil

        if let coverBytes, !coverBytes.isEmpty {
            if let restoredFilename = try? repository.saveCoverData(coverBytes, for: book.id) {
                book.coverPath = restoredFilename
                CoverImageCache.shared.removeImages(forLocalCoverPath: restoredFilename)
            }
        }
        _ = try? repository.addBook(book)
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Scroll-to-Top & Purchase Search History (B3 / B5)

    func requestScrollToTop() {
        scrollToTopToken = UUID()
    }

    func recordPurchaseQuery(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // 純 13 碼 ISBN 掃碼紀錄不佔用文字搜尋歷史，保持膠囊清單乾淨易讀
        if ISBNUtility.isValidISBN13(ISBNUtility.digitsOnly(trimmed)) { return }
        var updated = recentPurchaseQueries.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        updated.insert(trimmed, at: 0)
        if updated.count > 8 {
            updated = Array(updated.prefix(8))
        }
        recentPurchaseQueries = updated
    }

    func removePurchaseQuery(_ query: String) {
        recentPurchaseQueries.removeAll { $0 == query }
    }

    func clearPurchaseQueries() {
        recentPurchaseQueries.removeAll()
    }

    // MARK: - Cover Cache Management & One-Tap Metadata Enrichment (A5)

    func localCoverDiskBytes() -> Int {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: container.coversDirectoryURL,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else { return 0 }
        return files.reduce(0) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + size
        }
    }

    func totalCoverCacheBytes() -> Int {
        localCoverDiskBytes() + CoverImageCache.shared.remoteDiskCacheBytes()
    }

    func clearRemoteCoverCache() {
        CoverImageCache.shared.clearRemoteCache()
    }

    func enrichMissingCoversAndSynopses() async -> (updated: Int, checked: Int) {
        guard !isEnrichingMissingMetadata else { return (0, 0) }
        isEnrichingMissingMetadata = true
        defer {
            isEnrichingMissingMetadata = false
            enrichProgressText = nil
        }

        let targets = books.filter { book in
            let missingCover = (book.coverPath == nil || book.coverPath?.isEmpty == true)
                && (book.coverURL == nil || book.coverURL?.isEmpty == true)
            let missingDesc = (book.description == nil || book.description?.isEmpty == true)
            return missingCover || missingDesc
        }

        guard !targets.isEmpty else {
            return (0, 0)
        }

        var updatedCount = 0
        for (idx, book) in targets.enumerated() {
            enrichProgressText = "正在檢查 \(idx + 1)/\(targets.count)：\(book.displayTitleWithVolume)"
            let lookup: BookLookupResult?
            if ISBNUtility.isValidISBN13(book.isbn) {
                let res = await lookupService.lookupIsbn(book.isbn)
                lookup = res.found ? res : nil
            } else {
                lookup = await lookupService.fetchBookDetail(
                    title: book.title,
                    volume: book.volume.isEmpty ? nil : book.volume,
                    isbn: book.isbn.isEmpty ? nil : book.isbn,
                    kind: book.kind
                )
            }

            guard let found = lookup else { continue }
            var modified = book
            var didChange = false

            if (modified.coverPath == nil || modified.coverPath?.isEmpty == true),
               (modified.coverURL == nil || modified.coverURL?.isEmpty == true),
               let coverURL = found.coverURL, !coverURL.isEmpty {
                modified.coverURL = coverURL
                didChange = true
            }
            if (modified.description == nil || modified.description?.isEmpty == true),
               let desc = found.description, !desc.isEmpty {
                modified.description = desc
                modified.descriptionSource = found.descriptionSource ?? found.source
                didChange = true
            }
            if modified.price == nil, let price = found.price {
                modified.price = price
                didChange = true
            }

            if didChange {
                _ = try? repository.updateBook(modified)
                if modified.coverPath == nil && modified.coverURL != nil {
                    _ = await lookupService.cacheCoverIfNeeded(for: modified, repository: repository)
                }
                updatedCount += 1
            }
        }

        if updatedCount > 0 {
            reloadFromDisk()
            WidgetCenter.shared.reloadAllTimelines()
        }
        return (updatedCount, targets.count)
    }

    // MARK: - To-Buy Wishlist Actions

    @discardableResult
    func addToBuyItem(_ book: Book, coverImageData: Data? = nil) async -> Book {
        var toSave = book
        if let coverImageData, let filename = try? repository.saveCoverData(coverImageData, for: toSave.id) {
            toSave.coverPath = filename
        }
        var saved = (try? repository.addToBuyItem(toSave)) ?? toSave
        reloadFromDisk()

        // 若有遠端封面尚未快取至本地，背景下載快取讓離線與移入書架後也能零延遲顯示
        if saved.coverPath == nil,
           let urlStr = saved.coverURL,
           let url = URL(string: urlStr),
           let resp = try? await lookupService.http.get(url: url),
           resp.statusCode == 200,
           !resp.data.isEmpty,
           let filename = try? repository.saveCoverData(resp.data, for: saved.id) {
            saved.coverPath = filename
            _ = try? repository.updateToBuyItem(saved)
            reloadFromDisk()
        }
        return saved
    }

    func addToBuyItemsBatch(_ newBooks: [Book]) async {
        guard !newBooks.isEmpty else { return }
        let saved = (try? repository.addToBuyItemsBatch(newBooks)) ?? []
        reloadFromDisk()

        for var book in saved where book.coverPath == nil && book.coverURL != nil {
            if let urlStr = book.coverURL,
               let url = URL(string: urlStr),
               let resp = try? await lookupService.http.get(url: url),
               resp.statusCode == 200,
               !resp.data.isEmpty,
               let filename = try? repository.saveCoverData(resp.data, for: book.id) {
                book.coverPath = filename
                _ = try? repository.updateToBuyItem(book)
            }
        }
        reloadFromDisk()
    }

    func updateToBuyItem(_ book: Book, newCoverData: Data? = nil, removeCover: Bool = false) async {
        var toUpdate = book
        if removeCover {
            if let oldPath = toUpdate.coverPath, !oldPath.isEmpty {
                CoverImageCache.shared.removeImages(forLocalCoverPath: oldPath)
            }
            repository.removeCoverFile(filename: toUpdate.coverPath)
            toUpdate.coverPath = nil
            toUpdate.coverURL = nil
        } else if let newCoverData, let filename = try? repository.saveCoverData(newCoverData, for: toUpdate.id) {
            CoverImageCache.shared.removeImages(forLocalCoverPath: filename)
            toUpdate.coverPath = filename
        }
        _ = try? repository.updateToBuyItem(toUpdate)
        reloadFromDisk()
    }

    func deleteToBuyItem(_ book: Book) {
        if let oldPath = book.coverPath, !oldPath.isEmpty {
            CoverImageCache.shared.removeImage(forKey: "local:\(oldPath)")
        }
        try? repository.deleteToBuyItem(id: book.id)
        reloadFromDisk()
    }

    /// 勾選待買書籍 → 消除並原子移入「我的書架」，附帶 4 秒防誤觸復原機會。
    @discardableResult
    func moveToBuyItemToBookshelf(_ book: Book) -> Book? {
        guard let moved = try? repository.moveToBuyItemToBookshelf(id: book.id) else {
            return nil
        }
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()

        let token = UUID()
        lastMovedToastToken = token
        lastMovedToBookshelf = moved
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if lastMovedToastToken == token {
                lastMovedToBookshelf = nil
                lastMovedToastToken = nil
            }
        }
        return moved
    }

    func undoLastMoveToBookshelf() {
        guard let moved = lastMovedToBookshelf else { return }
        try? repository.undoMoveToBuyItemToBookshelf(book: moved)
        lastMovedToBookshelf = nil
        lastMovedToastToken = nil
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func dismissLastMovedToast() {
        lastMovedToBookshelf = nil
        lastMovedToastToken = nil
    }

    // MARK: - Batch Management Actions

    func enterBatchMode() {
        selectedBookIDs.removeAll()
        batchFeedback = nil
        isBatchManaging = true
    }

    func exitBatchMode() {
        selectedBookIDs.removeAll()
        isBatchManaging = false
    }

    func toggleSelection(for bookID: UUID) {
        if selectedBookIDs.contains(bookID) {
            selectedBookIDs.remove(bookID)
        } else {
            selectedBookIDs.insert(bookID)
        }
    }

    func toggleSelectAllVisible() {
        selectedBookIDs = BatchSelectionHelper.toggleSelectAllVisible(
            visibleBooks: filteredBooks,
            currentSelection: selectedBookIDs
        )
    }

    func toggleGroupSelection(_ group: SeriesGroup) {
        selectedBookIDs = BatchSelectionHelper.toggleGroupSelection(
            for: group,
            currentSelection: selectedBookIDs
        )
    }

    func groupSelectionState(for group: SeriesGroup) -> BatchGroupSelectionState {
        BatchSelectionHelper.groupSelectionState(for: group, selection: selectedBookIDs)
    }

    @discardableResult
    func applyBatchEdit(_ patch: BatchEditPatch) -> BatchOperationResult {
        guard !selectedBookIDs.isEmpty, patch.hasAnyChange else {
            return BatchOperationResult(succeededIDs: [], failures: [])
        }
        let result = repository.batchUpdateBooks(ids: selectedBookIDs, patch: patch)
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()

        if result.isFullSuccess {
            selectedBookIDs.removeAll()
            // 規格：套用後顯示成功回饋、清空勾選、留在批量模式可繼續操作
            showBatchFeedback(
                BatchFeedback(kind: .success, title: "已更新 \(result.succeededCount) 本書", detail: nil),
                autoDismissSeconds: 2.5
            )
        } else if result.isPartialSuccess {
            selectedBookIDs.subtract(result.succeededIDs)
            let failedSummary = result.failures
                .prefix(4)
                .map { "\($0.bookTitle)（\($0.reason)）" }
                .joined(separator: "、")
            showBatchFeedback(
                BatchFeedback(
                    kind: .partial,
                    title: "已更新 \(result.succeededCount) 本，\(result.failedCount) 本失敗",
                    detail: "失敗項目：\(failedSummary)"
                ),
                autoDismissSeconds: nil
            )
        } else if result.isFullFailure {
            let reason = result.failures.first?.reason ?? "請稍後重試"
            showBatchFeedback(
                BatchFeedback(
                    kind: .error,
                    title: "批量編輯失敗（\(result.failedCount) 本）",
                    detail: reason
                ),
                autoDismissSeconds: nil
            )
        }
        return result
    }

    @discardableResult
    func applyBatchDelete() -> BatchOperationResult {
        guard !selectedBookIDs.isEmpty else {
            return BatchOperationResult(succeededIDs: [], failures: [])
        }
        let targetCoverPaths = Dictionary(
            uniqueKeysWithValues: books
                .filter { selectedBookIDs.contains($0.id) }
                .compactMap { b -> (UUID, String)? in
                    guard let path = b.coverPath, !path.isEmpty else { return nil }
                    return (b.id, path)
                }
        )
        let result = repository.batchDeleteBooks(ids: selectedBookIDs)
        for deletedID in result.succeededIDs {
            if let path = targetCoverPaths[deletedID] {
                CoverImageCache.shared.removeImage(forKey: "local:\(path)")
            }
        }
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()

        if result.isFullSuccess {
            // 規格：刪除完成後自動離開批量模式，書架總本數與分組即時更新
            exitBatchMode()
            showBatchFeedback(
                BatchFeedback(kind: .success, title: "已刪除 \(result.succeededCount) 本書", detail: nil),
                autoDismissSeconds: 2.5
            )
        } else if result.isPartialSuccess {
            selectedBookIDs.subtract(result.succeededIDs)
            let failedSummary = result.failures
                .prefix(4)
                .map { "\($0.bookTitle)（\($0.reason)）" }
                .joined(separator: "、")
            showBatchFeedback(
                BatchFeedback(
                    kind: .partial,
                    title: "已刪除 \(result.succeededCount) 本，\(result.failedCount) 本失敗",
                    detail: "未刪除項目：\(failedSummary)"
                ),
                autoDismissSeconds: nil
            )
        } else if result.isFullFailure {
            let reason = result.failures.first?.reason ?? "請稍後重試"
            showBatchFeedback(
                BatchFeedback(
                    kind: .error,
                    title: "批量刪除失敗（\(result.failedCount) 本）",
                    detail: reason
                ),
                autoDismissSeconds: nil
            )
        }
        return result
    }

    func showBatchFeedback(_ feedback: BatchFeedback, autoDismissSeconds: Double?) {
        batchFeedback = feedback
        guard let autoDismissSeconds else { return }
        let targetID = feedback.id
        Task {
            try? await Task.sleep(nanoseconds: UInt64(autoDismissSeconds * 1_000_000_000))
            if batchFeedback?.id == targetID {
                batchFeedback = nil
            }
        }
    }

    func dismissBatchFeedback() {
        batchFeedback = nil
    }

    // MARK: - To-Buy: Latest Volumes & Missing Detail Enrichment

    func checkLatestVolumesForLibrary() async {
        guard !isCheckingLatestVolumes else { return }
        isCheckingLatestVolumes = true
        defer { isCheckingLatestVolumes = false }

        let keys = Array(Set(books.map(\.seriesKey))).sorted()
        guard !keys.isEmpty else { return }
        let fetched = await lookupService.latestVolumes(for: keys)
        for item in fetched {
            try? repository.upsertSeriesLatest(item)
        }
        reloadFromDisk()

        // 順帶補齊前幾項缺集的封面／定價／ISBN
        let missing = missingSeriesItems
        for item in missing.prefix(8) {
            let detailKey = "\(item.seriesKey.series)|\(item.seriesKey.kind.rawValue)|\(item.lowestMissingVolume)"
            if missingDetailsCache[detailKey] != nil { continue }
            if let found = await lookupService.findVolume(
                series: item.seriesKey.series,
                volume: item.lowestMissingVolume,
                kind: item.seriesKey.kind
            ) {
                missingDetailsCache[detailKey] = found
            }
        }
    }

    func refreshDiscoverItems(force: Bool = false) async {
        guard !isRefreshingDiscover else { return }
        if !force {
            let last = try? repository.lastDiscoverRefreshDate()
            if !discoverItems.isEmpty && !TaiwanBookLookupService.shouldAutoRefreshDiscover(lastRefreshed: last) {
                return
            }
        }
        isRefreshingDiscover = true
        defer { isRefreshingDiscover = false }

        let fresh = await lookupService.refreshDiscover(ownedBooks: books, repository: repository)
        if !fresh.isEmpty {
            discoverItems = fresh
        }
    }

    func showToast(_ message: String) {
        statusToast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if statusToast == message {
                statusToast = nil
            }
        }
    }

    /// U4：長按書籍快速將「同系列下一集」加入待買清單（防重複，並背景自動補抓該集封面／ISBN／定價）。
    func addNextVolumeToBuy(from book: Book) async {
        guard let currentVol = book.numericVolume else {
            showToast("這本書沒有數字集數，請改用手動加入待買")
            return
        }
        let nextVol = currentVol + 1
        let nextVolText = "\(nextVol)"
        let baseTitle = book.series.isEmpty ? book.title : book.series

        if DuplicateDetector.findDuplicate(
            isbn: "",
            series: baseTitle,
            volume: nextVolText,
            kind: book.kind,
            in: books
        ) != nil {
            YuriHaptics.notify(.warning)
            showToast("《\(baseTitle) \(nextVolText)》已經在書架中")
            return
        }

        if DuplicateDetector.findDuplicate(
            isbn: "",
            series: baseTitle,
            volume: nextVolText,
            kind: book.kind,
            in: toBuyItems
        ) != nil {
            YuriHaptics.notify(.warning)
            showToast("《\(baseTitle) \(nextVolText)》已在待買清單中")
            return
        }

        let draft = Book(
            title: baseTitle,
            series: baseTitle,
            volume: nextVolText,
            author: book.author,
            publisher: book.publisher,
            kind: book.kind,
            price: book.price
        )
        let saved = await addToBuyItem(draft)
        YuriHaptics.notify(.success)
        showToast("已加入待買：《\(saved.displayTitleWithVolume)》")

        // 背景非同步嘗試從台灣書店補齊下一集的封面、ISBN 與定價
        if let found = await lookupService.findVolume(series: baseTitle, volume: nextVol, kind: book.kind) {
            var enriched = saved
            var changed = false
            if enriched.isbn.isEmpty && !found.isbn.isEmpty {
                enriched.isbn = found.isbn
                changed = true
            }
            if enriched.coverURL == nil, let url = found.coverURL, !url.isEmpty {
                enriched.coverURL = url
                changed = true
            }
            if let foundPrice = found.price, foundPrice > 0 {
                enriched.price = foundPrice
                enriched.priceNote = found.priceNote
                changed = true
            }
            if enriched.description == nil, let desc = found.description, !desc.isEmpty {
                enriched.description = desc
                enriched.descriptionSource = found.descriptionSource ?? found.source
                changed = true
            }
            if changed {
                _ = try? repository.updateToBuyItem(enriched)
                reloadFromDisk()
            }
        }
    }

    // MARK: - Series Collapse / Expand

    func toggleSeriesCollapsed(_ seriesID: String) {
        if collapsedSeriesKeys.contains(seriesID) {
            collapsedSeriesKeys.remove(seriesID)
        } else {
            collapsedSeriesKeys.insert(seriesID)
        }
    }

    func collapseAllSeries(_ seriesIDs: [String]) {
        collapsedSeriesKeys.formUnion(seriesIDs)
    }

    func expandAllSeries() {
        collapsedSeriesKeys.removeAll()
    }

    // MARK: - Full Backup & Restore

    var localCoverCount: Int {
        repository.countLocalCovers()
    }

    func exportBackupArchiveData() throws -> Data {
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.4.0"
        return try repository.exportBackupArchive(appVersion: appVersion)
    }

    func previewBackupArchive(from data: Data) throws -> LibraryBackupArchive {
        try repository.previewBackupArchive(from: data)
    }

    @discardableResult
    func restoreBackupArchive(from data: Data, mode: BackupRestoreMode) throws -> BackupRestoreReport {
        let report = try repository.restoreBackupArchive(from: data, mode: mode)
        reloadFromDisk()
        for book in books + toBuyItems {
            if let coverPath = book.coverPath, !coverPath.isEmpty {
                CoverImageCache.shared.removeImages(forLocalCoverPath: coverPath)
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return report
    }
}
