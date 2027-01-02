import Foundation

/// 書架多元排序方式（預設依系列＋集數由小到大，另支援入書架時間、出版年份、價格、作者、出版社與系列本數）。
public enum LibrarySortOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case seriesDefault = "seriesDefault"
    case addedNewest = "addedNewest"
    case addedOldest = "addedOldest"
    case publishedNewest = "publishedNewest"
    case publishedOldest = "publishedOldest"
    case priceHighToLow = "priceHighToLow"
    case priceLowToHigh = "priceLowToHigh"
    case authorAZ = "authorAZ"
    case publisherAZ = "publisherAZ"
    case seriesVolumeCountDesc = "seriesVolumeCountDesc"

    public var id: String { rawValue }

    public var defaultLabel: String {
        switch self {
        case .seriesDefault: return "預設（系列＋集數）"
        case .addedNewest: return "入書架時間（最新優先）"
        case .addedOldest: return "入書架時間（最早優先）"
        case .publishedNewest: return "出版年份（新書優先）"
        case .publishedOldest: return "出版年份（舊書優先）"
        case .priceHighToLow: return "價格（由高到低）"
        case .priceLowToHigh: return "價格（由低到高）"
        case .authorAZ: return "作者名稱"
        case .publisherAZ: return "出版社名稱"
        case .seriesVolumeCountDesc: return "系列本數（最多優先）"
        }
    }
}

/// 規格 1.4 全域「集數最小優先」排序與系列分組工具。
/// - 永遠固定以系列 + 類型 + 集數由小到大排序（1 → 2 → ... → 10）。
/// - 同名小說與漫畫永遠分為不同系列。
/// - 自動將同類型、同作者（或尾隨波浪號）的長副標無空格變體合併至主系列（如《每週密會》第 6 集漏打前波浪號），不誤併外傳。
public struct SeriesGroup: Identifiable, Hashable, Sendable {
    public let key: SeriesKey
    public let displayTitle: String
    public let books: [Book]

    public var id: String { "\(key.series)|\(key.kind.rawValue)" }
    public var count: Int { books.count }
}

public enum VolumeSorter {
    private static let spinoffSuffixPrefixes: [String] = [
        "ss", "future", "plus", "another", "extra", "zero", "after", "side",
        "外傳", "番外", "短篇", "合輯", "合集", "公式", "畫集", "設定", "精選"
    ]

    /// 針對一組書籍建立主系列合併對照表：
    /// 解決已入庫舊書因書店漏打前 `～` 導致主標與副標黏在一起（例如 `我買下了與她的每週密會在一個屋簷下，屬於兩人的祕密～`）
    /// 而被拆成不同系列的問題，同時嚴格維持小說／漫畫隔離與外傳（`SS`、`Future` 等）分離。
    public static func canonicalSeriesKeyMap(for books: [Book]) -> [SeriesKey: SeriesKey] {
        guard !books.isEmpty else { return [:] }

        let authorMap = AuthorNormalizer.canonicalMap(for: books.map(\.author))
        var authorsByKey: [SeriesKey: Set<String>] = [:]
        var uniqueKeys: Set<SeriesKey> = []

        for book in books {
            let key = book.seriesKey
            uniqueKeys.insert(key)
            let canonicalAuthor = AuthorNormalizer.canonicalName(book.author, using: authorMap)
            if !canonicalAuthor.isEmpty {
                authorsByKey[key, default: []].insert(canonicalAuthor)
            }
        }

        // 先按 BookKind 隔離，絕不跨小說／漫畫合併
        let keysByKind = Dictionary(grouping: Array(uniqueKeys), by: \.kind)
        var resolvedMap: [SeriesKey: SeriesKey] = [:]

        for (_, kindKeys) in keysByKind {
            // 依正規化主標題由短到長排序，讓乾淨的主系列（如「我買下了與她的每週密會」）成為代表
            let ordered = kindKeys.sorted { lhs, rhs in
                let nl = DuplicateDetector.normalizeForMatch(lhs.series)
                let nr = DuplicateDetector.normalizeForMatch(rhs.series)
                if nl.count != nr.count { return nl.count < nr.count }
                return lhs < rhs
            }

            var canonicals: [(key: SeriesKey, norm: String, authors: Set<String>)] = []

            for candidate in ordered {
                let normCand = DuplicateDetector.normalizeForMatch(candidate.series)
                let candAuthors = authorsByKey[candidate] ?? []

                // 1. 先檢查標點／全半形正規化完全相同的系列
                if let exact = canonicals.first(where: { !$0.norm.isEmpty && $0.norm == normCand }) {
                    resolvedMap[candidate] = exact.key
                    continue
                }

                // 2. 檢查是否為同類型既有主系列的「無空格黏連長副標」變體
                let hasTrailingWave = candidate.series.hasSuffix("～") || candidate.series.hasSuffix("~") || candidate.series.hasSuffix("〜")
                if let parent = canonicals.first(where: { base in
                    guard base.norm.count >= 5,
                          normCand.count >= base.norm.count + 4,
                          normCand.hasPrefix(base.norm) else {
                        return false
                    }
                    let suffix = String(normCand.dropFirst(base.norm.count))
                    if spinoffSuffixPrefixes.contains(where: { suffix.hasPrefix($0) }) {
                        return false
                    }
                    let sharesAuthor = !candAuthors.isEmpty && !base.authors.isEmpty && !candAuthors.isDisjoint(with: base.authors)
                    return sharesAuthor || hasTrailingWave
                }) {
                    resolvedMap[candidate] = parent.key
                    continue
                }

                resolvedMap[candidate] = candidate
                canonicals.append((candidate, normCand, candAuthors))
            }
        }

        return resolvedMap
    }

