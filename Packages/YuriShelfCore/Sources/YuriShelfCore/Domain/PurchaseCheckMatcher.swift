import Foundation

/// 購買檢查文字搜尋精準匹配引擎：
/// - 當使用者輸入帶有明確集數的查詢（例如「安達與島村 8」）時，嚴格鎖定該集數作為判定主角，
///   絕不會誤拿搜尋結果第一筆（例如第 3 集）回報「已經有了」。
/// - 若線上書目有對應集數，自動將該集置頂；若線上無該集，也會依本機書庫精準給出該集的已擁有／未擁有判定。
public enum PurchaseCheckMatcher {
    public struct Selection: Sendable {
        public let inspectedItem: BookLookupResult?
        public let matchedOwnedBook: Book?
        public let orderedCatalogResults: [BookLookupResult]

        public init(
            inspectedItem: BookLookupResult?,
            matchedOwnedBook: Book?,
            orderedCatalogResults: [BookLookupResult]
        ) {
            self.inspectedItem = inspectedItem
            self.matchedOwnedBook = matchedOwnedBook
            self.orderedCatalogResults = orderedCatalogResults
        }
    }

    public static func selectBestMatch(
        for rawQuery: String,
        from results: [BookLookupResult],
        ownedBooks: [Book]
    ) -> Selection {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = TitleNormalizer.parse(rawTitle: trimmed)
        let querySeriesNorm = DuplicateDetector.normalizeForMatch(
            TitleNormalizer.canonicalSeriesForGrouping(parsed.series)
        )
        let hasExplicitVolume = !parsed.volume.isEmpty

        if !results.isEmpty {
            let scored: [(index: Int, item: BookLookupResult, exactVol: Bool, score: Int)] = results.enumerated().map { idx, item in
                let exactVol = hasExplicitVolume && volumesMatch(item.volume, parsed.volume)
                let seriesScore = seriesMatchScore(candidate: item.series, queryNorm: querySeriesNorm)
                var score = seriesScore
                if exactVol { score += 1000 }
                if parsed.kind.isKnown {
                    if item.kind == parsed.kind {
                        score += 200
                    } else if item.kind.isKnown {
                        score -= 150
                    }
                }
                if let url = item.coverURL, !url.isEmpty { score += 10 }
                if item.price != nil { score += 5 }
                return (idx, item, exactVol, score)
            }

            if hasExplicitVolume {
                let exactMatches = scored.filter(\.exactVol).sorted { lhs, rhs in
                    if lhs.score != rhs.score { return lhs.score > rhs.score }
                    return lhs.index < rhs.index
                }
                let others = scored.filter { !$0.exactVol }.sorted { $0.index < $1.index }
                let reordered = exactMatches.map(\.item) + others.map(\.item)

                if let best = exactMatches.first?.item {
                    let owned = DuplicateDetector.findDuplicate(
                        isbn: best.isbn,
                        series: best.series,
                        volume: best.volume,
                        kind: best.kind,
                        in: ownedBooks
                    )?.matchedBook
                    return Selection(
                        inspectedItem: best,
                        matchedOwnedBook: owned,
                        orderedCatalogResults: reordered
                    )
                }

                // 線上書目未回傳該指定集數：絕不誤報其他集數為「已經有了」，改對該集做精準本機比對
                let inferredKind = inferKind(parsedKind: parsed.kind, results: results, querySeriesNorm: querySeriesNorm)
                let localExact = DuplicateDetector.findDuplicate(
                    isbn: "",
                    series: parsed.series,
                    volume: parsed.volume,
                    kind: inferredKind,
                    in: ownedBooks
                )?.matchedBook

                if let localExact {
                    return Selection(
                        inspectedItem: makeLocalLookupResult(from: localExact),
                        matchedOwnedBook: localExact,
                        orderedCatalogResults: reordered
                    )
                }

                let reference = scored.max(by: { $0.score < $1.score })?.item
                let syntheticUnowned = BookLookupResult(
                    isbn: "",
                    found: true,
                    title: reference?.series.isEmpty == false ? reference!.series : parsed.series,
                    series: reference?.series.isEmpty == false ? reference!.series : parsed.series,
                    volume: parsed.volume,
                    author: reference?.author ?? "",
                    publisher: reference?.publisher ?? "",
                    edition: parsed.edition,
                    kind: inferredKind,
                    coverURL: nil,
                    price: nil,
                    source: "查詢判定",
                    isAlreadyOwned: false
                )
                return Selection(
                    inspectedItem: syntheticUnowned,
                    matchedOwnedBook: nil,
                    orderedCatalogResults: reordered
                )
            } else {
                // 未指定集數（僅搜系列名）：依系列相關度分層置頂，同層保留集數由小到大排序
                let relevanceOrdered = scored.sorted { lhs, rhs in
                    let lhsTier = relevanceTier(for: lhs.item.series, queryNorm: querySeriesNorm)
                    let rhsTier = relevanceTier(for: rhs.item.series, queryNorm: querySeriesNorm)
                    if lhsTier != rhsTier { return lhsTier > rhsTier }
                    return lhs.index < rhs.index
                }.map(\.item)

                let best = scored.max { lhs, rhs in
                    if lhs.score != rhs.score { return lhs.score < rhs.score }
                    return lhs.index > rhs.index
                }?.item ?? relevanceOrdered[0]

                let owned = DuplicateDetector.findDuplicate(
                    isbn: best.isbn,
                    series: best.series,
                    volume: best.volume,
                    kind: best.kind,
                    in: ownedBooks
                )?.matchedBook
                return Selection(
                    inspectedItem: best,
                    matchedOwnedBook: owned,
                    orderedCatalogResults: relevanceOrdered
                )
            }
        }

        // 線上完全查無結果：對本機書庫進行精準比對
        if hasExplicitVolume {
            if let localExact = DuplicateDetector.findDuplicate(
                isbn: "",
                series: parsed.series,
                volume: parsed.volume,
                kind: parsed.kind,
                in: ownedBooks
            )?.matchedBook {
                return Selection(
                    inspectedItem: makeLocalLookupResult(from: localExact),
                    matchedOwnedBook: localExact,
                    orderedCatalogResults: []
                )
            }
            // 同系列在本機存在，但使用者問的這集確實還沒收
            let sameSeriesBook = ownedBooks.first { book in
                seriesMatchScore(candidate: book.series, queryNorm: querySeriesNorm) >= 70
                    && (!parsed.kind.isKnown || !book.kind.isKnown || book.kind == parsed.kind)
            }
            if let sameSeriesBook {
                let syntheticUnowned = BookLookupResult(
                    isbn: "",
                    found: true,
                    title: sameSeriesBook.series,
                    series: sameSeriesBook.series,
                    volume: parsed.volume,
                    author: sameSeriesBook.author,
                    publisher: sameSeriesBook.publisher,
                    edition: parsed.edition,
                    kind: parsed.kind.isKnown ? parsed.kind : sameSeriesBook.kind,
                    coverURL: nil,
                    price: nil,
                    source: "本機書庫比對",
                    isAlreadyOwned: false
                )
                return Selection(
                    inspectedItem: syntheticUnowned,
                    matchedOwnedBook: nil,
                    orderedCatalogResults: []
                )
            }
            return Selection(inspectedItem: nil, matchedOwnedBook: nil, orderedCatalogResults: [])
        } else {
            let localHits = ownedBooks.filter { book in
                book.title.localizedCaseInsensitiveContains(trimmed)
                    || book.series.localizedCaseInsensitiveContains(trimmed)
                    || (!querySeriesNorm.isEmpty && seriesMatchScore(candidate: book.series, queryNorm: querySeriesNorm) >= 70)
            }
            if let local = localHits.first {
                return Selection(
                    inspectedItem: makeLocalLookupResult(from: local),
                    matchedOwnedBook: local,
                    orderedCatalogResults: []
                )
            }
            return Selection(inspectedItem: nil, matchedOwnedBook: nil, orderedCatalogResults: [])
        }
    }

