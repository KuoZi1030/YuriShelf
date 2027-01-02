import Foundation

/// 規格 4.1 來源四：台灣角川官網（`www.kadokawa.com.tw/products/<isbn>`）
/// 主力補抓台灣角川出版書籍的高清封面與官方原價定價。
public struct KadokawaScraper: Sendable {
    private let http: HTTPClientProtocol

    public init(http: HTTPClientProtocol) {
        self.http = http
    }

    public func lookup(isbn: String) async -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard !digits.isEmpty,
              let url = URL(string: "https://www.kadokawa.com.tw/products/\(digits)") else {
            return nil
        }
        guard let resp = try? await http.get(url: url), resp.statusCode == 200 else {
            return nil
        }
        return Self.parseProductPage(html: resp.utf8String, isbn: digits)
    }

    public static func parseProductPage(html: String, isbn: String) -> BookLookupResult? {
        let ogTitle = HTMLParsingHelper.firstMatch(pattern: #"property=["']og:title["'][^>]*content=["']([^"']+)["']"#, in: html)
        let ogImageRaw = HTMLParsingHelper.firstMatch(pattern: #"property=["']og:image["'][^>]*content=["']([^"']+)["']"#, in: html)
        let ogImage = ogImageRaw.map { TitleNormalizer.decodeBasicHTMLEntities($0) }

        let jsonLDBlocks = HTMLParsingHelper.allMatches(
            pattern: #"<script[^>]*type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>"#,
            in: html
        )

        var productDict: [String: Any]?
        var breadcrumbNames: [String] = []
        for block in jsonLDBlocks {
            guard let data = block.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            let typeStr = "\(json["@type"] ?? "")"
            if typeStr.contains("Product") {
                productDict = json
            } else if typeStr.contains("BreadcrumbList"), let items = json["itemListElement"] as? [[String: Any]] {
                breadcrumbNames = items.compactMap { $0["name"] as? String }
            }
        }

        let rawTitle = (productDict?["name"] as? String) ?? ogTitle ?? ""
        let trimmedTitle = TitleNormalizer.decodeBasicHTMLEntities(rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, trimmedTitle != "台灣角川" else { return nil }

        let rawDesc = (productDict?["description"] as? String).map { HTMLParsingHelper.stripHTMLTags($0) }

        // 嘗試從台灣角川【作者介紹】中擷取作者
        var author = ""
        if let rawDesc,
           let matched = HTMLParsingHelper.firstMatch(pattern: #"作者[：:]\s*([^\n\r。，,（(]+)"#, in: rawDesc) {
            author = AuthorNormalizer.clean(matched)
        }

        var regularPrice: Int?
        if let offers = productDict?["offers"] as? [String: Any] {
            if let num = offers["price"] as? Double, num > 0 {
                regularPrice = Int(num.rounded())
            } else if let str = offers["price"] as? String, let num = Double(str), num > 0 {
                regularPrice = Int(num.rounded())
            }
        }

        let categoryHint = breadcrumbNames.joined(separator: " / ")
        let parsed = TitleNormalizer.parse(
            rawTitle: trimmedTitle,
            categoryHint: categoryHint,
            authorHint: author,
            publisherHint: "台灣角川"
        )

        let cover = HTMLParsingHelper.isPlaceholderCoverURL(ogImage) ? nil : ogImage

        var publishedYear: Int?
        if let dp = productDict?["datePublished"] as? String,
           let yStr = HTMLParsingHelper.firstMatch(pattern: #"(19\d{2}|20\d{2})"#, in: dp),
           let y = Int(yStr), (1950...2100).contains(y) {
            publishedYear = y
        } else if let desc = rawDesc,
                  let yStr = HTMLParsingHelper.firstMatch(pattern: #"(?:出版|上市|發售)日(?:期)?[\s\S]{0,24}?(19\d{2}|20\d{2})"#, in: desc),
                  let y = Int(yStr), (1950...2100).contains(y) {
            publishedYear = y
        } else if let yStr = HTMLParsingHelper.firstMatch(pattern: #"(?:出版|上市|發售)日(?:期)?[\s\S]{0,40}?(19\d{2}|20\d{2})"#, in: html),
                  let y = Int(yStr), (1950...2100).contains(y) {
            publishedYear = y
        }

        return BookLookupResult(
            isbn: ISBNUtility.digitsOnly(isbn),
            found: true,
            title: parsed.title,
            series: parsed.series,
            volume: parsed.volume,
            author: author,
            publisher: "台灣角川",
            edition: parsed.edition,
            kind: parsed.kind,
            coverURL: cover,
            description: rawDesc,
            descriptionSource: rawDesc != nil ? "台灣角川" : nil,
            price: regularPrice,
            priceNote: nil,
            publishedYear: publishedYear,
            source: "台灣角川",
            sourceLanguage: .taiwan
        )
    }
}
