import Foundation

/// 書名解析結果（規格 4.3）。
public struct ParsedBookTitle: Equatable, Sendable {
    public var title: String
    public var series: String
    public var volume: String
    public var edition: String?
    public var kind: BookKind

    public init(
        title: String,
        series: String,
        volume: String,
        edition: String?,
        kind: BookKind
    ) {
        self.title = title
        self.series = series
        self.volume = volume
        self.edition = edition
        self.kind = kind
    }
}

/// 規格 4.2–4.4 書名解析與正規化引擎。
/// - 剝除電子書字樣
/// - 拆解集數（含中間括號集數 `(1)` 並保留副標題、`(上)`/`(下)`、`第4集`、尾隨數字）
/// - 拆解版本（`首刷限定版` 與 `特裝版` 嚴格區分，絕不混淆）
/// - 保留「漫畫」/「小說」類型
public enum TitleNormalizer {
    private static let bracketedEditions: [(pattern: String, canonical: String)] = [
        (#"[【\[（(]\s*首刷限定版\s*[】\]）)]"#, "首刷限定版"),
        (#"[【\[（(]\s*首刷附錄版\s*[】\]）)]"#, "首刷附錄版"),
        (#"[【\[（(]\s*首刷特別版\s*[】\]）)]"#, "首刷特別版"),
        (#"[【\[（(]\s*首刷書盒版\s*[】\]）)]"#, "首刷書盒版"),
        (#"[【\[（(]\s*首刷\s*[】\]）)]"#, "首刷"),
        (#"[【\[（(]\s*特裝版\s*[】\]）)]"#, "特裝版"),
        (#"[【\[（(]\s*特典版\s*[】\]）)]"#, "特典版"),
        (#"[【\[（(]\s*限定版\s*[】\]）)]"#, "限定版"),
        (#"[【\[（(]\s*豪華特裝版\s*[】\]）)]"#, "豪華特裝版"),
        (#"[【\[（(]\s*愛藏版\s*[】\]）)]"#, "愛藏版"),
        (#"[【\[（(]\s*典藏版\s*[】\]）)]"#, "典藏版"),
        (#"[【\[（(]\s*完全版\s*[】\]）)]"#, "完全版"),
        (#"[【\[（(]\s*新裝版\s*[】\]）)]"#, "新裝版")
    ]

    private static let bareEditions: [(pattern: String, canonical: String)] = [
        (#"\s*首刷限定版\s*"#, "首刷限定版"),
        (#"\s*首刷附錄版\s*"#, "首刷附錄版"),
        (#"\s*首刷特別版\s*"#, "首刷特別版"),
        (#"\s*豪華特裝版\s*"#, "豪華特裝版"),
        (#"\s*特裝版\s*"#, "特裝版"),
        (#"\s*特典版\s*"#, "特典版"),
        (#"\s*限定版\s*"#, "限定版"),
        (#"\s*愛藏版\s*"#, "愛藏版"),
        (#"\s*典藏版\s*"#, "典藏版"),
        (#"\s*完全版\s*"#, "完全版"),
        (#"\s*新裝版\s*"#, "新裝版")
    ]

    public static func parse(
        rawTitle: String,
        categoryHint: String? = nil,
        authorHint: String? = nil,
        publisherHint: String? = nil
    ) -> ParsedBookTitle {
        var working = normalizeFullWidthDigits(decodeBasicHTMLEntities(rawTitle))
        working = EbookCleaner.clean(working)

        // 1. 偵測類型（先從書名與分類線索判斷）
        var kind = detectKind(in: working, categoryHint: categoryHint)

        // 2. 提取版本標記（嚴格區分 首刷限定版 / 首刷附錄版 / 特裝版）
        var editionParts: [String] = []

        for (pattern, canonical) in bracketedEditions {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let range = NSRange(working.startIndex..<working.endIndex, in: working)
                if regex.firstMatch(in: working, options: [], range: range) != nil {
                    if !editionParts.contains(canonical) {
                        editionParts.append(canonical)
                    }
                    working = regex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: " ")
                }
            }
        }

        for (pattern, canonical) in bareEditions {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let range = NSRange(working.startIndex..<working.endIndex, in: working)
                if regex.firstMatch(in: working, options: [], range: range) != nil {
                    if !editionParts.contains(canonical) {
                        editionParts.append(canonical)
                    }
                    working = regex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: " ")
                }
            }
        }

        // 處理 (限) 與 (完) — 移除避免汙染系列名；若無其他版本標記，依規格 4.3 保留 (限)/(完) 資訊
        var hasCompleteTag = false
        var hasRestrictedTag = false
        if let regex = try? NSRegularExpression(pattern: #"[（(]\s*完\s*[)）]"#) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            if regex.firstMatch(in: working, options: [], range: range) != nil {
                hasCompleteTag = true
                working = regex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: " ")
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"[（(]\s*限\s*[)）]"#) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            if regex.firstMatch(in: working, options: [], range: range) != nil {
                hasRestrictedTag = true
                working = regex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: " ")
            }
        }

        // 移除書店附加贈品／促銷括號（如【首刷附贈...】、【首刷贈特典卡】、【拆封不可退】）
        if let promoRegex = try? NSRegularExpression(pattern: #"【[^】]*(拆封|贈品|預購|博客來|金石堂|墊腳石|首刷贈|特典卡)[^】]*】"#) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            working = promoRegex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: " ")
        }

        // 3. 清理書名中作為類型標籤的「漫畫」「漫畫版」「輕小說」「小說」（已記錄於 kind）
        let kindStripPatterns: [(pattern: String, kind: BookKind)] = [
            (#"[【\[（(]\s*(漫畫版|漫畫|輕小說|小說)\s*[】\]）)]"#, .unknown),
            (#"\s+(漫畫版|漫畫|輕小說|小說)\s*$"#, .unknown),
            (#"^\s*(漫畫版|漫畫|輕小說|小說)\s+"#, .unknown)
        ]
        for item in kindStripPatterns {
            if let regex = try? NSRegularExpression(pattern: item.pattern) {
                let range = NSRange(working.startIndex..<working.endIndex, in: working)
                if let match = regex.firstMatch(in: working, options: [], range: range),
                   let matchRange = Range(match.range, in: working) {
                    let matchedText = String(working[matchRange])
                    if kind == .unknown {
                        if matchedText.contains("漫畫") { kind = .manga }
                        else if matchedText.contains("小說") { kind = .novel }
                    }
                    working = regex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: " ")
                }
            }
        }

        // 4. 提取集數（同時保留副標題）
        let (titleWithoutVolume, volume) = extractVolume(from: working)
        working = titleWithoutVolume

        // 清理集數拆掉後殘留的無括號尾隨「完」或「END」（如「心上人的妹妹（３）完」「...奪走了（４）完」）
        if !volume.isEmpty,
           let bareCompleteRegex = try? NSRegularExpression(pattern: #"(?i)\s*(?:完|END)\s*$"#) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            if bareCompleteRegex.firstMatch(in: working, options: [], range: range) != nil {
                hasCompleteTag = true
                working = bareCompleteRegex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: "")
            }
        }

        // 再次清理拆掉集數後露出的尾隨「首刷」標記（如「安達與島村(13)首刷」拆完集數後剩下「安達與島村首刷」）
        if let trailingFirstPrintRegex = try? NSRegularExpression(pattern: #"\s*首刷\s*$"#) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            if trailingFirstPrintRegex.firstMatch(in: working, options: [], range: range) != nil {
                if !editionParts.contains("首刷") && !editionParts.contains(where: { $0.contains("首刷") }) {
                    editionParts.append("首刷")
                }
                working = trailingFirstPrintRegex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: "")
            }
        }

        // 再次清理拆掉集數後露出的尾隨「漫畫」字樣（如「安達與島村(3) 漫畫」拆完 (3) 後剩下「安達與島村 漫畫」）
        if let trailingKindRegex = try? NSRegularExpression(pattern: #"\s*(漫畫版|漫畫|輕小說)\s*$"#) {
            let range = NSRange(working.startIndex..<working.endIndex, in: working)
            if let match = trailingKindRegex.firstMatch(in: working, options: [], range: range),
               let matchRange = Range(match.range, in: working) {
                let matchedText = String(working[matchRange])
                if kind == .unknown {
                    kind = matchedText.contains("漫畫") ? .manga : .novel
                }
                working = trailingKindRegex.stringByReplacingMatches(in: working, options: [], range: range, withTemplate: "")
            }
        }

        // 清理多餘空白與波浪號前空白（保留副標題的 ~...~）
        working = working
            .replacingOccurrences(of: #"\s+~"#, with: "~", options: .regularExpression)
            .replacingOccurrences(of: #"\s+～"#, with: "～", options: .regularExpression)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-－：:/／")))

        // 組合版本欄位
        if editionParts.isEmpty {
            if hasRestrictedTag { editionParts.append("限") }
            if hasCompleteTag { editionParts.append("完") }
        }
        let finalEdition = editionParts.isEmpty ? nil : editionParts.joined(separator: "・")

        // 若分類仍未知，嘗試從作者／出版社線索輔助判斷（如含「插畫」多為輕小說）
        if kind == .unknown, let authorHint {
            if authorHint.contains("插畫") || authorHint.contains("繪者") {
                kind = .novel
            }
        }
        if kind == .unknown, let publisherHint {
            if publisherHint.contains("輕小說") {
                kind = .novel
            }
        }

        return ParsedBookTitle(
            title: working,
            series: working,
            volume: volume,
            edition: finalEdition,
            kind: kind
        )
    }

    /// 供「系列分組／排序／缺集／價格整理／重複檢查」使用的主系列名稱正規化：
    /// - 剝除波浪號副標題（如 `～以五千圓為藉口，共度兩人時光～`、`～在一個屋簷下，屬於兩人的祕密～`）
    /// - 修正書店漏打前波浪號之副標題（如第 6 集 `我買下了與她的每週密會 在一個屋簷下，屬於兩人的祕密～`）
    /// - 保留完整 `Book.title` 供書籍簡介顯示，且不影響 `SS`、`Future` 等外傳區分與小說／漫畫隔離。
    public static func canonicalSeriesForGrouping(_ raw: String) -> String {
        var result = EbookCleaner.clean(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { return "" }

        let subtitlePatterns = [
            // 1. 成對波浪號副標題（如 ～...～、~...~、〜...〜）
            #"\s*[~～〜][^~～〜\n]{2,}[~～〜]\s*$"#,
            // 2. 書店漏打前波浪號但尾端有波浪號之副標題（如「我買下了與她的每週密會 在一個屋簷下，屬於兩人的祕密～」）
            #"[\s　]+[^~～〜\n]{2,}[~～〜]\s*$"#,
            // 3. 僅有開頭波浪號之長副標題（如「主標題～副標題」）
            #"\s*[~～〜][^~～〜\n]{3,}\s*$"#,
            // 4. 雙破折號副標題（如「主標題──副標題」）
            #"\s*(?:──|——)[^\n]{3,}\s*$"#
        ]

        for pattern in subtitlePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: result, options: [], range: NSRange(result.startIndex..<result.endIndex, in: result)),
               let matchRange = Range(match.range, in: result) {
                let candidate = String(result[..<matchRange.lowerBound])
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-－—：:/／")))
                if candidate.count >= 3 {
                    result = candidate
                    break
                }
            }
        }

        // 統一括號前偶發多餘句號／空白（如「絕對不行。（※似乎可行？）」與「絕對不行（※似乎可行？）」）
        result = result
            .replacingOccurrences(of: #"[。．\s]+([（(])"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return result
    }

    private static func detectKind(in title: String, categoryHint: String?) -> BookKind {
        // 書名明確出現「漫畫」字樣優先判為漫畫（例如「安達與島村(3) 漫畫」就算在輕小說搜尋結果也要是漫畫）
        if title.contains("漫畫") || title.contains("コミック") || title.lowercased().contains("comic") {
            return .manga
        }
        if title.contains("輕小說") || title.contains("小說版") {
            return .novel
        }
        if let hint = categoryHint {
            let fromHint = BookKind.fromRaw(hint)
            if fromHint.isKnown {
                return fromHint
            }
        }
        return .unknown
    }

    private static func extractVolume(from input: String) -> (String, String) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)

        // Pattern A: 括號內數字（可位於書名中間、副標題前，如「我買下了與她的每週密會(1)~以五千圓...~」）
        if let regex = try? NSRegularExpression(pattern: #"[（(]\s*0*(\d+(?:\.\d+)?)\s*[)）]"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            let matches = regex.matches(in: text, options: [], range: range)
            if let match = matches.last,
               let fullRange = Range(match.range, in: text),
               let numRange = Range(match.range(at: 1), in: text) {
                let vol = normalizeNumericVolume(String(text[numRange]))
                var cleaned = text
                cleaned.replaceSubrange(fullRange, with: " ")
                return (cleaned, vol)
            }
        }

        // Pattern B: 括號內上／中／下／前／後／全（可位於副標題之後，如「我的女神...~(上)」）
        if let regex = try? NSRegularExpression(pattern: #"[（(]\s*(上|中|下|前|後|前篇|後篇|全)\s*[)）]"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.matches(in: text, options: [], range: range).last,
               let fullRange = Range(match.range, in: text),
               let volRange = Range(match.range(at: 1), in: text) {
                let vol = String(text[volRange])
                var cleaned = text
                cleaned.replaceSubrange(fullRange, with: "")
                return (cleaned, vol)
            }
        }

        // Pattern C: 「第4集」「第 04 卷」「卷1」「巻1」「Vol. 4」「#4」
        let explicitPatterns = [
            #"第\s*0*(\d+(?:\.\d+)?)\s*[集卷冊話]"#,
            #"[卷巻]\s*0*(\d+(?:\.\d+)?)"#,
            #"(?i)\bvol\.?\s*0*(\d+(?:\.\d+)?)\b"#,
            #"#\s*0*(\d+(?:\.\d+)?)\b"#
        ]
        for pattern in explicitPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                if let match = regex.matches(in: text, options: [], range: range).last,
                   let fullRange = Range(match.range, in: text),
                   let numRange = Range(match.range(at: 1), in: text) {
                    let vol = normalizeNumericVolume(String(text[numRange]))
                    var cleaned = text
                    cleaned.replaceSubrange(fullRange, with: " ")
                    return (cleaned, vol)
                }
            }
        }

        // Pattern D: 尾隨空白 + 集數數字（避免吃掉像 2024 年份，限制在 1...299）
        if let regex = try? NSRegularExpression(pattern: #"[\s　]+0*(\d{1,3}(?:\.\d+)?)\s*$"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.firstMatch(in: text, options: [], range: range),
               let fullRange = Range(match.range, in: text),
               let numRange = Range(match.range(at: 1), in: text) {
                let rawNum = String(text[numRange])
                if let numeric = Double(rawNum), numeric >= 1 && numeric <= 299 {
                    let vol = normalizeNumericVolume(rawNum)
                    var cleaned = text
                    cleaned.replaceSubrange(fullRange, with: "")
                    return (cleaned, vol)
                }
            }
        }

        // Pattern D2: 中日文緊接尾隨 1–2 位集數（如金石堂常見的「輕鬆百合09」「輕鬆百合12」）
        if let regex = try? NSRegularExpression(pattern: #"(?<=[\p{Han}\p{Hiragana}\p{Katakana}])0*(\d{1,2})\s*$"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.firstMatch(in: text, options: [], range: range),
               let fullRange = Range(match.range, in: text),
               let numRange = Range(match.range(at: 1), in: text) {
                let rawNum = String(text[numRange])
                if let numeric = Int(rawNum), numeric >= 1 && numeric <= 99 {
                    let vol = normalizeNumericVolume(rawNum)
                    var cleaned = text
                    cleaned.replaceSubrange(fullRange, with: "")
                    return (cleaned, vol)
                }
            }
        }

        // Pattern E: 尾隨空白或連字號 + 上／中／下／全（如「摯友好像有了心上人-全」）
        if let regex = try? NSRegularExpression(pattern: #"[\s　\-－]+(上|中|下|全)\s*$"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = regex.firstMatch(in: text, options: [], range: range),
               let fullRange = Range(match.range, in: text),
               let volRange = Range(match.range(at: 1), in: text) {
                let vol = String(text[volRange])
                var cleaned = text
                cleaned.replaceSubrange(fullRange, with: "")
                return (cleaned, vol)
            }
        }

        return (text, "")
    }

    private static func normalizeNumericVolume(_ raw: String) -> String {
        if let intVal = Int(raw) {
            return String(intVal)
        }
        return raw
    }

    /// 將全形數字（０－９）轉為半形數字（0-9），確保金石堂等來源的 `（６）`、`（１）` 正確解析。
    public static func normalizeFullWidthDigits(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if scalar.value >= 0xFF10 && scalar.value <= 0xFF19 {
                if let ascii = UnicodeScalar(scalar.value - 0xFF10 + 0x0030) {
                    scalars.append(ascii)
                    continue
                }
            }
            scalars.append(scalar)
        }
        return String(scalars)
    }

    public static func decodeBasicHTMLEntities(_ text: String) -> String {
        var result = text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&#x2F;", with: "/")

        // Numeric decimal entities &#12345;
        if let decRegex = try? NSRegularExpression(pattern: #"&#(\d+);"#) {
            let matches = decRegex.matches(in: result, range: NSRange(result.startIndex..<result.endIndex, in: result))
            for match in matches.reversed() {
                if let full = Range(match.range, in: result),
                   let codeRange = Range(match.range(at: 1), in: result),
                   let code = UInt32(result[codeRange]),
                   let scalar = UnicodeScalar(code) {
                    result.replaceSubrange(full, with: String(scalar))
                }
            }
        }
        // Numeric hex entities &#x1F600;
        if let hexRegex = try? NSRegularExpression(pattern: #"&#[xX]([0-9a-fA-F]+);"#) {
            let matches = hexRegex.matches(in: result, range: NSRange(result.startIndex..<result.endIndex, in: result))
            for match in matches.reversed() {
                if let full = Range(match.range, in: result),
                   let codeRange = Range(match.range(at: 1), in: result),
                   let code = UInt32(result[codeRange], radix: 16),
                   let scalar = UnicodeScalar(code) {
                    result.replaceSubrange(full, with: String(scalar))
                }
            }
        }
        return result
    }
}
