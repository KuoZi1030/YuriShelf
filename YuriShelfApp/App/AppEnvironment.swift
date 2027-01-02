import Foundation
import SwiftUI
import UIKit
import WidgetKit
import YuriShelfCore

/// 全域 App 狀態與服務容器：統一管理書庫、最新集數、市面百合作品、顯示偏好與背景補齊。
@MainActor
final class AppEnvironment: ObservableObject {
    enum MainTab: String, CaseIterable {
        case bookshelf = "書架"
        case toBuy = "待買清單"
        case purchaseCheck = "購買檢查"

        var localizedTitle: String {
            L(rawValue)
        }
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

    // 系統設定（外觀、底色氛圍、強調色、四語切換與各語言 App 自帶字體、手勢、觸覺、掃碼音效、啟動預設分頁）
    @Published var appLanguage: YuriAppLanguage {
        didSet {
            YuriTheme.activeLanguage = appLanguage
            let resolvedFont = font(for: appLanguage)
            YuriTheme.activeFont = resolvedFont
            resolvedFont.applyNavigationBarTypography()
            UserDefaults.standard.set(appLanguage.rawValue, forKey: "yuri.appLanguage")
        }
    }
    @Published var fontsByLanguage: [String: String] {
        didSet {
            let resolvedFont = font(for: appLanguage)
            YuriTheme.activeFont = resolvedFont
            resolvedFont.applyNavigationBarTypography()
            if let data = try? JSONEncoder().encode(fontsByLanguage) {
                UserDefaults.standard.set(data, forKey: "yuri.fontsByLanguage")
            }
        }
    }
    @Published var fontRevision: Int = 0

    var activeFont: YuriLanguageFont {
        font(for: appLanguage)
    }

    func font(for language: YuriAppLanguage) -> YuriLanguageFont {
        if let raw = fontsByLanguage[language.rawValue],
           let saved = YuriLanguageFont(rawValue: raw),
           language.availableFonts.contains(saved) {
            return saved
        }
        return language.defaultFont
    }

    func setFont(_ font: YuriLanguageFont, for language: YuriAppLanguage) {
        var updated = fontsByLanguage
        updated[language.rawValue] = font.rawValue
        fontsByLanguage = updated
    }

