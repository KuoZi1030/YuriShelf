import Foundation

/// 規格 4.3：作者名正規化與截斷分身合併（如 `備前やすのり` 與 `備前やすの` 合併為完整名稱）。
public enum AuthorNormalizer {
    private static let rolePrefixes = [
        "作者：", "作者:", "原作：", "原作:", "漫畫：", "漫畫:", "作畫：", "作畫:",
        "文：", "文:", "圖：", "圖:", "繪：", "繪:", "著：", "著:", "編著：", "編著:"
    ]

    /// 清理單一作者字串。
    public static func clean(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\u{3000}", with: " ")
            .replacingOccurrences(of: "／", with: " / ")
            .replacingOccurrences(of: "、", with: "、")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        for prefix in rolePrefixes {
            if text.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // 去除常見尾註（例如「／著」、「 著」、「（原作）」等但保留實際人名）
        if let regex = try? NSRegularExpression(pattern: #"[\s／/]+(著|繪|漫畫|原作|插畫|編著)\s*$"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
        }

        text = text.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 針對書庫內所有作者建立「正規化合併映射表」：
    /// 若短字串為長字串的前綴，且僅差 1–2 個尾字元（且短字串長度 >= 3），將截斷版本合併至完整名稱。
    /// 例：`備前やすの` -> `備前やすのり`
    public static func canonicalMap(for authors: [String]) -> [String: String] {
        let cleanedUnique = Array(Set(authors.map(clean).filter { !$0.isEmpty }))
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs < rhs
            }

        var map: [String: String] = [:]
        var canonicals: [String] = []

        for candidate in cleanedUnique {
            let compactCandidate = compactKey(candidate)
            if let longer = canonicals.first(where: { existing in
                let compactExisting = compactKey(existing)
                guard compactCandidate.count >= 3 else { return false }
                let diff = compactExisting.count - compactCandidate.count
                return diff >= 0 && diff <= 2 && compactExisting.hasPrefix(compactCandidate)
            }) {
                map[candidate] = longer
            } else {
                canonicals.append(candidate)
                map[candidate] = candidate
            }
        }
        return map
    }

    /// 取得某作者在指定映射表中的正規名稱。
    public static func canonicalName(_ author: String, using map: [String: String]) -> String {
        let cleaned = clean(author)
        return map[cleaned] ?? cleaned
    }

    private static func compactKey(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "").lowercased()
    }
}
