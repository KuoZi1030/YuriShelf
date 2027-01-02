import Foundation

/// 規格第 4 節與第 6 節核心書目查詢、補齊、最新集數與市面百合探索服務。
public final class TaiwanBookLookupService: Sendable {
    public let http: HTTPClientProtocol
    private let tcsb: TcsbScraper
    private let kingstone: KingstoneScraper
    private let sanmin: SanminScraper
    private let kadokawa: KadokawaScraper
    private let openLibrary: OpenLibraryClient
    private let googleBooks: GoogleBooksClient

    public init(http: HTTPClientProtocol = URLSessionHTTPClient()) {
        self.http = http
        self.tcsb = TcsbScraper(http: http)
        self.kingstone = KingstoneScraper(http: http)
        self.sanmin = SanminScraper(http: http)
        self.kadokawa = KadokawaScraper(http: http)
        self.openLibrary = OpenLibraryClient(http: http)
        self.googleBooks = GoogleBooksClient(http: http)
    }

    // MARK: - 1. lookupIsbn (台灣優先 Waterfall)

    public func lookupIsbn(_ rawISBN: String) async -> BookLookupResult {
        let isbn = ISBNUtility.digitsOnly(rawISBN)
        guard !isbn.isEmpty else { return .notFound(isbn: rawISBN) }

        // 第一、二順位併發查詢：墊腳石（主力封面＋定價）＋ 金石堂（主力書目＋作者＋出版社＋簡介）
        async let tcsbTask = tcsb.lookup(isbn: isbn)
        async let kingstoneTask = kingstone.lookup(isbn: isbn)
        let (tcsbRes, ksRes) = await (tcsbTask, kingstoneTask)

        var merged = mergeTaiwanPrimary(isbn: isbn, tcsb: tcsbRes, kingstone: ksRes)

        // 若封面來自金石堂，先做 HEAD 驗證攔截 HTTP 403 死圖，讓後續角川／三民備援可順利補圖
        if var current = merged,
           tcsbRes?.coverURL == nil,
           let ksCover = current.coverURL,
           ksCover.contains("assets.kingstone.com.tw"),
           let url = URL(string: ksCover),
           !(await http.isReachableImage(url: url)) {
            current.coverURL = nil
            merged = current
        }

        // 第三、四順位：若尚未找到，或缺少封面／定價／出版年份，或為台灣角川且墊腳石未提供封面 → 補查三民與台灣角川官網
        let isKadokawa = (merged?.publisher.contains("角川") == true) || isbn.hasPrefix("9786264") || isbn.hasPrefix("9786263") || isbn.hasPrefix("9789865")
        let needsKadokawa = (merged == nil)
            || (isKadokawa && (tcsbRes?.coverURL == nil || merged?.price == nil || merged?.coverURL == nil || merged?.publishedYear == nil))

        if needsKadokawa, let kadoRes = await kadokawa.lookup(isbn: isbn) {
            merged = mergeKadokawa(existing: merged, kadokawa: kadoRes, preferKadokawaCover: tcsbRes?.coverURL == nil)
        }

        if var current = merged, current.coverURL == nil {
            if let sanminCover = await sanmin.fetchCoverBackup(isbn: isbn) {
                current.coverURL = sanminCover
                if !current.source.contains("三民") {
                    current.source = current.source.isEmpty ? "三民" : "\(current.source) / 三民"
                }
                merged = current
            }
        }

        if let foundTW = merged {
            return foundTW
        }

        // 第五順位：外文書備援（Open Library -> Google Books），命中必標外國來源
        if let olRes = await openLibrary.lookup(isbn: isbn) {
            return olRes
        }
        if let gbRes = await googleBooks.lookup(isbn: isbn) {
            return gbRes
        }

        // 查無資料：誠實回傳 notFound，保留 ISBN 供使用者手動填寫
        return .notFound(isbn: isbn)
    }

