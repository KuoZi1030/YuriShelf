import Foundation

/// 規格 5.5：僅提供單一「蝦皮找書」全站搜尋連結組裝（支援書名+集數 / ISBN 切換）。
/// 硬性規則：絕不實作六家商城站內搜尋連結。
public enum ShopeeSearchURLBuilder {
    public enum SearchMode: String, CaseIterable, Sendable {
        case titleAndVolume = "書名＋集數"
        case isbn = "ISBN"
    }

    public static let disclaimer = "庫存與價格以蝦皮頁面為準"

    public static func keyword(title: String, volume: String?, isbn: String?, mode: SearchMode) -> String {
        switch mode {
        case .isbn:
            let digits = ISBNUtility.digitsOnly(isbn ?? "")
            if !digits.isEmpty { return digits }
            return fallbackTitleKeyword(title: title, volume: volume)
        case .titleAndVolume:
            return fallbackTitleKeyword(title: title, volume: volume)
        }
    }

    public static func searchURL(title: String, volume: String?, isbn: String?, mode: SearchMode) -> URL? {
        let query = keyword(title: title, volume: volume, isbn: isbn, mode: mode)
        guard !query.isEmpty else { return nil }
        var components = URLComponents(string: "https://shopee.tw/search")
        components?.queryItems = [URLQueryItem(name: "keyword", value: query)]
        return components?.url
    }

    private static func fallbackTitleKeyword(title: String, volume: String?) -> String {
        let cleanTitle = EbookCleaner.clean(title)
        let cleanVol = volume?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if cleanVol.isEmpty {
            return cleanTitle
        }
        return "\(cleanTitle) \(cleanVol)"
    }
}
