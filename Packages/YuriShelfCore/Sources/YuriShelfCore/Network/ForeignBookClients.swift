import Foundation

/// 規格 4.1 來源五：Open Library / Google Books（外文書備援；命中必標 `sourceLanguage = .foreign(...)`）。
public struct OpenLibraryClient: Sendable {
    private let http: HTTPClientProtocol

    public init(http: HTTPClientProtocol) {
        self.http = http
    }

    public func lookup(isbn: String) async -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard !digits.isEmpty,
              let url = URL(string: "https://openlibrary.org/api/books?bibkeys=ISBN:\(digits)&format=json&jscmd=data") else {
            return nil
        }
        guard let resp = try? await http.get(url: url, headers: ["Accept": "application/json"]),
              resp.statusCode == 200 else {
            return nil
        }
        return Self.parseResponse(data: resp.data, isbn: digits)
    }

    public static func parseResponse(data: Data, isbn: String) -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = root["ISBN:\(digits)"] as? [String: Any],
              let rawTitle = entry["title"] as? String,
              !rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let authors = (entry["authors"] as? [[String: Any]])?
            .compactMap { $0["name"] as? String }
            .joined(separator: " / ") ?? ""

        let publisher = (entry["publishers"] as? [[String: Any]])?
            .compactMap { $0["name"] as? String }
            .first ?? ""

        let subjects = (entry["subjects"] as? [[String: Any]])?
            .compactMap { $0["name"] as? String }
            .joined(separator: " ") ?? ""

        let coverObj = entry["cover"] as? [String: Any]
        let coverURL = (coverObj?["large"] as? String)
            ?? (coverObj?["medium"] as? String)
            ?? (coverObj?["small"] as? String)

        let parsed = TitleNormalizer.parse(rawTitle: rawTitle, categoryHint: subjects, authorHint: authors, publisherHint: publisher)
        let publishedYear: Int? = (entry["publish_date"] as? String)
            .flatMap { HTMLParsingHelper.firstMatch(pattern: #"(19\d{2}|20\d{2})"#, in: $0) }
            .flatMap(Int.init)
            .flatMap { (1950...2100).contains($0) ? $0 : nil }

        return BookLookupResult(
            isbn: digits,
            found: true,
            title: parsed.title,
            series: parsed.series,
            volume: parsed.volume,
            author: AuthorNormalizer.clean(authors),
            publisher: publisher,
            edition: parsed.edition,
            kind: parsed.kind,
            coverURL: coverURL,
            description: nil,
            descriptionSource: nil,
            price: nil,
            priceNote: nil,
            publishedYear: publishedYear,
            source: "Open Library",
            sourceLanguage: .foreign("Open Library")
        )
    }
}

public struct GoogleBooksClient: Sendable {
    private let http: HTTPClientProtocol

    public init(http: HTTPClientProtocol) {
        self.http = http
    }

    public func lookup(isbn: String) async -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard !digits.isEmpty,
              let url = URL(string: "https://www.googleapis.com/books/v1/volumes?q=isbn:\(digits)") else {
            return nil
        }
        guard let resp = try? await http.get(url: url, headers: ["Accept": "application/json"]),
              resp.statusCode == 200 else {
            return nil
        }
        return Self.parseResponse(data: resp.data, isbn: digits)
    }

    public static func parseResponse(data: Data, isbn: String) -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["items"] as? [[String: Any]],
              let first = items.first,
              let info = first["volumeInfo"] as? [String: Any],
              let rawTitle = info["title"] as? String,
              !rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        // 確認業界識別碼包含該 ISBN，避免 Google Books 模糊搜尋誤中其他書
        let identifiers = (info["industryIdentifiers"] as? [[String: Any]])?
            .compactMap { $0["identifier"] as? String }
            .map { ISBNUtility.digitsOnly($0) } ?? []
        if !identifiers.isEmpty && !identifiers.contains(digits) {
            return nil
        }

        let authors = (info["authors"] as? [String])?.joined(separator: " / ") ?? ""
        let publisher = (info["publisher"] as? String) ?? ""
        let categories = (info["categories"] as? [String])?.joined(separator: " ") ?? ""
        let desc = (info["description"] as? String).map { HTMLParsingHelper.stripHTMLTags($0) }
        let imgLinks = info["imageLinks"] as? [String: Any]
        var coverURL = (imgLinks?["thumbnail"] as? String) ?? (imgLinks?["smallThumbnail"] as? String)
        if let c = coverURL, c.hasPrefix("http://") {
            coverURL = "https://" + c.dropFirst("http://".count)
        }

        let parsed = TitleNormalizer.parse(rawTitle: rawTitle, categoryHint: categories, authorHint: authors, publisherHint: publisher)
        let lang = (info["language"] as? String) ?? ""
        let sourceLabel = lang.isEmpty ? "Google Books" : "Google Books (\(lang))"
        let publishedYear: Int? = (info["publishedDate"] as? String)
            .flatMap { HTMLParsingHelper.firstMatch(pattern: #"(19\d{2}|20\d{2})"#, in: $0) }
            .flatMap(Int.init)
            .flatMap { (1950...2100).contains($0) ? $0 : nil }

        return BookLookupResult(
            isbn: digits,
            found: true,
            title: parsed.title,
            series: parsed.series,
            volume: parsed.volume,
            author: AuthorNormalizer.clean(authors),
            publisher: publisher,
            edition: parsed.edition,
            kind: parsed.kind,
            coverURL: coverURL,
            description: desc,
            descriptionSource: desc != nil ? "Google Books" : nil,
            price: nil,
            priceNote: nil,
            publishedYear: publishedYear,
            source: "Google Books",
            sourceLanguage: .foreign(sourceLabel)
        )
    }
}