    private func mergeTaiwanPrimary(isbn: String, tcsb: BookLookupResult?, kingstone: BookLookupResult?) -> BookLookupResult? {
        guard tcsb != nil || kingstone != nil else { return nil }

        let title = firstNonEmpty(kingstone?.title, tcsb?.title)
        let series = firstNonEmpty(kingstone?.series, tcsb?.series, title)
        let volume = firstNonEmpty(kingstone?.volume, tcsb?.volume)
        let author = firstNonEmpty(kingstone?.author, tcsb?.author)
        let publisher = firstNonEmpty(kingstone?.publisher, tcsb?.publisher)
        let edition = firstNonEmptyOptional(kingstone?.edition, tcsb?.edition)
        let kind: BookKind = (kingstone?.kind.isKnown == true) ? kingstone!.kind : (tcsb?.kind ?? .unknown)

        // 封面：墊腳石優先（可繞過金石堂 restricted.jpg），金石堂次之
        let coverURL = firstNonEmptyOptional(tcsb?.coverURL, kingstone?.coverURL)

        // 定價：墊腳石原價優先，金石堂原價次之
        let price = tcsb?.price ?? kingstone?.price
        let priceNote = (tcsb?.price != nil) ? tcsb?.priceNote : kingstone?.priceNote

        // 簡介：金石堂優先，墊腳石備援
        let description: String?
        let descriptionSource: String?
        if let ksDesc = kingstone?.description, !ksDesc.isEmpty {
            description = ksDesc
            descriptionSource = kingstone?.descriptionSource ?? "金石堂"
        } else if let tcDesc = tcsb?.description, !tcDesc.isEmpty {
            description = tcDesc
            descriptionSource = tcsb?.descriptionSource ?? "墊腳石"
        } else {
            description = nil
            descriptionSource = nil
        }

        var sources: [String] = []
        if tcsb != nil { sources.append("墊腳石") }
        if kingstone != nil { sources.append("金石堂") }

        return BookLookupResult(
            isbn: isbn,
            found: true,
            title: title,
            series: series,
            volume: volume,
            author: author,
            publisher: publisher,
            edition: edition,
            kind: kind,
            coverURL: coverURL,
            description: description,
            descriptionSource: descriptionSource,
            price: price,
            priceNote: priceNote,
            publishedYear: kingstone?.publishedYear ?? tcsb?.publishedYear,
            source: sources.joined(separator: " / "),
            sourceLanguage: .taiwan
        )
    }

    private func mergeKadokawa(existing: BookLookupResult?, kadokawa: BookLookupResult, preferKadokawaCover: Bool) -> BookLookupResult {
        guard var base = existing else {
            return kadokawa
        }
        if base.title.isEmpty { base.title = kadokawa.title }
        if base.series.isEmpty { base.series = kadokawa.series }
        if base.volume.isEmpty { base.volume = kadokawa.volume }
        if base.author.isEmpty { base.author = kadokawa.author }
        if base.publisher.isEmpty { base.publisher = kadokawa.publisher }
        if base.edition == nil { base.edition = kadokawa.edition }
        if !base.kind.isKnown { base.kind = kadokawa.kind }

        // 台灣角川官網封面優先補齊（如 9786264455459：封面補自台灣角川官網、簡介自金石堂）
        if let kCover = kadokawa.coverURL, (base.coverURL == nil || preferKadokawaCover) {
            base.coverURL = kCover
        }
        if base.price == nil || base.priceNote != nil, let kPrice = kadokawa.price {
            base.price = kPrice
            base.priceNote = nil
        }
        if base.description == nil, let kDesc = kadokawa.description {
            base.description = kDesc
            base.descriptionSource = kadokawa.descriptionSource ?? "台灣角川"
        }
        if base.publishedYear == nil, let kYear = kadokawa.publishedYear {
            base.publishedYear = kYear
        }
        if !base.source.contains("台灣角川") {
            base.source = base.source.isEmpty ? "台灣角川" : "\(base.source) / 台灣角川"
        }
        return base
    }

    // MARK: - 2. searchCatalog (購買檢查與待買擴大書目搜尋)

