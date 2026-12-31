import Foundation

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

    /// 全域排序：主系列 → 類型 → 集數由小到大 → 版本 → ISBN。
    public static func sort(_ books: [Book]) -> [Book] {
        let keyMap = canonicalSeriesKeyMap(for: books)
        return books.sorted { lhs, rhs in
            let lKey = keyMap[lhs.seriesKey] ?? lhs.seriesKey
            let rKey = keyMap[rhs.seriesKey] ?? rhs.seriesKey
            if lKey != rKey {
                return lKey < rKey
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

    /// 依合併後之 `SeriesKey(series, kind)` 分組；同名小說與漫畫顯示如 `安達與島村(小說)`、`安達與島村(漫畫)`。
    public static func groupBySeries(_ books: [Book]) -> [SeriesGroup] {
        let keyMap = canonicalSeriesKeyMap(for: books)
        let sorted = sort(books)
        var buckets: [SeriesKey: [Book]] = [:]
        var kindsBySeriesName: [String: Set<BookKind>] = [:]

        for book in sorted {
            let resolvedKey = keyMap[book.seriesKey] ?? book.seriesKey
            buckets[resolvedKey, default: []].append(book)
            if resolvedKey.kind.isKnown {
                kindsBySeriesName[resolvedKey.series, default: []].insert(resolvedKey.kind)
            }
        }

        return buckets.keys.sorted().map { key in
            let siblingKinds = kindsBySeriesName[key.series] ?? []
            let hasSiblingKind = siblingKinds.count > 1
            let title = key.displayTitle(alwaysShowKind: key.kind.isKnown && hasSiblingKind, hasSiblingKind: hasSiblingKind)
            return SeriesGroup(
                key: key,
                displayTitle: title,
                books: buckets[key] ?? []
            )
        }
    }
}
