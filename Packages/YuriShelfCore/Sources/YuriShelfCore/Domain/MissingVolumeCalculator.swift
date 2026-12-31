import Foundation

/// 單一缺集區間（例如 1...3 顯示「缺第 1-3 集」，2...2 顯示「缺第 2 集」）。
public struct MissingVolumeRange: Hashable, Codable, Sendable {
    public let start: Int
    public let end: Int

    public init(start: Int, end: Int) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    public var label: String {
        if start == end {
            return "缺第 \(start) 集"
        }
        return "缺第 \(start)-\(end) 集"
    }

    public var volumes: [Int] {
        Array(start...end)
    }
}

/// 待買分頁「缺集優先」項目。
public struct MissingSeriesItem: Identifiable, Hashable, Sendable {
    public let seriesKey: SeriesKey
    public let displaySeriesTitle: String
    public let ownedVolumes: [Int]
    public let missingVolumes: [Int]
    public let missingRanges: [MissingVolumeRange]
    public let latestPublishedVolume: Int?
    public let lowestMissingVolume: Int
    /// 若已透過 `findVolume` 查到第一本缺集的書目資訊，附於此處供顯示封面、定價、出版社與 ISBN。
    public var primaryMissingDetail: BookLookupResult?
    /// 參考已擁有書籍中的出版社／作者資訊（在尚未查詢前供展示）。
    public let referenceAuthor: String
    public let referencePublisher: String
    public let referenceCoverPath: String?
    public let referenceCoverURL: String?

    public var id: String { "\(seriesKey.series)|\(seriesKey.kind.rawValue)" }

    public var missingSummaryLabel: String {
        missingRanges.map(\.label).joined(separator: "、")
    }
}

/// 規格 5.5 缺集計算引擎：
/// - 以 `series + kind` 分離計算（小說與漫畫絕不混淆）。
/// - 計算範圍：`1 ... max(最大已擁有數字集數, series_latest?.latestVolume ?? 0)`。
/// - 僅有第 1 集且無更高已出版集數 → 不提示；全套齊全 → 不提示；非數字集數（上／下）不誤判。
/// - 連續缺集合併為區間（如 `缺第 1-3 集`）。
/// - 結果依**缺少的最小集數由小到大**排序，再依系列名排序。
public enum MissingVolumeCalculator {
    public static func calculate(
        books: [Book],
        seriesLatest: [SeriesLatest],
        detailsBySeriesAndVolume: [String: BookLookupResult] = [:]
    ) -> [MissingSeriesItem] {
        let groups = VolumeSorter.groupBySeries(books)
        let latestMap: [SeriesKey: SeriesLatest] = Dictionary(
            seriesLatest.map { ($0.seriesKey, $0) },
            uniquingKeysWith: { lhs, rhs in lhs.checkedAt >= rhs.checkedAt ? lhs : rhs }
        )

        var results: [MissingSeriesItem] = []

        for group in groups {
            let ownedInts = Set(group.books.compactMap(\.numericVolume)).sorted()
            let latestEntry = latestMap[group.key]

            // 若此系列完全沒有數字集數（例如只有「上」「下」集），不可誤判缺第 1 集！
            guard let maxOwned = ownedInts.max() else {
                continue
            }

            let upperBound = max(maxOwned, latestEntry?.latestVolume ?? 0)
            // 僅有第 1 集且無後續已出版集數，不提示缺集
            guard upperBound > 1 else {
                continue
            }

            let ownedSet = Set(ownedInts)
            let missing = (1...upperBound).filter { !ownedSet.contains($0) }
            guard let lowestMissing = missing.first else {
                continue
            }

            let ranges = compressRanges(missing)
            let firstBook = group.books.first
            let detailKey = "\(group.key.series)|\(group.key.kind.rawValue)|\(lowestMissing)"

            results.append(MissingSeriesItem(
                seriesKey: group.key,
                displaySeriesTitle: group.displayTitle,
                ownedVolumes: ownedInts,
                missingVolumes: missing,
                missingRanges: ranges,
                latestPublishedVolume: latestEntry?.latestVolume,
                lowestMissingVolume: lowestMissing,
                primaryMissingDetail: detailsBySeriesAndVolume[detailKey],
                referenceAuthor: firstBook?.author ?? "",
                referencePublisher: firstBook?.publisher ?? "",
                referenceCoverPath: firstBook?.coverPath,
                referenceCoverURL: firstBook?.coverURL
            ))
        }

        return results.sorted { lhs, rhs in
            if lhs.lowestMissingVolume != rhs.lowestMissingVolume {
                return lhs.lowestMissingVolume < rhs.lowestMissingVolume
            }
            return lhs.seriesKey < rhs.seriesKey
        }
    }

    public static func compressRanges(_ sortedVolumes: [Int]) -> [MissingVolumeRange] {
        guard let first = sortedVolumes.first else { return [] }
        var ranges: [MissingVolumeRange] = []
        var start = first
        var prev = first

        for vol in sortedVolumes.dropFirst() {
            if vol == prev + 1 {
                prev = vol
            } else {
                ranges.append(MissingVolumeRange(start: start, end: prev))
                start = vol
                prev = vol
            }
        }
        ranges.append(MissingVolumeRange(start: start, end: prev))
        return ranges
    }
}
