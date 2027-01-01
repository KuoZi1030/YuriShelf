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
    public var paidPrice: Int?
    public var priceNote: String?
    public var publishedYear: Int?
    public var purchaseChannel: String?
    public var purchaseDate: Date?
    public var tags: [String]
    public var isPinned: Bool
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
        paidPrice: Int? = nil,
        priceNote: String? = nil,
        publishedYear: Int? = nil,
        purchaseChannel: String? = nil,
        purchaseDate: Date? = nil,
        tags: [String] = [],
        isPinned: Bool = false,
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
        self.paidPrice = (paidPrice ?? -1) >= 0 ? paidPrice : nil
        let trimmedPriceNote = priceNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.priceNote = (trimmedPriceNote?.isEmpty == false) ? trimmedPriceNote : nil
        if let year = publishedYear, (1950...2100).contains(year) {
            self.publishedYear = year
        } else {
            self.publishedYear = nil
        }
        let trimmedChannel = purchaseChannel?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.purchaseChannel = (trimmedChannel?.isEmpty == false) ? trimmedChannel : nil
        self.purchaseDate = purchaseDate
        self.tags = Self.normalizeTags(tags)
        self.isPinned = isPinned
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = (trimmedNotes?.isEmpty == false) ? trimmedNotes : nil
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, series, volume, author, publisher, edition, isbn, kind
        case coverPath, coverURL, description, descriptionSource
        case price, paidPrice, priceNote, publishedYear, purchaseChannel, purchaseDate, tags, isPinned
        case notes, createdAt, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        series = try c.decode(String.self, forKey: .series)
        volume = try c.decodeIfPresent(String.self, forKey: .volume) ?? ""
        author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        publisher = try c.decodeIfPresent(String.self, forKey: .publisher) ?? ""
        edition = try c.decodeIfPresent(String.self, forKey: .edition)
        isbn = try c.decodeIfPresent(String.self, forKey: .isbn) ?? ""
        kind = try c.decodeIfPresent(BookKind.self, forKey: .kind) ?? .unknown
        coverPath = try c.decodeIfPresent(String.self, forKey: .coverPath)
        coverURL = try c.decodeIfPresent(String.self, forKey: .coverURL)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        descriptionSource = try c.decodeIfPresent(String.self, forKey: .descriptionSource)
        price = try c.decodeIfPresent(Int.self, forKey: .price)
        paidPrice = try c.decodeIfPresent(Int.self, forKey: .paidPrice)
        priceNote = try c.decodeIfPresent(String.self, forKey: .priceNote)
        publishedYear = try c.decodeIfPresent(Int.self, forKey: .publishedYear)
        purchaseChannel = try c.decodeIfPresent(String.self, forKey: .purchaseChannel)
        purchaseDate = try c.decodeIfPresent(Date.self, forKey: .purchaseDate)
        tags = Self.normalizeTags(try c.decodeIfPresent([String].self, forKey: .tags) ?? [])
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public static func normalizeTags(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in raw {
            let trimmed = item
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "#＃"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                out.append(trimmed)
            }
        }
        return out
    }

    /// 實際支出價格：有填實付價就用實付價，否則回退定價。
    public var effectivePaidPrice: Int? {
        paidPrice ?? price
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
