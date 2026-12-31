import Foundation

/// 規格 1.4 全域「集數最小優先」排序與系列分組工具。
/// - 永遠固定以系列 + 類型 + 集數由小到大排序（1 → 2 → ... → 10）。
/// - 同名小說與漫畫永遠分為不同系列。
public struct SeriesGroup: Identifiable, Hashable, Sendable {
    public let key: SeriesKey
    public let displayTitle: String
    public let books: [Book]

    public var id: String { "\(key.series)|\(key.kind.rawValue)" }
    public var count: Int { books.count }
}

public enum VolumeSorter {
    /// 全域排序：系列 → 類型 → 集數由小到大 → 版本 → ISBN。
    public static func sort(_ books: [Book]) -> [Book] {
        books.sorted(by: areInIncreasingOrder)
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

    /// 依 `SeriesKey(series, kind)` 分組；同名小說與漫畫顯示如 `安達與島村(小說)`、`安達與島村(漫畫)`。
    public static func groupBySeries(_ books: [Book]) -> [SeriesGroup] {
        let sorted = sort(books)
        var buckets: [SeriesKey: [Book]] = [:]
        var kindsBySeriesName: [String: Set<BookKind>] = [:]

        for book in sorted {
            buckets[book.seriesKey, default: []].append(book)
            if book.kind.isKnown {
                kindsBySeriesName[book.seriesKey.series, default: []].insert(book.kind)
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