    /// 全域排序（相容舊呼叫）：主系列 → 類型 → 集數由小到大 → 版本 → ISBN。
    public static func sort(_ books: [Book]) -> [Book] {
        sort(books, by: .seriesDefault)
    }

    /// 依指定排序方式排序書庫；同值時永遠穩定回退至系列＋集數由小到大。
    public static func sort(_ books: [Book], by order: LibrarySortOrder) -> [Book] {
        let keyMap = canonicalSeriesKeyMap(for: books)
        let defaultTieBreak: (Book, Book) -> Bool = { lhs, rhs in
            let lKey = keyMap[lhs.seriesKey] ?? lhs.seriesKey
            let rKey = keyMap[rhs.seriesKey] ?? rhs.seriesKey
            if lKey != rKey { return lKey < rKey }
            if lhs.volumeSortKey != rhs.volumeSortKey { return lhs.volumeSortKey < rhs.volumeSortKey }
            let lhsEd = lhs.edition ?? ""
            let rhsEd = rhs.edition ?? ""
            if lhsEd != rhsEd { return lhsEd.localizedStandardCompare(rhsEd) == .orderedAscending }
            return lhs.isbn < rhs.isbn
        }

        let sortedByOrder: [Book]
        switch order {
        case .seriesDefault:
            sortedByOrder = books.sorted(by: defaultTieBreak)

        case .addedNewest:
            sortedByOrder = books.sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
                return defaultTieBreak(lhs, rhs)
            }

        case .addedOldest:
            sortedByOrder = books.sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return defaultTieBreak(lhs, rhs)
            }

        case .publishedNewest:
            sortedByOrder = books.sorted { lhs, rhs in
                switch (lhs.publishedYear, rhs.publishedYear) {
                case let (l?, r?) where l != r: return l > r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return defaultTieBreak(lhs, rhs)
                }
            }

        case .publishedOldest:
            sortedByOrder = books.sorted { lhs, rhs in
                switch (lhs.publishedYear, rhs.publishedYear) {
                case let (l?, r?) where l != r: return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return defaultTieBreak(lhs, rhs)
                }
            }

        case .priceHighToLow:
            sortedByOrder = books.sorted { lhs, rhs in
                switch (lhs.effectivePaidPrice, rhs.effectivePaidPrice) {
                case let (l?, r?) where l != r: return l > r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return defaultTieBreak(lhs, rhs)
                }
            }