    private static func volumesMatch(_ lhs: String, _ rhs: String) -> Bool {
        let a = VolumeSortKey(volume: lhs)
        let b = VolumeSortKey(volume: rhs)
        guard !a.text.isEmpty && !b.text.isEmpty else { return false }
        if a.category == 0 && b.category == 0 {
            return a.numericValue == b.numericValue
        }
        return a.text.caseInsensitiveCompare(b.text) == .orderedSame
    }

    private static func seriesMatchScore(candidate: String, queryNorm: String) -> Int {
        guard !queryNorm.isEmpty else { return 0 }
        let candNorm = DuplicateDetector.normalizeForMatch(
            TitleNormalizer.canonicalSeriesForGrouping(candidate)
        )
        guard !candNorm.isEmpty else { return 0 }
        if candNorm == queryNorm { return 100 }
        if candNorm.hasPrefix(queryNorm) || queryNorm.hasPrefix(candNorm) { return 70 }
        if candNorm.contains(queryNorm) || queryNorm.contains(candNorm) { return 40 }
        return 0
    }

    private static func relevanceTier(for series: String, queryNorm: String) -> Int {
        let score = seriesMatchScore(candidate: series, queryNorm: queryNorm)
        if score >= 70 { return 2 }
        if score >= 40 { return 1 }
        return 0
    }

    private static func inferKind(
        parsedKind: BookKind,
        results: [BookLookupResult],
        querySeriesNorm: String
    ) -> BookKind {
        if parsedKind.isKnown { return parsedKind }
        let matchedKinds = results
            .filter { seriesMatchScore(candidate: $0.series, queryNorm: querySeriesNorm) >= 70 && $0.kind.isKnown }
            .map(\.kind)
        if let first = matchedKinds.first, matchedKinds.allSatisfy({ $0 == first }) {
            return first
        }
        return .unknown
    }

    private static func makeLocalLookupResult(from book: Book) -> BookLookupResult {
        BookLookupResult(
            isbn: book.isbn,
            found: true,
            title: book.title,
            series: book.series,
            volume: book.volume,
            author: book.author,
            publisher: book.publisher,
            edition: book.edition,
            kind: book.kind,
            coverURL: book.coverURL,
            price: book.price,
            source: "本機書庫",
            isAlreadyOwned: true
        )
    }
}
