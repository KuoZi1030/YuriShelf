import Foundation
import SwiftUI
import WidgetKit
import YuriShelfCore

/// 全域 App 狀態與服務容器：統一管理書庫、最新集數、市面百合作品、顯示偏好與背景補齊。
@MainActor
final class AppEnvironment: ObservableObject {
    enum MainTab: String, CaseIterable {
        case bookshelf = "書架"
        case toBuy = "待買"
    }

    enum ShelfGroupingMode: String {
        case all = "all"
        case series = "series"
    }

    enum ShelfLayoutMode: String {
        case list = "list"
        case coverWall = "coverWall"
    }

    let container: AppGroupContainer
    let repository: BookRepository
    let lookupService: TaiwanBookLookupService

    @Published var selectedTab: MainTab = .bookshelf
    @Published var books: [Book] = []
    @Published var seriesLatest: [SeriesLatest] = []
    @Published var discoverItems: [DiscoverItem] = []

    // 持久化記憶使用者選擇的清單／封面牆與分組模式（下拉重新整理時保留）
    @Published var groupingMode: ShelfGroupingMode {
        didSet { UserDefaults.standard.set(groupingMode.rawValue, forKey: "yuri.groupingMode") }
    }
    @Published var layoutMode: ShelfLayoutMode {
        didSet { UserDefaults.standard.set(layoutMode.rawValue, forKey: "yuri.layoutMode") }
    }

    // 搜尋與篩選狀態（重新整理時保留）
    @Published var filterCriteria = LibraryFilterCriteria()
    @Published var isSearchExpanded = false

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

        reloadFromDisk()
    }

    // MARK: - Derived Properties

    var filterOptions: LibraryFilterOptions {
        LibraryFilterEngine.buildOptions(from: books)
    }

    var filteredBooks: [Book] {
        LibraryFilterEngine.apply(filterCriteria, to: books, authorCanonicalMap: filterOptions.authorCanonicalMap)
    }

    var groupedFilteredBooks: [SeriesGroup] {
        VolumeSorter.groupBySeries(filteredBooks)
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
            let norm = DuplicateDetector.normalizeForMatch(item.series)
            let key = "\(norm)|\(item.kind.rawValue)"
            return !ownedKeys.contains(key) && (item.kind.isKnown || !ownedSeries.contains(norm))
        }
    }

    var priceSummary: PriceSummary {
        PriceSummaryCalculator.calculate(from: books)
    }

    // MARK: - Persistence Actions

    func reloadFromDisk() {
        books = (try? repository.listBooks()) ?? []
        seriesLatest = (try? repository.listSeriesLatest()) ?? []
        discoverItems = (try? repository.listDiscoverItems()) ?? []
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

        // 週一自動更新市面百合作品
        let lastRefresh = try? repository.lastDiscoverRefreshDate()
        if TaiwanBookLookupService.shouldAutoRefreshDiscover(lastRefreshed: lastRefresh) {
            await refreshDiscoverItems(force: true)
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
            repository.removeCoverFile(filename: toUpdate.coverPath)
            toUpdate.coverPath = nil
            toUpdate.coverURL = nil
        } else if let newCoverData, let filename = try? repository.saveCoverData(newCoverData, for: toUpdate.id) {
            toUpdate.coverPath = filename
        }
        _ = try? repository.updateBook(toUpdate)
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func deleteBook(_ book: Book) {
        try? repository.deleteBook(id: book.id)
        reloadFromDisk()
        WidgetCenter.shared.reloadAllTimelines()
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
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if statusToast == message {
                statusToast = nil
            }
        }
    }
}
