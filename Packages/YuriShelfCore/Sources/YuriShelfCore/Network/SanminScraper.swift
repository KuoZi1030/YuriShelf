import Foundation

/// 規格 4.1 來源三：三民網路書店（`www.sanmin.com.tw`）
/// 備援封面抓取（搜尋頁為 JS 渲染，僅透過商品頁 URL 嘗試解析）。
public struct SanminScraper: Sendable {
    private let http: HTTPClientProtocol

    public init(http: HTTPClientProtocol) {
        self.http = http
    }

    public func fetchCoverBackup(isbn: String) async -> String? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard !digits.isEmpty else { return nil }

        // 三民部分商品頁可透過 ISBN 路徑存取；若回傳 404 或非商品頁則靜默回傳 nil
        let candidateURLs = [
            "https://www.sanmin.com.tw/product/index/\(digits)",
            "https://m.sanmin.com.tw/product/index/\(digits)"
        ]
        for raw in candidateURLs {
            guard let url = URL(string: raw),
                  let resp = try? await http.get(url: url),
                  resp.statusCode == 200 else { continue }
            if let cover = Self.parseCover(from: resp.utf8String, expectedISBN: digits) {
                return cover
            }
        }
        return nil
    }

    public static func parseCover(from html: String, expectedISBN: String) -> String? {
        guard html.contains(expectedISBN) else { return nil }
        let ogImage = HTMLParsingHelper.firstMatch(pattern: #"property=["']og:image["'][^>]*content=["']([^"']+)["']"#, in: html)
        if let ogImage, !HTMLParsingHelper.isPlaceholderCoverURL(ogImage) {
            return TitleNormalizer.decodeBasicHTMLEntities(ogImage)
        }
        return nil
    }
}
