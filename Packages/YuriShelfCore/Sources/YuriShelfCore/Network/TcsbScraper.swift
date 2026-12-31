import Foundation

/// 規格 4.1 來源一：墊腳石購物網（`www.tcsb.com.tw`）
/// 主力抓取封面與定價（Regular Price，嚴格不取折扣後售價）。
public struct TcsbScraper: Sendable {
    private let http: HTTPClientProtocol

    public init(http: HTTPClientProtocol) {
        self.http = http
    }

    private struct APIResponse: Decodable {
        let data: [ProductItem]
    }

    private struct ProductItem: Decodable {
        let id: Int?
        let sku: String?
        let name: String?
        let url_key: String?
        let description: String?
        let product_description: String?
        let base_image: BaseImage?
        let prices: Prices?

        struct BaseImage: Decodable {
            let small_image_url: String?
            let medium_image_url: String?
            let large_image_url: String?
            let original_image_url: String?
        }

        struct Prices: Decodable {
            let regular: PriceValue?
            let final: PriceValue?

            struct PriceValue: Decodable {
                let price: Double?
                let formatted_price: String?
            }
        }
    }

    public func lookup(isbn: String) async -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard !digits.isEmpty,
              let url = URL(string: "https://www.tcsb.com.tw/api/products?query=\(digits)") else {
            return nil
        }
        guard let response = try? await http.get(url: url, headers: ["Accept": "application/json"]),
              response.statusCode == 200 else {
            return nil
        }
        return Self.parseISBNResponse(data: response.data, targetISBN: digits)
    }

    public func search(keyword: String) async -> [BookLookupResult] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://www.tcsb.com.tw/api/products?query=\(encoded)") else {
            return []
        }
        guard let response = try? await http.get(url: url, headers: ["Accept": "application/json"]),
              response.statusCode == 200 else {
            return []
        }
        return Self.parseSearchResponse(data: response.data)
    }

    public static func parseISBNResponse(data: Data, targetISBN: String) -> BookLookupResult? {
        guard let decoded = try? JSONDecoder().decode(APIResponse.self, from: data),
              !decoded.data.isEmpty else {
            return nil
        }

        let digits = ISBNUtility.digitsOnly(targetISBN)
        // 優先挑選 ISBN 完全吻合且非電子書之實體書
        let exactMatches = decoded.data.filter { item in
            let skuDigits = ISBNUtility.digitsOnly(item.sku ?? "")
            let keyDigits = ISBNUtility.digitsOnly(item.url_key ?? "")
            return skuDigits == digits || keyDigits == digits
        }

        guard !exactMatches.isEmpty else { return nil }
        let preferred = exactMatches.first(where: { !EbookCleaner.containsEbookMarker($0.name ?? "") }) ?? exactMatches[0]
        return mapItem(preferred, fallbackISBN: digits)
    }

    public static func parseSearchResponse(data: Data) -> [BookLookupResult] {
        guard let decoded = try? JSONDecoder().decode(APIResponse.self, from: data) else {
            return []
        }
        return decoded.data.compactMap { item -> BookLookupResult? in
            if let name = item.name, NonBookFilter.isNonBook(title: name) {
                return nil
            }
            let rawISBN = ISBNUtility.digitsOnly(item.sku ?? item.url_key ?? "")
            // 白名單：墊腳石非書籍（文具／雜貨）為 471 等一般條碼，非 978/979 ISBN-13，直接排除
            guard ISBNUtility.isValidISBN13(rawISBN) else {
                return nil
            }
            return mapItem(item, fallbackISBN: rawISBN)
        }
    }

    private static func mapItem(_ item: ProductItem, fallbackISBN: String) -> BookLookupResult? {
        guard let rawName = item.name?.trimmingCharacters(in: .whitespacesAndNewlines), !rawName.isEmpty else {
            return nil
        }
        let parsed = TitleNormalizer.parse(rawTitle: rawName)

        let coverCandidates = [
            item.base_image?.large_image_url,
            item.base_image?.original_image_url,
            item.base_image?.medium_image_url,
            item.base_image?.small_image_url
        ]
        let coverURL = coverCandidates.compactMap { $0 }.first { !HTMLParsingHelper.isPlaceholderCoverURL($0) }

        // 規格 4.5：僅取原價／定價（regular price），不可拿折扣價混充
        var regularPrice: Int?
        var priceNote: String?
        if let reg = item.prices?.regular?.price, reg > 0 {
            regularPrice = Int(reg.rounded())
        } else if let finalP = item.prices?.final?.price, finalP > 0 {
            regularPrice = Int(finalP.rounded())
            priceNote = "售價"
        }

        let rawDesc = [item.product_description, item.description]
            .compactMap { $0 }
            .map { HTMLParsingHelper.stripHTMLTags($0) }
            .first { !$0.isEmpty }

        return BookLookupResult(
            isbn: fallbackISBN.isEmpty ? ISBNUtility.digitsOnly(item.sku ?? "") : fallbackISBN,
            found: true,
            title: parsed.title,
            series: parsed.series,
            volume: parsed.volume,
            author: "",
            publisher: "",
            edition: parsed.edition,
            kind: parsed.kind,
            coverURL: coverURL,
            description: rawDesc,
            descriptionSource: rawDesc != nil ? "墊腳石" : nil,
            price: regularPrice,
            priceNote: priceNote,
            source: "墊腳石",
            sourceLanguage: .taiwan
        )
    }
}