        case .priceLowToHigh:
            sortedByOrder = books.sorted { lhs, rhs in
                switch (lhs.effectivePaidPrice, rhs.effectivePaidPrice) {
                case let (l?, r?) where l != r: return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return defaultTieBreak(lhs, rhs)
                }
            }

        case .authorAZ:
            let authorMap = AuthorNormalizer.canonicalMap(for: books.map(\.author))
            sortedByOrder = books.sorted { lhs, rhs in
                let la = AuthorNormalizer.canonicalName(lhs.author, using: authorMap)
                let ra = AuthorNormalizer.canonicalName(rhs.author, using: authorMap)
                if la.isEmpty != ra.isEmpty { return !la.isEmpty }
                if la != ra { return la.localizedStandardCompare(ra) == .orderedAscending }
                return defaultTieBreak(lhs, rhs)
            }

        case .publisherAZ:
            sortedByOrder = books.sorted { lhs, rhs in
                if lhs.publisher.isEmpty != rhs.publisher.isEmpty { return !lhs.publisher.isEmpty }
                if lhs.publisher != rhs.publisher {
                    return lhs.publisher.localizedStandardCompare(rhs.publisher) == .orderedAscending
                }
                return defaultTieBreak(lhs, rhs)
            }

        case .seriesVolumeCountDesc:
            var counts: [SeriesKey: Int] = [:]
            for book in books {
                let k = keyMap[book.seriesKey] ?? book.seriesKey
                counts[k, default: 0] += 1
            }
            sortedByOrder = books.sorted { lhs, rhs in
                let lk = keyMap[lhs.seriesKey] ?? lhs.seriesKey
                let rk = keyMap[rhs.seriesKey] ?? rhs.seriesKey
                let lc = counts[lk] ?? 0
                let rc = counts[rk] ?? 0
                if lc != rc { return lc > rc }
                return defaultTieBreak(lhs, rhs)
            }
        }

        // 置頂書籍永遠浮在最上方（維持各自的排序相對順序）
        let pinned = sortedByOrder.filter(\.isPinned)
        if pinned.isEmpty { return sortedByOrder }
        return pinned + sortedByOrder.filter { !$0.isPinned }
    }

    public static func areInIncreasingOrder(_ lhs: Book, _ rhs: Book) -> Bool {
        if lhs.seriesKey != rhs.seriesKey {
            return lhs.seriesKey < rhs.seriesKey
        }
        if lhs.volumeSortKey != rhs.volumeSortKey {
            return lhs.volumeSortKey < rhs.volumeSortKey
        }
        let lhsEd = lhs.edition ?? ""
        let rhsEd = rhs.edition ?? ""
        if lhsEd != rhsEd {
            return lhsEd.localizedStandardCompare(rhsEd) == .orderedAscending
        }
        return lhs.isbn < rhs.isbn
    }

    /// 針對搜尋結果（BookLookupResult）同樣維持集數由小到大排序。
    public static func sortLookupResults(_ results: [BookLookupResult]) -> [BookLookupResult] {
        results.sorted { lhs, rhs in
            if lhs.seriesKey != rhs.seriesKey {
                return lhs.seriesKey < rhs.seriesKey
            }
            if lhs.volumeSortKey != rhs.volumeSortKey {
                return lhs.volumeSortKey < rhs.volumeSortKey
            }
            return lhs.isbn < rhs.isbn
        }
    }

    /// 依合併後之 `SeriesKey(series, kind)` 分組；組內維持集數由小到大，系列本身依 `order` 排序。
    public static func groupBySeries(_ books: [Book], order: LibrarySortOrder = .seriesDefault) -> [SeriesGroup] {
        let keyMap = canonicalSeriesKeyMap(for: books)
        let sorted = sort(books, by: .seriesDefault)
        var buckets: [SeriesKey: [Book]] = [:]
        var kindsBySeriesName: [String: Set<BookKind>] = [:]

        for book in sorted {
            let resolvedKey = keyMap[book.seriesKey] ?? book.seriesKey
            buckets[resolvedKey, default: []].append(book)
            if resolvedKey.kind.isKnown {
                kindsBySeriesName[resolvedKey.series, default: []].insert(resolvedKey.kind)
            }
        }

        let groups: [SeriesGroup] = buckets.keys.sorted().map { key in
            let siblingKinds = kindsBySeriesName[key.series] ?? []
            let hasSiblingKind = siblingKinds.count > 1
            let title = key.displayTitle(alwaysShowKind: key.kind.isKnown && hasSiblingKind, hasSiblingKind: hasSiblingKind)
            return SeriesGroup(
                key: key,
                displayTitle: title,
                books: buckets[key] ?? []
            )
        }

        let orderedGroups: [SeriesGroup]
        switch order {
        case .seriesDefault:
            orderedGroups = groups
        case .addedNewest:
            orderedGroups = groups.sorted { lhs, rhs in
                let ld = lhs.books.map(\.createdAt).max() ?? .distantPast
                let rd = rhs.books.map(\.createdAt).max() ?? .distantPast
                return ld != rd ? ld > rd : lhs.key < rhs.key
            }
        case .addedOldest:
            orderedGroups = groups.sorted { lhs, rhs in
                let ld = lhs.books.map(\.createdAt).min() ?? .distantFuture
                let rd = rhs.books.map(\.createdAt).min() ?? .distantFuture
                return ld != rd ? ld < rd : lhs.key < rhs.key
            }
        case .publishedNewest:
            orderedGroups = groups.sorted { lhs, rhs in
                let ly = lhs.books.compactMap(\.publishedYear).max()
                let ry = rhs.books.compactMap(\.publishedYear).max()
                switch (ly, ry) {
                case let (l?, r?) where l != r: return l > r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return lhs.key < rhs.key
                }
            }
        case .publishedOldest:
            orderedGroups = groups.sorted { lhs, rhs in
                let ly = lhs.books.compactMap(\.publishedYear).min()
                let ry = rhs.books.compactMap(\.publishedYear).min()
                switch (ly, ry) {
                case let (l?, r?) where l != r: return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return lhs.key < rhs.key
                }
            }
        case .priceHighToLow:
            orderedGroups = groups.sorted { lhs, rhs in
                let lp = lhs.books.compactMap(\.effectivePaidPrice).reduce(0, +)
                let rp = rhs.books.compactMap(\.effectivePaidPrice).reduce(0, +)
                return lp != rp ? lp > rp : lhs.key < rhs.key
            }
        case .priceLowToHigh:
            orderedGroups = groups.sorted { lhs, rhs in
                let lp = lhs.books.compactMap(\.effectivePaidPrice).reduce(0, +)
                let rp = rhs.books.compactMap(\.effectivePaidPrice).reduce(0, +)
                return lp != rp ? lp < rp : lhs.key < rhs.key
            }
        case .authorAZ:
            orderedGroups = groups.sorted { lhs, rhs in
                let la = lhs.books.first(where: { !$0.author.isEmpty })?.author ?? ""
                let ra = rhs.books.first(where: { !$0.author.isEmpty })?.author ?? ""
                if la.isEmpty != ra.isEmpty { return !la.isEmpty }
                if la != ra { return la.localizedStandardCompare(ra) == .orderedAscending }
                return lhs.key < rhs.key
            }
        case .publisherAZ:
            orderedGroups = groups.sorted { lhs, rhs in
                let lp = lhs.books.first(where: { !$0.publisher.isEmpty })?.publisher ?? ""
                let rp = rhs.books.first(where: { !$0.publisher.isEmpty })?.publisher ?? ""
                if lp.isEmpty != rp.isEmpty { return !lp.isEmpty }
                if lp != rp { return lp.localizedStandardCompare(rp) == .orderedAscending }
                return lhs.key < rhs.key
            }
        case .seriesVolumeCountDesc:
            orderedGroups = groups.sorted { lhs, rhs in
                lhs.count != rhs.count ? lhs.count > rhs.count : lhs.key < rhs.key
            }
        }

        // 含有置頂書籍的系列優先置頂
        let pinnedGroups = orderedGroups.filter { $0.books.contains(where: \.isPinned) }
        if pinnedGroups.isEmpty { return orderedGroups }
        return pinnedGroups + orderedGroups.filter { !$0.books.contains(where: \.isPinned) }
    }
}