    @Published var appearanceMode: YuriAppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: "yuri.appearanceMode") }
    }
    @Published var surfaceMood: YuriSurfaceMood {
        didSet {
            YuriTheme.activeSurfaceMood = surfaceMood
            UserDefaults.standard.set(surfaceMood.rawValue, forKey: "yuri.surfaceMood")
        }
    }
    @Published var accentTheme: YuriAccentTheme {
        didSet {
            YuriTheme.activeAccentTheme = accentTheme
            UserDefaults.standard.set(accentTheme.rawValue, forKey: "yuri.accentTheme")
        }
    }
    @Published var sortOrder: LibrarySortOrder {
        didSet {
            UserDefaults.standard.set(sortOrder.rawValue, forKey: "yuri.sortOrder")
            recomputeFilteredCaches()
        }
    }
    @Published var isSwipeDeleteEnabled: Bool {
        didSet { UserDefaults.standard.set(isSwipeDeleteEnabled, forKey: "yuri.swipeDeleteEnabled") }
    }
    @Published var isDockAutoCollapseEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isDockAutoCollapseEnabled, forKey: "yuri.dockAutoCollapseEnabled")
            if !isDockAutoCollapseEnabled {
                expandDock()
            }
        }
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

    // B3 一鍵滑回頂部訊號 ＋ B5 購買檢查最近搜尋紀錄 ＋ A5 一鍵補齊封面簡介狀態 ＋ 底部膠囊捲動收合狀態
    @Published var scrollToTopToken = UUID()
    @Published var isDockCollapsed = false
    private var dockExpandGraceUntil: Date = .distantPast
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
        BundledFontRegistry.ensureRegistered()
        let launchArgs = ProcessInfo.processInfo.arguments
        let isUITesting = launchArgs.contains("--uitesting")

        let container: AppGroupContainer
        if isUITesting {
            let testDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("YuriShelfUITest-\(UUID().uuidString)", isDirectory: true)
            container = AppGroupContainer(customRootURL: testDir)
        } else {
            container = AppGroupContainer()
        }
        self.container = container
        self.repository = (try? BookRepository(container: container)) ?? {
            let fallback = AppGroupContainer(customRootURL: FileManager.default.temporaryDirectory.appendingPathComponent("YuriShelfFallback", isDirectory: true))
            return try! BookRepository(container: fallback)
        }()
        self.lookupService = TaiwanBookLookupService()

        if isUITesting {
            let langArg = launchArgs.first(where: { $0.hasPrefix("--uitesting-lang=") })
                .map { String($0.dropFirst("--uitesting-lang=".count)) }
            let resolvedLang = langArg.flatMap(YuriAppLanguage.init(rawValue:)) ?? .zhHant
            let fontArg = launchArgs.first(where: { $0.hasPrefix("--uitesting-font=") })
                .map { String($0.dropFirst("--uitesting-font=".count)) }
            let resolvedFont = fontArg.flatMap(YuriLanguageFont.init(rawValue:)) ?? resolvedLang.defaultFont
            YuriTheme.activeLanguage = resolvedLang
            YuriTheme.activeFont = resolvedFont
            resolvedFont.applyNavigationBarTypography()
            self.appLanguage = resolvedLang
            self.fontsByLanguage = [resolvedLang.rawValue: resolvedFont.rawValue]

            self.groupingMode = .all
            self.layoutMode = .list
            self.bookshelfDisplayOptions = BookshelfDisplayOptions()
            self.collapsedSeriesKeys = []
            self.appearanceMode = launchArgs.contains("--uitesting-light") ? .light : .dark

            let moodArg = launchArgs.first(where: { $0.hasPrefix("--uitesting-mood=") })
                .map { String($0.dropFirst("--uitesting-mood=".count)) }
            let resolvedMood = moodArg.flatMap(YuriSurfaceMood.init(rawValue:)) ?? .warm
            YuriTheme.activeSurfaceMood = resolvedMood
            self.surfaceMood = resolvedMood

            let accentArg = launchArgs.first(where: { $0.hasPrefix("--uitesting-accent=") })
                .map { String($0.dropFirst("--uitesting-accent=".count)) }
            let resolvedAccent = accentArg.flatMap(YuriAccentTheme.init(rawValue:)) ?? .rose
            YuriTheme.activeAccentTheme = resolvedAccent
            self.accentTheme = resolvedAccent
            let sortArg = launchArgs.first(where: { $0.hasPrefix("--uitesting-sort=") })
                .map { String($0.dropFirst("--uitesting-sort=".count)) }
            self.sortOrder = sortArg.flatMap(LibrarySortOrder.init(rawValue:)) ?? .seriesDefault

            self.isSwipeDeleteEnabled = true
            self.isDockAutoCollapseEnabled = true
            self.isHapticsEnabled = false
            self.isScanSoundEnabled = false
            self.defaultLaunchTab = .bookshelf
            self.selectedTab = .bookshelf
            self.recentPurchaseQueries = launchArgs.contains("--uitesting-seed") ? ["安達與島村 8", "姊姊的摯友"] : []

            if launchArgs.contains("--uitesting-seed") {
                Self.seedUITestLibrary(into: self.repository)
            }
            reloadFromDisk()
            return
        }

        let savedLangRaw = UserDefaults.standard.string(forKey: "yuri.appLanguage") ?? YuriAppLanguage.zhHant.rawValue
        let resolvedLang = YuriAppLanguage(rawValue: savedLangRaw) ?? .zhHant
        let savedFontMap: [String: String] = {
            if let data = UserDefaults.standard.data(forKey: "yuri.fontsByLanguage"),
               let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
                return decoded
            }
            return [:]
        }()
        let resolvedFont: YuriLanguageFont = {
            if let raw = savedFontMap[resolvedLang.rawValue],
               let saved = YuriLanguageFont(rawValue: raw),
               resolvedLang.availableFonts.contains(saved) {
                return saved
            }
            return resolvedLang.defaultFont
        }()
        YuriTheme.activeLanguage = resolvedLang
        YuriTheme.activeFont = resolvedFont
        resolvedFont.applyNavigationBarTypography()
        self.appLanguage = resolvedLang
        self.fontsByLanguage = savedFontMap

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

        let savedMood = UserDefaults.standard.string(forKey: "yuri.surfaceMood") ?? YuriSurfaceMood.warm.rawValue
        let resolvedMood = YuriSurfaceMood(rawValue: savedMood) ?? .warm
        YuriTheme.activeSurfaceMood = resolvedMood
        self.surfaceMood = resolvedMood

        let savedAccent = UserDefaults.standard.string(forKey: "yuri.accentTheme") ?? YuriAccentTheme.rose.rawValue
        let resolvedAccent = YuriAccentTheme(rawValue: savedAccent) ?? .rose
        YuriTheme.activeAccentTheme = resolvedAccent
        self.accentTheme = resolvedAccent

        let savedSort = UserDefaults.standard.string(forKey: "yuri.sortOrder") ?? LibrarySortOrder.seriesDefault.rawValue
        self.sortOrder = LibrarySortOrder(rawValue: savedSort) ?? .seriesDefault

        if UserDefaults.standard.object(forKey: "yuri.swipeDeleteEnabled") == nil {
            self.isSwipeDeleteEnabled = true
        } else {
            self.isSwipeDeleteEnabled = UserDefaults.standard.bool(forKey: "yuri.swipeDeleteEnabled")
        }

        if UserDefaults.standard.object(forKey: "yuri.dockAutoCollapseEnabled") == nil {
            self.isDockAutoCollapseEnabled = true
        } else {
            self.isDockAutoCollapseEnabled = UserDefaults.standard.bool(forKey: "yuri.dockAutoCollapseEnabled")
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
            sortOrder: sortOrder,
            authorCanonicalMap: resolvedOptions.authorCanonicalMap
        )
        self.filteredBooks = filtered
        self.groupedFilteredBooks = VolumeSorter.groupBySeries(filtered, order: sortOrder)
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

    /// 切換書籍置頂狀態（即時排序並回饋輕提示）。
    func togglePin(for book: Book) {
        var updated = book
        updated.isPinned.toggle()
        _ = try? repository.updateBook(updated)
        reloadFromDisk()
        YuriHaptics.impact(.medium)
        showToast(updated.isPinned ? Lf("已置頂《%@》", updated.displayTitleWithVolume) : Lf("已取消置頂《%@》", updated.displayTitleWithVolume))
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

    func collapseDockIfAllowed() {
        guard isDockAutoCollapseEnabled, !isDockCollapsed, !isBatchManaging else { return }
        guard Date() >= dockExpandGraceUntil else { return }
        isDockCollapsed = true
    }

    func expandDock() {
        dockExpandGraceUntil = Date().addingTimeInterval(0.45)
        guard isDockCollapsed else { return }
        isDockCollapsed = false
    }

    func requestScrollToTop() {
        expandDock()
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

    var missingPublishedYearCount: Int {
        books.filter { $0.publishedYear == nil }.count
    }

    func enrichMissingCoversAndSynopses(publishedYearOnly: Bool = false) async -> (updated: Int, checked: Int) {
        guard !isEnrichingMissingMetadata else { return (0, 0) }
        isEnrichingMissingMetadata = true
        defer {
            isEnrichingMissingMetadata = false
            enrichProgressText = nil
        }

        let targets = books.filter { book in
            let missingYear = (book.publishedYear == nil)
            if publishedYearOnly { return missingYear }
            let missingCover = (book.coverPath == nil || book.coverPath?.isEmpty == true)
                && (book.coverURL == nil || book.coverURL?.isEmpty == true)
            let missingDesc = (book.description == nil || book.description?.isEmpty == true)
            return missingCover || missingDesc || missingYear
        }

        guard !targets.isEmpty else {
            return (0, 0)
        }

        var updatedCount = 0
        let batchSize = 4
        var processed = 0
        let lookupSvc = self.lookupService

        for start in stride(from: 0, to: targets.count, by: batchSize) {
            let chunk = Array(targets[start..<min(start + batchSize, targets.count)])
            enrichProgressText = "正在補齊 \(min(processed + chunk.count, targets.count))/\(targets.count)：\(chunk[0].displayTitleWithVolume)"

            let results: [(Book, BookLookupResult?)] = await withTaskGroup(of: (Book, BookLookupResult?).self) { group in
                for book in chunk {
                    group.addTask {
                        let lookup: BookLookupResult?
                        if ISBNUtility.isValidISBN13(book.isbn) {
                            let res = await lookupSvc.lookupIsbn(book.isbn)
                            if res.found && res.publishedYear != nil {
                                lookup = res
                            } else if res.found {
                                // 若 ISBN 查無出版年份，再補查書名搜尋（常可命中金石堂精準商品頁）
                                let byTitle = await lookupSvc.fetchBookDetail(
                                    title: book.title,
                                    volume: book.volume.isEmpty ? nil : book.volume,
                                    isbn: book.isbn,
                                    kind: book.kind
                                )
                                var combined = res
                                if combined.publishedYear == nil { combined.publishedYear = byTitle?.publishedYear }
                                if combined.description == nil {
                                    combined.description = byTitle?.description
                                    combined.descriptionSource = byTitle?.descriptionSource
                                }
                                if combined.coverURL == nil { combined.coverURL = byTitle?.coverURL }
                                lookup = combined
                            } else {
                                lookup = await lookupSvc.fetchBookDetail(
                                    title: book.title,
                                    volume: book.volume.isEmpty ? nil : book.volume,
                                    isbn: book.isbn,
                                    kind: book.kind
                                )
                            }
                        } else {
                            lookup = await lookupSvc.fetchBookDetail(
                                title: book.title,
                                volume: book.volume.isEmpty ? nil : book.volume,
                                isbn: book.isbn.isEmpty ? nil : book.isbn,
                                kind: book.kind
                            )
                        }
                        return (book, lookup)
                    }
                }
                var collected: [(Book, BookLookupResult?)] = []
                for await pair in group {
                    collected.append(pair)
                }
                return collected
            }

            var batchUpdated = 0
            for (book, lookup) in results {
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
                if modified.publishedYear == nil, let year = found.publishedYear {
                    modified.publishedYear = year
                    didChange = true
                }

                if didChange {
                    _ = try? repository.updateBook(modified)
                    if modified.coverPath == nil && modified.coverURL != nil {
                        _ = await lookupService.cacheCoverIfNeeded(for: modified, repository: repository)
                    }
                    updatedCount += 1
                    batchUpdated += 1
                }
            }
            processed += chunk.count
            if batchUpdated > 0 {
                // 每批即時刷新書架排序，讓使用者立刻看到年份補齊與排序變動
                reloadFromDisk()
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

    // MARK: - Isolated UI Testing Seed (Only Active With --uitesting --uitesting-seed)

    private static func seedUITestLibrary(into repository: BookRepository) {
        let samples: [(title: String, series: String, vol: String, author: String, pub: String, edition: String?, isbn: String, kind: BookKind, price: Int?, paidPrice: Int?, year: Int?, channel: String?, tags: [String], pinned: Bool, topHex: UInt32, bottomHex: UInt32)] = [
            ("安達與島村", "安達與島村", "1", "入間人間", "台灣角川", nil, "9789863661818", .novel, 240, 190, 2015, "博客來", ["神作"], false, 0x3D4C6E, 0x8BA0C2),
            ("安達與島村", "安達與島村", "2", "入間人間", "台灣角川", nil, "9789863663416", .novel, 240, 190, 2016, "博客來", [], false, 0x4E466E, 0x9C8FBF),
            ("安達與島村", "安達與島村", "3", "入間人間", "台灣角川", "首刷限定版", "9789863666998", .novel, 250, 220, 2016, "安利美特", ["特裝收藏"], false, 0x6B4B5F, 0xC490A4),
            ("安達與島村", "安達與島村", "1", "入間人間・柚原もけ", "台灣角川", nil, "9789577438232", .manga, 140, 119, 2020, "誠品", [], false, 0x3A5E56, 0x7BA89C),
            ("安達與島村", "安達與島村", "2", "入間人間・柚原もけ", "台灣角川", nil, "9786263210226", .manga, 140, 119, 2022, "誠品", [], false, 0x48695B, 0x8EB8A5),
            ("上伊那牡丹，醉姿如百合", "上伊那牡丹，醉姿如百合", "1", "塀", "東立", nil, "9786260251444", .manga, 140, 118, 2021, "博客來", ["神作", "治癒"], true, 0x5B6E4E, 0xA8BF8A),
            ("上伊那牡丹，醉姿如百合", "上伊那牡丹，醉姿如百合", "2", "塀", "東立", "特裝版", "9786260269081", .manga, 290, 265, 2022, "安利美特", ["待拆封"], false, 0x7A5745, 0xD4A68A),
            ("上伊那牡丹，醉姿如百合", "上伊那牡丹，醉姿如百合", "3", "塀", "東立", "首刷限定版", "9786260280369", .manga, nil, nil, nil, "墊腳石", [], false, 0x694A5A, 0xC98C9B)
        ]

        let now = Date()
        var seededBooks: [Book] = []
        for (idx, item) in samples.enumerated() {
            let bookID = UUID()
            let coverData = renderSampleCoverJPEG(
                title: item.title,
                volume: item.vol,
                topHex: item.topHex,
                bottomHex: item.bottomHex
            )
            let coverPath = try? repository.saveCoverData(coverData, for: bookID)
            let book = Book(
                id: bookID,
                title: item.title,
                series: item.series,
                volume: item.vol,
                author: item.author,
                publisher: item.pub,
                edition: item.edition,
                isbn: item.isbn,
                kind: item.kind,
                coverPath: coverPath,
                description: "這是《\(item.title)》第 \(item.vol) 集的離線自動化測試內容簡介，用於驗證詳情頁排版、行距、全螢幕放大與原生翻頁體驗。",
                descriptionSource: "測試書庫",
                price: item.price,
                paidPrice: item.paidPrice,
                publishedYear: item.year,
                purchaseChannel: item.channel,
                purchaseDate: item.channel != nil ? now.addingTimeInterval(Double(-idx * 86400 * 5)) : nil,
                tags: item.tags,
                isPinned: item.pinned,
                createdAt: now.addingTimeInterval(Double(-idx * 3600))
            )
            seededBooks.append(book)
        }
        _ = try? repository.addBooksBatch(seededBooks)

        let toBuySamples: [(title: String, vol: String, author: String, pub: String, edition: String?, isbn: String, kind: BookKind, price: Int, topHex: UInt32, bottomHex: UInt32)] = [
            ("終將成為妳", "1", "仲谷鳰", "台灣角川", "首刷限定版", "9789864734528", .manga, 140, 0x6E3D52, 0xD99AB0),
            ("我買下了與她的每週密會", "6", "羽田宇佐", "台灣角川", nil, "9786264357807", .novel, 280, 0x3D526E, 0x8AAFD9)
        ]
        for item in toBuySamples {
            let id = UUID()
            let coverData = renderSampleCoverJPEG(title: item.title, volume: item.vol, topHex: item.topHex, bottomHex: item.bottomHex)
            let coverPath = try? repository.saveCoverData(coverData, for: id)
            let book = Book(
                id: id,
                title: item.title,
                series: item.title,
                volume: item.vol,
                author: item.author,
                publisher: item.pub,
                edition: item.edition,
                isbn: item.isbn,
                kind: item.kind,
                coverPath: coverPath,
                price: item.price
            )
            _ = try? repository.addToBuyItem(book)
        }
    }

    private static func renderSampleCoverJPEG(title: String, volume: String, topHex: UInt32, bottomHex: UInt32) -> Data {
        let size = CGSize(width: 240, height: 360)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let colors = [
                UIColor(
                    red: CGFloat((topHex >> 16) & 0xFF) / 255,
                    green: CGFloat((topHex >> 8) & 0xFF) / 255,
                    blue: CGFloat(topHex & 0xFF) / 255,
                    alpha: 1
                ).cgColor,
                UIColor(
                    red: CGFloat((bottomHex >> 16) & 0xFF) / 255,
                    green: CGFloat((bottomHex >> 8) & 0xFF) / 255,
                    blue: CGFloat(bottomHex & 0xFF) / 255,
                    alpha: 1
                ).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(grad, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 22),
                .foregroundColor: UIColor.white
            ]
            let volAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 38, weight: .heavy),
                .foregroundColor: UIColor.white.withAlphaComponent(0.92)
            ]
            (title as NSString).draw(in: CGRect(x: 20, y: 42, width: 200, height: 140), withAttributes: titleAttrs)
            ("Vol.\(volume)" as NSString).draw(in: CGRect(x: 20, y: 270, width: 200, height: 60), withAttributes: volAttrs)
        }
        return img.jpegData(compressionQuality: 0.82) ?? Data()
    }
}
