import Foundation

/// 書籍主表模型（對應規格書 3.1 `books`）。
/// 硬性規則：僅管理擁有的書，不設任何閱讀／預購／想買狀態欄位。
public struct Book: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var series: String
    public var volume: String
    public var author: String
    public var publisher: String
    public var edition: String?
    public var isbn: String
    public var kind: BookKind
    public var coverPath: String?
    public var coverURL: String?
    public var description: String?
    public var descriptionSource: String?
    public var price: Int?
    public var priceNote: String?
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        series: String? = nil,
        volume: String = "",
        author: String = "",
        publisher: String = "",
        edition: String? = nil,
        isbn: String = "",
        kind: BookKind = .unknown,
        coverPath: String? = nil,
        coverURL: String? = nil,
        description: String? = nil,
        descriptionSource: String? = nil,
        price: Int? = nil,
        priceNote: String? = nil,
        notes: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        allowEmptySeries: Bool = false
    ) {
        let cleanedTitle = EbookCleaner.clean(title)
        let resolvedSeries: String
        if let rawSeries = series {
            let cleanedSeries = EbookCleaner.clean(rawSeries)
            resolvedSeries = (cleanedSeries.isEmpty && !allowEmptySeries) ? cleanedTitle : cleanedSeries
        } else {
            resolvedSeries = cleanedTitle
        }
        self.id = id
        self.title = cleanedTitle
        self.series = resolvedSeries
        self.volume = volume.trimmingCharacters(in: .whitespacesAndNewlines)
        self.author = AuthorNormalizer.clean(author)
        self.publisher = publisher.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEdition = edition?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.edition = (trimmedEdition?.isEmpty == false) ? trimmedEdition : nil
        self.isbn = ISBNUtility.digitsOnly(isbn)
        self.kind = kind
        self.coverPath = coverPath
        self.coverURL = coverURL
        let trimmedDesc = description?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.description = (trimmedDesc?.isEmpty == false) ? trimmedDesc : nil
        let trimmedDescSource = descriptionSource?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.descriptionSource = (trimmedDescSource?.isEmpty == false) ? trimmedDescSource : nil
        self.price = (price ?? 0) > 0 ? price : nil
        let trimmedPriceNote = priceNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.priceNote = (trimmedPriceNote?.isEmpty == false) ? trimmedPriceNote : nil
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = (trimmedNotes?.isEmpty == false) ? trimmedNotes : nil
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 規格 5.1：書名直接接集數數字（如「上伊那牡丹，醉姿如百合 4」），不另起一行寫「第4集」。
    public var displayTitleWithVolume: String {
        if volume.isEmpty {
            return title
        }
        return "\(title) \(volume)"
    }

    /// 次行資訊：`作者・出版社・版本`
    public var subtitleLine: String {
        var parts: [String] = []
        if !author.isEmpty { parts.append(author) }
        if !publisher.isEmpty { parts.append(publisher) }
        if let edition, !edition.isEmpty { parts.append(edition) }
        return parts.joined(separator: "・")
    }

    public var seriesKey: SeriesKey {
        let base = series.isEmpty ? title : series
        let canonical = TitleNormalizer.canonicalSeriesForGrouping(base)
        return SeriesKey(series: canonical.isEmpty ? base : canonical, kind: kind)
    }

    public var volumeSortKey: VolumeSortKey {
        VolumeSortKey(volume: volume)
    }

    public var numericVolume: Int? {
        volumeSortKey.integerVolume
    }
}
