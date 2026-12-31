import Foundation

/// 規格 4.2：自動剝除書名與系列名中的【電子書】、(電子書) 等標記，保留其餘內容不變。
public enum EbookCleaner {
    private static let patterns: [String] = [
        #"【\s*電子書\s*】"#,
        #"\[\s*電子書\s*\]"#,
        #"[（(]\s*電子書\s*[)）]"#,
        #"《\s*電子書\s*》"#,
        #"【\s*Kobo\s*電子書\s*】"#,
        #"[（(]\s*e-?book\s*[)）]"#,
        #"【\s*e-?book\s*】"#,
        #"^\s*電子書[\s：:／/\-]+"#,
        #"[\s：:／/\-]+電子書\s*$"#,
        #"\s+電子書\s*$"#
    ]

    public static func clean(_ text: String) -> String {
        var result = text
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(result.startIndex..<result.endIndex, in: result)
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: " ")
            }
        }
        // 合併連續空白並去頭尾空白
        result = result.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func containsEbookMarker(_ text: String) -> Bool {
        clean(text) != text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