    public func searchCatalog(query: String, ownedBooks: [Book] = []) async -> [BookLookupResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // 若輸入為純 ISBN-13，直接走精準 ISBN Waterfall
        let digits = ISBNUtility.digitsOnly(trimmed)
        if ISBNUtility.isValidISBN13(digits) {
            var exact = await lookupIsbn(digits)
            if exact.found {
                exact.isAlreadyOwned = DuplicateDetector.findDuplicate(
                    isbn: exact.isbn, series: exact.series, volume: exact.volume, kind: exact.kind, in: ownedBooks
                ) != nil
                return [exact]
            }
            return []
        }

        async let tcsbTask = tcsb.search(keyword: trimmed)
        async let ksTask = kingstone.search(keyword: trimmed, maxResults: 24)
        let (tcsbItems, ksItems) = await (tcsbTask, ksTask)

        let merged = Self.mergeSearchResults(tcsbItems + ksItems)

        let tagged = merged.map { item -> BookLookupResult in
            var copy = item
            copy.isAlreadyOwned = DuplicateDetector.findDuplicate(
                isbn: copy.isbn, series: copy.series, volume: copy.volume, kind: copy.kind, in: ownedBooks
            ) != nil
            return copy
        }

        return VolumeSorter.sortLookupResults(tagged)
    }

    /// 智慧合併來自墊腳石（含 ISBN／原價／封面）與金石堂（含作者／出版社／類型）的同一本書搜尋結果：
    /// - 嚴格隔離小說與漫畫、區分特裝版／首刷限定版與普通版
    /// - 優先保留原價定價（`priceNote == nil`），絕不用折扣售價覆蓋原價
    public static func mergeSearchResults(_ items: [BookLookupResult]) -> [BookLookupResult] {
        var merged: [BookLookupResult] = []

        func canonicalEdition(_ raw: String?) -> String {
            let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == "限" || trimmed == "完" || trimmed == "限・完" {
                return ""
            }
            return trimmed
        }

        func isSameVolume(_ a: String, _ b: String) -> Bool {
            let ka = VolumeSortKey(volume: a)
            let kb = VolumeSortKey(volume: b)
            if ka.category == 0 && kb.category == 0 {
                return ka.numericValue == kb.numericValue
            }
            return ka.text == kb.text
        }

        func isSameBook(_ lhs: BookLookupResult, _ rhs: BookLookupResult) -> Bool {
            if !lhs.isbn.isEmpty && !rhs.isbn.isEmpty && lhs.isbn == rhs.isbn {
                return true
            }
            let s1 = DuplicateDetector.normalizeForMatch(lhs.seriesKey.series)
            let s2 = DuplicateDetector.normalizeForMatch(rhs.seriesKey.series)
            guard !s1.isEmpty && s1 == s2 else { return false }
            guard isSameVolume(lhs.volume, rhs.volume) else { return false }
            // 小說與漫畫若兩邊皆明確不同，絕不可合併
            if lhs.kind.isKnown && rhs.kind.isKnown && lhs.kind != rhs.kind {
                return false
            }
            // 特裝版／首刷限定版等與普通版維持分開，避免不同版本與價格混淆
            if canonicalEdition(lhs.edition) != canonicalEdition(rhs.edition) {
                return false
            }
            return true
        }

        for item in items {
            if let idx = merged.firstIndex(where: { isSameBook($0, item) }) {
                var existing = merged[idx]
                if existing.isbn.isEmpty && !item.isbn.isEmpty { existing.isbn = item.isbn }
                if existing.author.isEmpty && !item.author.isEmpty { existing.author = item.author }
                if existing.publisher.isEmpty && !item.publisher.isEmpty { existing.publisher = item.publisher }
                if existing.coverURL == nil, let cover = item.coverURL { existing.coverURL = cover }
                if !existing.kind.isKnown && item.kind.isKnown { existing.kind = item.kind }
                if existing.description == nil, let desc = item.description {
                    existing.description = desc
                    existing.descriptionSource = item.descriptionSource
                }
                if existing.publishedYear == nil, let year = item.publishedYear {
                    existing.publishedYear = year
                }
                // 優先保留原價定價（priceNote == nil），僅在沒有原價時補上售價
                if let incomingPrice = item.price {
                    let existingHasRegular = (existing.price != nil && existing.priceNote == nil)
                    let incomingIsRegular = (item.priceNote == nil)
                    if !existingHasRegular && (incomingIsRegular || existing.price == nil) {
                        existing.price = incomingPrice
                        existing.priceNote = item.priceNote
                    }
                }
                if !item.source.isEmpty && !existing.source.contains(item.source) {
                    existing.source = existing.source.isEmpty ? item.source : "\(existing.source) / \(item.source)"
                }
                merged[idx] = existing
            } else {
                merged.append(item)
            }
        }
        return merged
    }

