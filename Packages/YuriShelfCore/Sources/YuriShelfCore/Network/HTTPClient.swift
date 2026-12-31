import Foundation

public struct HTTPResponse: Sendable {
    public let statusCode: Int
    public let finalURL: URL
    public let data: Data

    public var utf8String: String {
        String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    public init(statusCode: Int, finalURL: URL, data: Data) {
        self.statusCode = statusCode
        self.finalURL = finalURL
        self.data = data
    }
}

public protocol HTTPClientProtocol: Sendable {
    func get(url: URL, headers: [String: String]) async throws -> HTTPResponse
    func isReachableImage(url: URL) async -> Bool
}

public extension HTTPClientProtocol {
    func get(url: URL) async throws -> HTTPResponse {
        try await get(url: url, headers: [:])
    }

    func isReachableImage(url: URL) async -> Bool {
        true
    }
}

/// 原生 URLSession HTTP 客戶端（模擬一般台灣使用者瀏覽器標頭，並設合理逾時）。
public final class URLSessionHTTPClient: HTTPClientProtocol, @unchecked Sendable {
    private let session: URLSession

    public init(timeout: TimeInterval = 15) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 5
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        self.session = URLSession(configuration: config)
    }

    public func get(url: URL, headers: [String: String]) async throws -> HTTPResponse {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("zh-TW,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, response) = try await session.data(for: request)
        let http = response as? HTTPURLResponse
        return HTTPResponse(
            statusCode: http?.statusCode ?? 0,
            finalURL: response.url ?? url,
            data: data
        )
    }

    /// 輕量 HTTP HEAD 檢查封面圖片是否真的可下載（攔截金石堂 403 死圖，讓流程立即改由墊腳石補圖）。
    public func isReachableImage(url: URL) async -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            return false
        }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 6
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        if url.host?.contains("kingstone.com.tw") == true {
            request.setValue("https://www.kingstone.com.tw/", forHTTPHeaderField: "Referer")
        }
        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else {
            return false
        }
        return (200...299).contains(http.statusCode)
    }
}

/// 共用的正則與 HTML 清理小工具。
public enum HTMLParsingHelper {
    public static func firstMatch(pattern: String, in text: String, group: Int = 1, options: NSRegularExpression.Options = [.dotMatchesLineSeparators, .caseInsensitive]) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              group < match.numberOfRanges,
              let r = Range(match.range(at: group), in: text) else {
            return nil
        }
        return String(text[r])
    }

    public static func allMatches(pattern: String, in text: String, group: Int = 1, options: NSRegularExpression.Options = [.dotMatchesLineSeparators, .caseInsensitive]) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match -> String? in
            guard group < match.numberOfRanges, let r = Range(match.range(at: group), in: text) else { return nil }
            return String(text[r])
        }
    }

    public static func stripHTMLTags(_ html: String) -> String {
        var text = html
            .replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</p>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        text = TitleNormalizer.decodeBasicHTMLEntities(text)
        text = text.replacingOccurrences(of: #"\r\n|\r"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func isPlaceholderCoverURL(_ url: String?) -> Bool {
        guard let lower = url?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !lower.isEmpty else {
            return true
        }
        let blockedKeywords = ["restricted.jpg", "restricted.webp", "noimg", "no_image", "placeholder", "default_book", "frame_anniver", "imgframe"]
        return blockedKeywords.contains { lower.contains($0) }
    }
}
