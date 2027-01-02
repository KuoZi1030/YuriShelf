import Foundation

/// 規格 4.1 來源二：金石堂網路書店（`www.kingstone.com.tw`）
/// 主力抓取完整書目資料（書名、作者、出版社、類型、定價、內容簡介），並支援書名搜尋與 GL/百合市面作品抓取。
public struct KingstoneScraper: Sendable {
    private let http: HTTPClientProtocol

    public init(http: HTTPClientProtocol) {
        self.http = http
    }

    public struct SearchCandidate: Sendable {
        public let path: String
        public let title: String
        public let coverURL: String?
        public let isEbook: Bool
    }

    public func lookup(isbn: String) async -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn)
        guard !digits.isEmpty,
              let searchURL = URL(string: "https://www.kingstone.com.tw/search/key/\(digits)") else {
            return nil
        }

        guard let searchResp = try? await http.get(url: searchURL), searchResp.statusCode == 200 else {
            return nil
        }
        let candidates = Self.extractSearchCandidates(from: searchResp.utf8String)
        guard !candidates.isEmpty else { return nil }

        // 規格 4.2：實體書優先（排在電子書前面）
        let ordered = candidates.sorted { lhs, rhs in
            if lhs.isEbook != rhs.isEbook { return !lhs.isEbook }
            return false
        }

        var fallbackEbookResult: BookLookupResult?
        for candidate in ordered.prefix(4) {
            guard let prodURL = URL(string: "https://www.kingstone.com.tw\(candidate.path)") else { continue }
            guard let prodResp = try? await http.get(url: prodURL), prodResp.statusCode == 200 else { continue }
            if let parsed = Self.parseProductPage(html: prodResp.utf8String, expectedISBN: digits) {
                if !candidate.isEbook {
                    return parsed
                } else if fallbackEbookResult == nil {
                    fallbackEbookResult = parsed
                }
            }
        }
        return fallbackEbookResult
    }

    /// 依書名＋集數查詢金石堂商品頁，取得完整故事簡介、ISBN、出版社與原價定價。
    public func lookupByTitle(title: String, volume: String?, kind: BookKind = .unknown) async -> BookLookupResult? {
        let rawClean = EbookCleaner.clean(title).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = rawClean.replacingOccurrences(of: #"(?i)\s*(?:完|END)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        let cleanVol = volume?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // 建立由精準到寬鬆的搜尋關鍵字清單（金石堂搜尋長書名含逗號＋集數常回 0 筆，改搜主標即可命中）
        var queryCandidates: [String] = []
        if !cleanVol.isEmpty && cleanTitle.count <= 14 {
            queryCandidates.append("\(cleanTitle) \(cleanVol)")
        }
        queryCandidates.append(cleanTitle)

        // 若書名含逗號／冒號／波浪號／驚嘆號／句號／空白副標，取前段主標題作為備援查詢
        let punctuationSeparators = CharacterSet(charactersIn: "，,：:～~！!。？?　")
        if let firstClause = cleanTitle.components(separatedBy: punctuationSeparators).first?.trimmingCharacters(in: .whitespacesAndNewlines),
           firstClause.count >= 4,
           firstClause != cleanTitle,
           !queryCandidates.contains(firstClause) {
            queryCandidates.append(firstClause)
        }
        if let firstSpaceToken = cleanTitle.components(separatedBy: " ").first?.trimmingCharacters(in: .whitespacesAndNewlines),
           firstSpaceToken.count >= 4,
           firstSpaceToken.range(of: #"[\p{Han}\p{Hiragana}\p{Katakana}]"#, options: .regularExpression) != nil,
           firstSpaceToken != cleanTitle,
           !queryCandidates.contains(firstSpaceToken) {
            queryCandidates.append(firstSpaceToken)
        }

        var candidates: [SearchCandidate] = []
        for query in queryCandidates {
            guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let searchURL = URL(string: "https://www.kingstone.com.tw/search/key/\(encoded)"),
                  let searchResp = try? await http.get(url: searchURL),
                  searchResp.statusCode == 200 else {
                continue
            }
            let found = Self.extractSearchCandidates(from: searchResp.utf8String)
                .filter { !$0.isEbook && Self.isPhysicalBookPath($0.path) && !NonBookFilter.isNonBook(title: $0.title) }
            if !found.isEmpty {
                candidates = found
                break
            }
        }
        guard !candidates.isEmpty else { return nil }

        let normTarget = DuplicateDetector.normalizeForMatch(cleanTitle)
        let targetVolKey = VolumeSortKey(volume: cleanVol)

        // 依書名、集數與類型（含金石堂輕小說 20186 / 漫畫 20194 編號提示）排序候選商品頁
        let ranked = candidates.sorted { lhs, rhs in
            func score(_ c: SearchCandidate) -> Int {
                let parsed = TitleNormalizer.parse(rawTitle: c.title)
                let normCand = DuplicateDetector.normalizeForMatch(parsed.series)
                var s = 0
                if normCand == normTarget { s += 10 }
                else if normCand.contains(normTarget) || normTarget.contains(normCand) { s += 5 }
                if !cleanVol.isEmpty {
                    let candVol = VolumeSortKey(volume: parsed.volume)
                    if candVol.category == 0 && targetVolKey.category == 0 && candVol.numericValue == targetVolKey.numericValue {
                        s += 6
                    } else if candVol.text == targetVolKey.text {
                        s += 6
                    }
                }
                if kind.isKnown {
                    if parsed.kind == kind {
                        s += 4
                    } else if kind == .novel && c.path.hasPrefix("/basic/20186") {
                        s += 4
                    } else if kind == .manga && c.path.hasPrefix("/basic/20194") {
                        s += 4
                    }
                }
                return s
            }
            return score(lhs) > score(rhs)
        }

        for candidate in ranked.prefix(3) {
            guard let prodURL = URL(string: "https://www.kingstone.com.tw\(candidate.path)") else { continue }
            guard let prodResp = try? await http.get(url: prodURL), prodResp.statusCode == 200 else { continue }
            if let parsed = Self.parseProductPage(html: prodResp.utf8String, expectedISBN: "") {
                let normParsed = DuplicateDetector.normalizeForMatch(parsed.series)
                let shortTarget = String(normTarget.prefix(min(6, normTarget.count)))
                if normParsed == normTarget || normParsed.contains(normTarget) || normTarget.contains(normParsed) || (!shortTarget.isEmpty && normParsed.contains(shortTarget)) {
                    return parsed
                }
            }
        }
        return nil
    }

    /// 搜尋金石堂書目（供購買檢查、最新集數查詢與市面百合作品更新使用）。
    public func search(keyword: String, maxResults: Int = 20) async -> [BookLookupResult] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://www.kingstone.com.tw/search/key/\(encoded)") else {
            return []
        }
        guard let resp = try? await http.get(url: url), resp.statusCode == 200 else {
            return []
        }
        return Self.parseSearchResultCards(html: resp.utf8String, maxResults: maxResults)
    }

    /// 抓取金石堂實體書分類頁（`pba` = GL/百合漫畫、`rca` = GL/百合輕小說）。
    public func fetchCategory(code: String, forcedKind: BookKind, maxResults: Int = 60) async -> [BookLookupResult] {
        guard !code.isEmpty,
              let url = URL(string: "https://www.kingstone.com.tw/book/\(code)") else {
            return []
        }
        guard let resp = try? await http.get(url: url), resp.statusCode == 200 else {
            return []
        }
        return Self.parseCategoryCards(html: resp.utf8String, forcedKind: forcedKind, maxResults: maxResults)
    }

    /// 金石堂實體書編號白名單：201=中文書、202=外文書、203=簡體書；200=動漫周邊/百貨、208=文具、303=悠遊卡等一律排除。
    public static func isPhysicalBookProdNo(_ prodNo: String) -> Bool {
        prodNo.hasPrefix("201") || prodNo.hasPrefix("202") || prodNo.hasPrefix("203")
    }

    public static func isPhysicalBookPath(_ path: String) -> Bool {
        path.hasPrefix("/basic/201") || path.hasPrefix("/basic/202") || path.hasPrefix("/basic/203")
    }

    /// 解析金石堂分類頁的 `mod_prod_card` 商品卡片（暢銷榜、新品與分類輪播）。
    public static func parseCategoryCards(html: String, forcedKind: BookKind, maxResults: Int = 60) -> [BookLookupResult] {
        let chunks = html.components(separatedBy: "class=\"mod_prod_card")
        guard chunks.count > 1 else { return [] }

        var results: [BookLookupResult] = []
        var seenProdNos: Set<String> = []

        for chunk in chunks.dropFirst() {
            if results.count >= maxResults { break }
            let snippet = String(chunk.prefix(2600))

            let prodNo = HTMLParsingHelper.firstMatch(pattern: #"data-prodno="(\d+)""#, in: snippet)
                ?? HTMLParsingHelper.firstMatch(pattern: #"href="/basic/(\d+)"#, in: snippet)
                ?? ""
            if !prodNo.isEmpty {
                if seenProdNos.contains(prodNo) { continue }
                seenProdNos.insert(prodNo)
                // 結構白名單：僅保留真實實體書編號（201/202/203），徹底杜絕周邊（200）、文具（208）、悠遊卡（303）與電子書（280000）
                if !Self.isPhysicalBookProdNo(prodNo) { continue }
            }

            let rawTitle = HTMLParsingHelper.firstMatch(pattern: #"<h3[^>]*class="pdnamebox[^"]*"[^>]*>[\s\S]*?<a[^>]*>(.*?)</a>"#, in: snippet)
                ?? HTMLParsingHelper.firstMatch(pattern: #"alt="([^"]+)""#, in: snippet)
                ?? ""
            let cleanRawTitle = HTMLParsingHelper.stripHTMLTags(rawTitle)
            guard !cleanRawTitle.isEmpty,
                  !EbookCleaner.containsEbookMarker(cleanRawTitle),
                  !NonBookFilter.isNonBook(title: cleanRawTitle) else { continue }

            let authorRaw = HTMLParsingHelper.firstMatch(pattern: #"class="author"[^>]*>([\s\S]*?)</div>"#, in: snippet)
                .map { HTMLParsingHelper.stripHTMLTags($0).replacingOccurrences(of: #"\s*著\s*$"#, with: "", options: .regularExpression) } ?? ""
            let pubRaw = HTMLParsingHelper.firstMatch(pattern: #"class="publish"[^>]*>([\s\S]*?)</div>"#, in: snippet)
                .map { HTMLParsingHelper.stripHTMLTags($0).replacingOccurrences(of: #"\s*出版\s*$"#, with: "", options: .regularExpression) } ?? ""
            guard !NonBookFilter.isNonBook(title: cleanRawTitle, publisher: pubRaw, author: authorRaw) else { continue }

            let coverCandidates = [
                HTMLParsingHelper.firstMatch(pattern: #"<img[^>]+src="(https://assets\.kingstone\.com\.tw/(?:prodassets|book/images/product)/[^"]+)"#, in: snippet),
                HTMLParsingHelper.firstMatch(pattern: #"<source[^>]+srcset="(https://assets\.kingstone\.com\.tw/(?:prodassets|book/images/product)/[^"]+)"#, in: snippet)
            ]
            let cover = coverCandidates.compactMap { $0 }.first { !HTMLParsingHelper.isPlaceholderCoverURL($0) }

            var price: Int?
            var priceNote: String?
            if let priceStr = HTMLParsingHelper.firstMatch(pattern: #"data-price="\d+"[^>]*>(\d{2,5})</span>"#, in: snippet),
               let v = Int(priceStr), v > 0 {
                price = v
                if snippet.contains("折") || snippet.contains("特價") {
                    priceNote = "售價"
                }
            }

            var parsed = TitleNormalizer.parse(
                rawTitle: cleanRawTitle,
                categoryHint: forcedKind.isKnown ? forcedKind.displayName : nil,
                authorHint: authorRaw
            )
            if forcedKind.isKnown {
                parsed.kind = forcedKind
            }

            results.append(BookLookupResult(
                isbn: "",
                found: true,
                title: parsed.title,
                series: parsed.series,
                volume: parsed.volume,
                author: AuthorNormalizer.clean(authorRaw),
                publisher: "",
                edition: parsed.edition,
                kind: parsed.kind,
                coverURL: cover,
                description: nil,
                descriptionSource: nil,
                price: price,
                priceNote: priceNote,
                source: "金石堂",
                sourceLanguage: .taiwan
            ))
        }
        return results
    }

    /// 只擷取 `<li class="displayunit search-product">` 內的真實搜尋結果，排除頂部廣告連結。
    public static func extractSearchCandidates(from html: String) -> [SearchCandidate] {
        let chunks = html.components(separatedBy: "displayunit search-product")
        guard chunks.count > 1 else { return [] }

        var results: [SearchCandidate] = []
        var seenPaths: Set<String> = []

        for chunk in chunks.dropFirst() {
            let snippet = String(chunk.prefix(3500))
            guard let rawPath = HTMLParsingHelper.firstMatch(pattern: #"href="(/basic/\d+)[^"]*""#, in: snippet) else {
                continue
            }
            if seenPaths.contains(rawPath) { continue }
            seenPaths.insert(rawPath)

            let title = HTMLParsingHelper.firstMatch(pattern: #"alt="([^"]+)""#, in: snippet)
                ?? HTMLParsingHelper.firstMatch(pattern: #"title="([^"]+)""#, in: snippet)
                ?? ""
            let decodedTitle = TitleNormalizer.decodeBasicHTMLEntities(title)
            let cover = HTMLParsingHelper.firstMatch(pattern: #"<img[^>]+src="(https://[^"]+)"#, in: snippet)
            let isEbook = rawPath.hasPrefix("/basic/280000")
                || snippet.contains("電子書")
                || EbookCleaner.containsEbookMarker(decodedTitle)

            results.append(SearchCandidate(
                path: rawPath.hasSuffix("/") ? rawPath : rawPath + "/",
                title: decodedTitle,
                coverURL: HTMLParsingHelper.isPlaceholderCoverURL(cover) ? nil : cover,
                isEbook: isEbook
            ))
        }
        return results
    }

    /// 解析金石堂搜尋列表卡片（不需逐頁點擊，用於快速目錄搜尋與最新集數掃描）。
    public static func parseSearchResultCards(html: String, maxResults: Int = 20) -> [BookLookupResult] {
        let chunks = html.components(separatedBy: "displayunit search-product")
        guard chunks.count > 1 else { return [] }

        var results: [BookLookupResult] = []
        for chunk in chunks.dropFirst() {
            if results.count >= maxResults { break }
            let snippet = String(chunk.prefix(4000))
            guard let rawPath = HTMLParsingHelper.firstMatch(pattern: #"href="(/basic/\d+)[^"]*""#, in: snippet) else {
                continue
            }
            // 實體書白名單：僅保留 201/202/203 書籍編號，徹底排除周邊（200）、文具（208）、悠遊卡（303）與純電子書（280000）
            let isEbook = rawPath.hasPrefix("/basic/280000") || snippet.contains(">電子書<")
            if isEbook || !Self.isPhysicalBookPath(rawPath) { continue }

            // 白名單過濾：若含有分類區塊（classbox），僅保留書籍類（中文書／外文書／簡體書），徹底排除文具／百貨／3C／玩具／影音
            let classbox = HTMLParsingHelper.firstMatch(pattern: #"<div class="classbox">([\s\S]*?)</div>"#, in: snippet) ?? ""
            if !classbox.isEmpty {
                let isBookDepartment = classbox.contains("中文書")
                    || classbox.contains("外文書")
                    || classbox.contains("英文書")
                    || classbox.contains("日文書")
                    || classbox.contains("簡體書")
                    || classbox.contains("港台書")
                if !isBookDepartment || classbox.contains("/stationery/") || classbox.contains("文具") {
                    continue
                }
            }
            if snippet.contains("/cvlife/images/") { continue }

            let rawTitle = HTMLParsingHelper.firstMatch(pattern: #"<h3[^>]*class="pdnamebox"[^>]*>[\s\S]*?<a[^>]*>(.*?)</a>"#, in: snippet)
                ?? HTMLParsingHelper.firstMatch(pattern: #"alt="([^"]+)""#, in: snippet)
                ?? ""
            let cleanRawTitle = HTMLParsingHelper.stripHTMLTags(rawTitle)
            guard !cleanRawTitle.isEmpty, !NonBookFilter.isNonBook(title: cleanRawTitle) else { continue }

            let authorRaw = HTMLParsingHelper.firstMatch(pattern: #"class="author"[^>]*>([\s\S]*?)</span>"#, in: snippet)
                .map { HTMLParsingHelper.stripHTMLTags($0).replacingOccurrences(of: #"\s*著\s*$"#, with: "", options: .regularExpression) } ?? ""
            let pubRaw = HTMLParsingHelper.firstMatch(pattern: #"class="publish"[^>]*>([\s\S]*?)</span>"#, in: snippet)
                .map { HTMLParsingHelper.stripHTMLTags($0).replacingOccurrences(of: #"\s*出版\s*$"#, with: "", options: .regularExpression) } ?? ""
            guard !NonBookFilter.isNonBook(title: cleanRawTitle, publisher: pubRaw, author: authorRaw) else { continue }

            let coverCandidates = [
                HTMLParsingHelper.firstMatch(pattern: #"<img[^>]+src="(https://assets\.kingstone\.com\.tw/book/images/product/[^"]+)"#, in: snippet),
                HTMLParsingHelper.firstMatch(pattern: #"<source[^>]+srcset="(https://assets\.kingstone\.com\.tw/book/images/product/[^"]+)"#, in: snippet),
                HTMLParsingHelper.firstMatch(pattern: #"<img[^>]+data-src="(https://[^"]+)"#, in: snippet),
                HTMLParsingHelper.firstMatch(pattern: #"<img[^>]+src="(https://assets\.kingstone\.com\.tw/prodassets/[^"]+)"#, in: snippet)
            ]
            let cover = coverCandidates.compactMap { $0 }.first { !HTMLParsingHelper.isPlaceholderCoverURL($0) }

            // 搜尋卡片通常顯示售價，標註 priceNote = "售價"（若頁內有定價則優先取定價）
            var price: Int?
            var priceNote: String?
            if let origStr = HTMLParsingHelper.firstMatch(pattern: #"定價[^\d]{0,12}(\d{2,5})"#, in: snippet), let v = Int(origStr) {
                price = v
            } else if let saleStr = HTMLParsingHelper.firstMatch(pattern: #"<b>(\d{2,5})</b>\s*元"#, in: snippet), let v = Int(saleStr) {
                price = v
                priceNote = "售價"
            }

            let kindHint: String?
            if classbox.contains("/book/qqqq") || classbox.contains("/book/rc") || classbox.contains("輕小說") || classbox.contains("小說") {
                kindHint = "小說"
            } else if classbox.contains("/book/hhhh") || classbox.contains("/book/pb") || classbox.contains("漫畫") {
                kindHint = "漫畫"
            } else if snippet.contains("輕小說") {
                kindHint = "小說"
            } else if snippet.contains("漫畫") {
                kindHint = "漫畫"
            } else {
                kindHint = nil
            }
            let parsed = TitleNormalizer.parse(rawTitle: cleanRawTitle, categoryHint: kindHint, authorHint: authorRaw, publisherHint: pubRaw)

            results.append(BookLookupResult(
                isbn: "",
                found: true,
                title: parsed.title,
                series: parsed.series,
                volume: parsed.volume,
                author: AuthorNormalizer.clean(authorRaw),
                publisher: pubRaw.trimmingCharacters(in: .whitespacesAndNewlines),
                edition: parsed.edition,
                kind: parsed.kind,
                coverURL: cover,
                description: nil,
                descriptionSource: nil,
                price: price,
                priceNote: priceNote,
                source: "金石堂",
                sourceLanguage: .taiwan
            ))
        }
        return results
    }

    /// 解析金石堂商品頁 HTML（JSON-LD Product/Book + BreadcrumbList + 定價 `<s><b class="sty00">`）。
    public static func parseProductPage(html: String, expectedISBN: String) -> BookLookupResult? {
        let jsonLDBlocks = HTMLParsingHelper.allMatches(
            pattern: #"<script[^>]*type=["']application/ld\+json["'][^>]*>([\s\S]*?)</script>"#,
            in: html
        )

        var bookDict: [String: Any]?
        var breadcrumbNames: [String] = []

        for block in jsonLDBlocks {
            guard let data = block.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            let typeDesc = "\(json["@type"] ?? "")"
            if typeDesc.contains("BreadcrumbList"), let list = json["itemListElement"] as? [[String: Any]] {
                breadcrumbNames = list.compactMap { $0["name"] as? String }
            }
            if typeDesc.contains("Book") || typeDesc.contains("Product") {
                bookDict = json
            }
        }

        guard let bookDict else { return nil }

        let pageISBN = ISBNUtility.digitsOnly((bookDict["isbn"] as? String) ?? (bookDict["gtin13"] as? String) ?? "")
        let target = ISBNUtility.digitsOnly(expectedISBN)

        // 嚴格比對 ISBN，避免誤抓不相關書籍
        if !target.isEmpty {
            let matchesJSON = (!pageISBN.isEmpty && pageISBN == target)
            let matchesHTML = html.contains(target)
            guard matchesJSON || matchesHTML else { return nil }
        }

        guard let rawName = (bookDict["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawName.isEmpty else {
            return nil
        }

        // 作者
        var authorName = ""
        if let authorObj = bookDict["author"] as? [String: Any], let name = authorObj["name"] as? String {
            authorName = name
        } else if let authorArr = bookDict["author"] as? [[String: Any]] {
            authorName = authorArr.compactMap { $0["name"] as? String }.joined(separator: " / ")
        } else if let authorStr = bookDict["author"] as? String {
            authorName = authorStr
        }

        // 出版社
        var publisherName = ""
        if let pubObj = bookDict["publisher"] as? [String: Any], let name = pubObj["name"] as? String {
            publisherName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let pubStr = bookDict["publisher"] as? String {
            publisherName = pubStr.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // 分類線索（麵包屑）
        let breadcrumbJoined = breadcrumbNames.joined(separator: " / ")
        let parsed = TitleNormalizer.parse(
            rawTitle: rawName,
            categoryHint: breadcrumbJoined,
            authorHint: authorName,
            publisherHint: publisherName
        )

        // 封面（自動過濾 restricted.jpg / noimg）
        var coverURL: String?
        if let imgArr = bookDict["image"] as? [String] {
            coverURL = imgArr.first { !HTMLParsingHelper.isPlaceholderCoverURL($0) }
        } else if let imgStr = bookDict["image"] as? String, !HTMLParsingHelper.isPlaceholderCoverURL(imgStr) {
            coverURL = imgStr
        }

        // 內容簡介：最優先擷取商品頁真實故事簡介（pdintro_txt1field），其次才用 JSON-LD / og:description
        var descriptionText: String?
        if let introHTML = HTMLParsingHelper.firstMatch(
            pattern: #"<div[^>]*class=["'][^"']*pdintro_txt1field[^"']*["'][^>]*>([\s\S]*?)</div>"#,
            in: html
        ) {
            let cleaned = HTMLParsingHelper.stripHTMLTags(introHTML)
            if cleaned.count >= 8 {
                descriptionText = cleaned
            }
        }
        if descriptionText == nil, let ldDesc = bookDict["description"] as? String {
            let cleaned = HTMLParsingHelper.stripHTMLTags(ldDesc)
            if !cleaned.isEmpty && !cleaned.contains("| ISBN:") {
                descriptionText = cleaned
            }
        }
        if descriptionText == nil,
           let ogDesc = HTMLParsingHelper.firstMatch(pattern: #"property=["']og:description["'][^>]*content=["']([^"']+)["']"#, in: html) {
            let cleaned = HTMLParsingHelper.stripHTMLTags(ogDesc)
            if !cleaned.isEmpty && !cleaned.contains("| ISBN:") {
                descriptionText = cleaned
            }
        }

        // 定價（原價）：優先抓取金石堂原價標記 `<s><b class="sty00">170</b></s>元` 或 `定價：170元`
        var regularPrice: Int?
        if let strike = HTMLParsingHelper.firstMatch(pattern: #"<s>\s*<b[^>]*class=["']sty00["'][^>]*>(\d{2,5})</b>\s*</s>"#, in: html),
           let val = Int(strike), val > 0 {
            regularPrice = val
        } else if let explicit = HTMLParsingHelper.firstMatch(pattern: #"定價[^0-9]{0,20}(\d{2,5})"#, in: html),
                  let val = Int(explicit), val > 0 {
            regularPrice = val
        }

        // 出版年份：優先讀 JSON-LD `datePublished`，其次從商品規格擷取「出版日：</span>2026/12/25」或「出版日期：2024/...」
        var publishedYear: Int?
        if let dp = bookDict["datePublished"] as? String,
           let yStr = HTMLParsingHelper.firstMatch(pattern: #"(19\d{2}|20\d{2})"#, in: dp),
           let y = Int(yStr), (1950...2100).contains(y) {
            publishedYear = y
        } else if let yStr = HTMLParsingHelper.firstMatch(pattern: #"出版日(?:期)?[\s\S]{0,40}?(19\d{2}|20\d{2})"#, in: html),
                  let y = Int(yStr), (1950...2100).contains(y) {
            publishedYear = y
        }

        return BookLookupResult(
            isbn: pageISBN.isEmpty ? target : pageISBN,
            found: true,
            title: parsed.title,
            series: parsed.series,
            volume: parsed.volume,
            author: AuthorNormalizer.clean(authorName),
            publisher: publisherName,
            edition: parsed.edition,
            kind: parsed.kind,
            coverURL: coverURL,
            description: descriptionText,
            descriptionSource: descriptionText != nil ? "金石堂" : nil,
            price: regularPrice,
            priceNote: nil,
            publishedYear: publishedYear,
            source: "金石堂",
            sourceLanguage: .taiwan
        )
    }
}