    // MARK: - 3. findVolume (補齊缺集的封面／定價／ISBN)

    public func findVolume(series: String, volume: Int, kind: BookKind) async -> BookLookupResult? {
        let kindSuffix = kind.isKnown ? " \(kind.displayName)" : ""
        let query = "\(series) \(volume)\(kindSuffix)"
        let candidates = await searchCatalog(query: query)
        let normTargetSeries = DuplicateDetector.normalizeForMatch(series)

        let matched = candidates.first { item in
            let itemSeries = DuplicateDetector.normalizeForMatch(item.series)
            let seriesMatch = itemSeries.contains(normTargetSeries) || normTargetSeries.contains(itemSeries)
            let volMatch = item.volumeSortKey.integerVolume == volume
            let kindMatch = !kind.isKnown || !item.kind.isKnown || item.kind == kind
            return seriesMatch && volMatch && kindMatch
        }

        if let matched, !matched.isbn.isEmpty {
            let full = await lookupIsbn(matched.isbn)
            if full.found { return full }
        }
        return matched
    }

    /// 依 ISBN 或「書名＋集數」即時補抓書籍完整故事簡介、ISBN、出版社與原價（供待買／購買管道頁使用）。
    public func fetchBookDetail(
        title: String,
        volume: String?,
        isbn: String?,
        kind: BookKind = .unknown
    ) async -> BookLookupResult? {
        let digits = ISBNUtility.digitsOnly(isbn ?? "")
        if ISBNUtility.isValidISBN13(digits) {
            let byISBN = await lookupIsbn(digits)
            if byISBN.found { return byISBN }
        }

        if let ksDetail = await kingstone.lookupByTitle(title: title, volume: volume, kind: kind) {
            var merged = ksDetail
            // 驗證金石堂封面網址是否真的可下載（攔截 HTTP 403 死圖）
            if let ksCover = merged.coverURL,
               ksCover.contains("assets.kingstone.com.tw"),
               let coverURLObj = URL(string: ksCover) {
                let reachable = await http.isReachableImage(url: coverURLObj)
                if !reachable {
                    merged.coverURL = nil
                }
            }
            // 若金石堂拿到了 ISBN 但缺定價／封面／簡介，向墊腳石補齊
            if !merged.isbn.isEmpty && (merged.price == nil || merged.coverURL == nil || merged.description == nil) {
                if let tcsbRes = await tcsb.lookup(isbn: merged.isbn) {
                    if merged.price == nil, let p = tcsbRes.price {
                        merged.price = p
                        merged.priceNote = tcsbRes.priceNote
                    }
                    if merged.coverURL == nil { merged.coverURL = tcsbRes.coverURL }
                    if merged.description == nil, let d = tcsbRes.description {
                        merged.description = d
                        merged.descriptionSource = tcsbRes.descriptionSource
                    }
                }
            }
            // 若仍缺封面（例如金石堂為 restricted.jpg / 403 死圖且墊腳石查不到該集 ISBN），用書名（含主標備援）從墊腳石補同系列封面
            if merged.coverURL == nil {
                if let coverHit = await findTcsbCoverMatch(for: title) {
                    merged.coverURL = coverHit.coverURL
                    if merged.isbn.isEmpty && !coverHit.isbn.isEmpty {
                        merged.isbn = coverHit.isbn
                    }
                }
            }
            if merged.coverURL == nil && !merged.isbn.isEmpty {
                merged.coverURL = await sanmin.fetchCoverBackup(isbn: merged.isbn)
            }
            return merged
        }

        let cleanTitle = EbookCleaner.clean(title)
            .replacingOccurrences(of: #"(?i)\s*(?:完|END)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        let query = (volume?.isEmpty == false) ? "\(cleanTitle) \(volume!)" : cleanTitle
        let normTarget = DuplicateDetector.normalizeForMatch(cleanTitle)
        let tcsbHits = await tcsb.search(keyword: query)
        if let direct = tcsbHits.first(where: { hit in
            let normHit = DuplicateDetector.normalizeForMatch(hit.series)
            return normHit == normTarget || normHit.contains(normTarget) || normTarget.contains(normHit)
        }) {
            return direct
        }
        return await findTcsbCoverMatch(for: cleanTitle)
    }

    /// 用完整書名與前段主標題備援搜尋墊腳石，精準比對同系列可用封面（解決全形 `～` 或長副標導致墊腳石查無結果的問題）。
    private func findTcsbCoverMatch(for rawTitle: String) async -> BookLookupResult? {
        let cleanTitle = EbookCleaner.clean(rawTitle)
            .replacingOccurrences(of: #"(?i)\s*(?:完|END)\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let normTarget = DuplicateDetector.normalizeForMatch(cleanTitle)
        guard normTarget.count >= 2 else { return nil }

        var queries = [cleanTitle]
        let separators = CharacterSet(charactersIn: "，,：:～~！!。？?　")
        if let firstClause = cleanTitle.components(separatedBy: separators).first?.trimmingCharacters(in: .whitespacesAndNewlines),
           firstClause.count >= 4,
           firstClause != cleanTitle {
            queries.append(firstClause)
        }

        for q in queries {
            let hits = await tcsb.search(keyword: q)
            if let matched = hits.first(where: { hit in
                guard let cover = hit.coverURL, !cover.isEmpty else { return false }
                let normHit = DuplicateDetector.normalizeForMatch(hit.series)
                if normHit == normTarget { return true }
                if normTarget.count >= 4 && (normHit.hasPrefix(normTarget) || normTarget.hasPrefix(normHit)) { return true }
                let normQ = DuplicateDetector.normalizeForMatch(q)
                return normQ.count >= 5 && normHit.hasPrefix(normQ) && normTarget.hasPrefix(normQ)
            }) {
                return matched
            }
        }
        return nil
    }

    // MARK: - 4. latestVolumes (小說與漫畫分開查證台版最新集數，查不到不寫入)

    public func latestVolumes(for seriesKeys: [SeriesKey]) async -> [SeriesLatest] {
        var results: [SeriesLatest] = []
        for key in seriesKeys {
            guard !key.series.isEmpty else { continue }
            let query = key.kind.isKnown ? "\(key.series) \(key.kind.displayName)" : key.series
            let candidates = await searchCatalog(query: query)
            let normTarget = DuplicateDetector.normalizeForMatch(key.series)

            let validVolumes = candidates.compactMap { item -> Int? in
                let itemSeries = DuplicateDetector.normalizeForMatch(item.series)
                guard itemSeries == normTarget || itemSeries.hasPrefix(normTarget) else { return nil }
                // 嚴格隔離小說與漫畫：例《每週密會》漫畫最新 1，絕不可誤抓小說最新 9
                if key.kind.isKnown {
                    if item.kind.isKnown && item.kind != key.kind { return nil }
                    if !item.kind.isKnown {
                        // 無明確分類時保守排除，避免跨類型誤判
                        return nil
                    }
                }
                return item.volumeSortKey.integerVolume
            }

            if let maxVol = validVolumes.max(), maxVol > 0 {
                results.append(SeriesLatest(
                    series: key.series,
                    kind: key.kind,
                    latestVolume: maxVol,
                    source: "台灣書目查證",
                    checkedAt: Date()
                ))
            }
        }
        return results
    }

    // MARK: - 5. Backfill (封面／簡介／定價／類型背景回填)

    public func backfillBooks(_ books: [Book], repository: BookRepository) async -> Int {
        var updatedCount = 0
        for var book in books {
            guard !book.isbn.isEmpty else { continue }
            let needsCover = (book.coverPath == nil && book.coverURL == nil)
            let needsDesc = (book.description == nil)
            let needsPrice = (book.price == nil)
            let needsKind = (!book.kind.isKnown)
            guard needsCover || needsDesc || needsPrice || needsKind else { continue }

            let result = await lookupIsbn(book.isbn)
            guard result.found else { continue }

            var changed = false
            if needsCover, let coverURL = result.coverURL {
                book.coverURL = coverURL
                if let url = URL(string: coverURL),
                   let resp = try? await http.get(url: url),
                   resp.statusCode == 200, !resp.data.isEmpty,
                   let filename = try? repository.saveCoverData(resp.data, for: book.id) {
                    book.coverPath = filename
                }
                changed = true
            }
            if needsDesc, let desc = result.description {
                book.description = desc
                book.descriptionSource = result.descriptionSource
                changed = true
            }
            if needsPrice, let price = result.price {
                book.price = price
                book.priceNote = result.priceNote
                changed = true
            }
            if needsKind, result.kind.isKnown {
                book.kind = result.kind
                changed = true
            }

            if changed {
                _ = try? repository.updateBook(book)
                updatedCount += 1
            }
        }
        return updatedCount
    }

    /// 下載遠端封面並快取到共享 App Group 目錄（讓主 App 與 Widget 離線也能顯示）。
    public func cacheCoverIfNeeded(for book: Book, repository: BookRepository) async -> Book {
        guard book.coverPath == nil,
              let urlStr = book.coverURL,
              let url = URL(string: urlStr),
              let resp = try? await http.get(url: url),
              resp.statusCode == 200,
              !resp.data.isEmpty else {
            return book
        }
        var updated = book
        if let filename = try? repository.saveCoverData(resp.data, for: book.id) {
            updated.coverPath = filename
            _ = try? repository.updateBook(updated)
        }
        return updated
    }

    // MARK: - 6. Discover (市面百合作品：每週一自動更新或手動更新，排除已擁有系列)

    public static func shouldAutoRefreshDiscover(lastRefreshed: Date?, now: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> Bool {
        guard let lastRefreshed else { return true }
        // 尋找最近一個週一 00:00（weekday == 2）
        var comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        comps.weekday = 2 // Monday
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        guard let latestMonday = calendar.date(from: comps) else {
            return now.timeIntervalSince(lastRefreshed) > 7 * 86400
        }
        let targetMonday = latestMonday <= now ? latestMonday : (calendar.date(byAdding: .day, value: -7, to: latestMonday) ?? latestMonday)
        return lastRefreshed < targetMonday
    }

    public func refreshDiscover(ownedBooks: [Book], repository: BookRepository) async -> [DiscoverItem] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())

        // 以金石堂官方 GL/百合漫畫（pba）與 GL/百合輕小說（rca）分類專區作為純淨市面清單（墊腳石僅作後續精準補圖，避免模糊搜尋混入非百合書）
        async let glManga = kingstone.fetchCategory(code: "pba", forcedKind: .manga, maxResults: 60)
        async let glNovel = kingstone.fetchCategory(code: "rca", forcedKind: .novel, maxResults: 60)
        let (r1, r2) = await (glManga, glNovel)

        let ownedSeriesNorm = Set(ownedBooks.map { DuplicateDetector.normalizeForMatch($0.series) })
        let ownedSeriesKeys = Set(ownedBooks.map { "\(DuplicateDetector.normalizeForMatch($0.series))|\($0.kind.rawValue)" })

        var bySeries: [String: (item: BookLookupResult, maxVol: Int?)] = [:]
        for raw in (r1 + r2) {
            if NonBookFilter.isNonBook(title: raw.title) || NonBookFilter.isNonBook(title: raw.series) {
                continue
            }
            let normSeries = DuplicateDetector.normalizeForMatch(raw.series)
            guard !normSeries.isEmpty else { continue }
            let kindKey = "\(normSeries)|\(raw.kind.rawValue)"
            // 排除使用者書庫已擁有之系列
            if ownedSeriesKeys.contains(kindKey) || (!raw.kind.isKnown && ownedSeriesNorm.contains(normSeries)) {
                continue
            }
            let vol = raw.volumeSortKey.integerVolume
            if let existing = bySeries[kindKey] {
                let bestMax = max(existing.maxVol ?? 0, vol ?? 0)
                var merged = existing.item
                if merged.coverURL == nil { merged.coverURL = raw.coverURL }
                if merged.author.isEmpty { merged.author = raw.author }
                if merged.publisher.isEmpty { merged.publisher = raw.publisher }
                if merged.price == nil { merged.price = raw.price }
                if merged.isbn.isEmpty { merged.isbn = raw.isbn }
                bySeries[kindKey] = (merged, bestMax > 0 ? bestMax : nil)
            } else {
                bySeries[kindKey] = (raw, vol)
            }
        }

        var items: [DiscoverItem] = bySeries.values.map { pair in
            let item = pair.item
            let volLabel = pair.maxVol.map { "最新第 \($0) 集" }
            return DiscoverItem(
                id: "\(DuplicateDetector.normalizeForMatch(item.series))|\(item.kind.rawValue)",
                title: item.series,
                series: item.series,
                author: item.author,
                publisher: item.publisher,
                kind: item.kind,
                latestVolume: pair.maxVol,
                volumeLabel: volLabel,
                price: item.price,
                coverURL: item.coverURL,
                source: item.source,
                description: item.description,
                isbn: item.isbn.isEmpty ? nil : item.isbn,
                dataDate: today
            )
        }.sorted { lhs, rhs in
            if lhs.kind.sortRank != rhs.kind.sortRank { return lhs.kind.sortRank < rhs.kind.sortRank }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }

        // 第一步：快速併發 HEAD 驗證金石堂封面網址，攔截回傳 HTTP 403/404 的死圖，讓後續墊腳石補圖接手
        let ksCoverIndices = items.indices.filter {
            items[$0].coverURL?.contains("assets.kingstone.com.tw/book/images/product/") == true
        }
        if !ksCoverIndices.isEmpty {
            let httpRef = self.http
            let checkBatchSize = 16
            for batchStart in stride(from: 0, to: ksCoverIndices.count, by: checkBatchSize) {
                let batch = ksCoverIndices[batchStart..<min(batchStart + checkBatchSize, ksCoverIndices.count)]
                let deadIndices: [Int] = await withTaskGroup(of: (Int, Bool).self) { group in
                    for idx in batch {
                        guard let raw = items[idx].coverURL, let url = URL(string: raw) else { continue }
                        group.addTask {
                            let ok = await httpRef.isReachableImage(url: url)
                            return (idx, ok)
                        }
                    }
                    var dead: [Int] = []
                    for await (idx, ok) in group {
                        if !ok { dead.append(idx) }
                    }
                    return dead
                }
                for idx in deadIndices {
                    items[idx].coverURL = nil
                }
            }
        }

        // 第二步：對金石堂 (限) 遮蔽封面（restricted.jpg）或死圖（403）的作品，分批以墊腳石精準比對補抓封面（同時回填 ISBN 與原價）
        let missingCoverIndices = items.indices.filter { items[$0].coverURL == nil }
        if !missingCoverIndices.isEmpty {
            let batchSize = 8
            for batchStart in stride(from: 0, to: missingCoverIndices.count, by: batchSize) {
                let batch = missingCoverIndices[batchStart..<min(batchStart + batchSize, missingCoverIndices.count)]
                let enriched: [(Int, BookLookupResult)] = await withTaskGroup(of: (Int, BookLookupResult?).self) { group in
                    for idx in batch {
                        let targetTitle = items[idx].series
                        group.addTask {
                            let matched = await self.findTcsbCoverMatch(for: targetTitle)
                            return (idx, matched)
                        }
                    }
                    var found: [(Int, BookLookupResult)] = []
                    for await (idx, hit) in group {
                        if let hit { found.append((idx, hit)) }
                    }
                    return found
                }
                for (idx, hit) in enriched {
                    if let coverURL = hit.coverURL {
                        items[idx].coverURL = coverURL
                    }
                    if items[idx].isbn == nil && !hit.isbn.isEmpty {
                        items[idx].isbn = hit.isbn
                    }
                    if let regPrice = hit.price, hit.priceNote == nil {
                        items[idx].price = regPrice
                    }
                }
            }
        }

        if !items.isEmpty {
            try? repository.replaceDiscoverItems(items, refreshedAt: Date())
        }
        return items
    }

    // MARK: - Helpers

    private func firstNonEmpty(_ values: String?...) -> String {
        for v in values {
            if let s = v?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                return s
            }
        }
        return ""
    }

    private func firstNonEmptyOptional(_ values: String?...) -> String? {
        for v in values {
            if let s = v?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                return s
            }
        }
        return nil
    }
}
