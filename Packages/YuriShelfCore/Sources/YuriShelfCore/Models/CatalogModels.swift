import Foundation

/// 系列最新集數快取（對應規格書 3.2 `series_latest`）。
/// 以 `series` + `kind` 為複合鍵；查無結果的系列不可寫入。
public struct SeriesLatest: Identifiable, Codable, Hashable, Sendable {
    public var series: String
    public var kind: BookKind
    public var latestVolume: Int
    public var source: String
    public var checkedAt: Date

    public var id: String {
        "\(series)|\(kind.rawValue)"
    }

    public var seriesKey: SeriesKey {
        let canonical = TitleNormalizer.canonicalSeriesForGrouping(series)
        return SeriesKey(series: canonical.isEmpty ? series : canonical, kind: kind)
    }

    public init(
        series: String,
        kind: BookKind,
        latestVolume: Int,
        source: String,
        checkedAt: Date = Date()
    ) {
        self.series = EbookCleaner.clean(series)
        self.kind = kind
        self.latestVolume = latestVolume
        self.source = source
        self.checkedAt = checkedAt
    }
}

/// 市面百合作品清單（對應規格書 3.3 `discover_items`）。
public struct DiscoverItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var series: String
    public var author: String
    public var publisher: String
    public var kind: BookKind
    public var latestVolume: Int?
    public var volumeLabel: String?
    public var price: Int?
    public var coverURL: String?
    public var source: String
    public var description: String?
    public var isbn: String?
    public var dataDate: String

    public var seriesKey: SeriesKey {
        let base = series.isEmpty ? title : series
        let canonical = TitleNormalizer.canonicalSeriesForGrouping(base)
        return SeriesKey(series: canonical.isEmpty ? base : canonical, kind: kind)
    }

    public init(
        id: String,
        title: String,
        series: String? = nil,
        author: String = "",
        publisher: String = "",
        kind: BookKind = .unknown,
        latestVolume: Int? = nil,
        volumeLabel: String? = nil,
        price: Int? = nil,
        coverURL: String? = nil,
        source: String = "",
        description: String? = nil,
        isbn: String? = nil,
        dataDate: String = ""
    ) {
        let cleaned = EbookCleaner.clean(title)
        self.id = id
        self.title = cleaned
        self.series = EbookCleaner.clean(series ?? cleaned)
        self.author = AuthorNormalizer.clean(author)
        self.publisher = publisher.trimmingCharacters(in: .whitespacesAndNewlines)
        self.kind = kind
        self.latestVolume = latestVolume
        self.volumeLabel = volumeLabel
        self.price = price
        self.coverURL = coverURL
        self.source = source
        self.description = description
        self.isbn = isbn.map { ISBNUtility.digitsOnly($0) }
        self.dataDate = dataDate
    }
}

/// 查詢結果的語言來源標示（規格 4.1：命中 Open Library / Google Books 須標示為外國來源）。
public enum SourceLanguage: Codable, Hashable, Sendable {
    case taiwan
    case foreign(String)

    public var isForeign: Bool {
        if case .foreign = self { return true }
        return false
    }

    public var badgeLabel: String? {
        switch self {
        case .taiwan:
            return nil
        case .foreign(let label):
            return label.isEmpty ? "外國來源" : "外國來源（\(label)）"
        }
    }
}

/// ISBN 查詢與目錄搜尋的統一回傳模型。
public struct BookLookupResult: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(isbn)|\(title)|\(volume)|\(source)" }
    public var isbn: String
    public var found: Bool
    public var title: String
    public var series: String
    public var volume: String
    public var author: String
    public var publisher: String
    public var edition: String?
    public var kind: BookKind
    public var coverURL: String?
    public var description: String?
    public var descriptionSource: String?
    public var price: Int?
    public var priceNote: String?
    public var publishedYear: Int?
    public var source: String
    public var sourceLanguage: SourceLanguage
    public var isAlreadyOwned: Bool

    public init(
        isbn: String,
        found: Bool,
        title: String = "",
        series: String = "",
        volume: String = "",
        author: String = "",
        publisher: String = "",
        edition: String? = nil,
        kind: BookKind = .unknown,
        coverURL: String? = nil,
        description: String? = nil,
        descriptionSource: String? = nil,
        price: Int? = nil,
        priceNote: String? = nil,
        publishedYear: Int? = nil,
        source: String = "",
        sourceLanguage: SourceLanguage = .taiwan,
        isAlreadyOwned: Bool = false
    ) {
        self.isbn = ISBNUtility.digitsOnly(isbn)
        self.found = found
        self.title = EbookCleaner.clean(title)
        self.series = EbookCleaner.clean(series.isEmpty ? title : series)
        self.volume = volume.trimmingCharacters(in: .whitespacesAndNewlines)
        self.author = AuthorNormalizer.clean(author)
        self.publisher = publisher.trimmingCharacters(in: .whitespacesAndNewlines)
        self.edition = edition
        self.kind = kind
        self.coverURL = coverURL
        self.description = description
        self.descriptionSource = descriptionSource
        self.price = price
        self.priceNote = priceNote
        self.publishedYear = publishedYear
        self.source = source
        self.sourceLanguage = sourceLanguage
        self.isAlreadyOwned = isAlreadyOwned
    }

    public var displayTitleWithVolume: String {
        if volume.isEmpty { return title }
        return "\(title) \(volume)"
    }

    public var seriesKey: SeriesKey {
        let base = series.isEmpty ? title : series
        let canonical = TitleNormalizer.canonicalSeriesForGrouping(base)
        return SeriesKey(series: canonical.isEmpty ? base : canonical, kind: kind)
    }

    public var volumeSortKey: VolumeSortKey {
        VolumeSortKey(volume: volume)
    }

    public func toBook() -> Book {
        Book(
            title: title,
            series: series.isEmpty ? title : series,
            volume: volume,
            author: author,
            publisher: publisher,
            edition: edition,
            isbn: isbn,
            kind: kind,
            coverPath: nil,
            coverURL: coverURL,
            description: description,
            descriptionSource: descriptionSource,
            price: price,
            priceNote: priceNote,
            publishedYear: publishedYear
        )
    }

    public static func notFound(isbn: String) -> BookLookupResult {
        BookLookupResult(
            isbn: ISBNUtility.digitsOnly(isbn),
            found: false,
            source: "",
            sourceLanguage: .taiwan
        )
    }
}
