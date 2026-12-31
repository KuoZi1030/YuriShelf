import Testing
@testable import YuriShelfCore

@Suite("全域排序、小說漫畫分離與缺集計算測試")
struct VolumeSortingAndMissingTests {
    @Test("全域集數由小到大（非字典序）")
    func globalVolumeAscendingOrder() {
        let books = [
            Book(title: "安達與島村", series: "安達與島村", volume: "10", kind: .novel),
            Book(title: "安達與島村", series: "安達與島村", volume: "2", kind: .novel),
            Book(title: "安達與島村", series: "安達與島村", volume: "1", kind: .novel),
            Book(title: "安達與島村", series: "安達與島村", volume: "3", kind: .novel)
        ]
        let sorted = VolumeSorter.sort(books)
        #expect(sorted.map(\.volume) == ["1", "2", "3", "10"])
    }

    @Test("同名小說與漫畫嚴格分離且不互判重複")
    func novelAndMangaStrictSeparation() {
        let novel1 = Book(title: "安達與島村", series: "安達與島村", volume: "1", isbn: "9780000000001", kind: .novel)
        let manga1 = Book(title: "安達與島村", series: "安達與島村", volume: "1", isbn: "9780000000002", kind: .manga)

        let groups = VolumeSorter.groupBySeries([novel1, manga1])
        #expect(groups.count == 2)
        #expect(groups.map(\.displayTitle) == ["安達與島村(小說)", "安達與島村(漫畫)"])

        #expect(DuplicateDetector.findDuplicate(for: manga1, in: [novel1]) == nil)

        let sameKindCandidate = Book(title: "安達與島村", series: "安達與島村", volume: "1", isbn: "9780000000099", kind: .novel)
        #expect(DuplicateDetector.findDuplicate(for: sameKindCandidate, in: [novel1]) != nil)
    }

    @Test("缺集優先規則完整覆蓋（區間合併、最新集數、非數字不誤判）")
    func missingVolumesAllSpecCases() {
        let books = [
            Book(title: "系列A", series: "系列A", volume: "4", kind: .manga),
            Book(title: "系列B", series: "系列B", volume: "1", kind: .manga),
            Book(title: "系列B", series: "系列B", volume: "3", kind: .manga),
            Book(title: "系列C", series: "系列C", volume: "1", kind: .novel),
            Book(title: "系列C", series: "系列C", volume: "2", kind: .novel),
            Book(title: "系列C", series: "系列C", volume: "3", kind: .novel),
            Book(title: "系列C", series: "系列C", volume: "4", kind: .novel),
            Book(title: "系列C", series: "系列C", volume: "5", kind: .novel),
            Book(title: "系列C", series: "系列C", volume: "6", kind: .novel),
            Book(title: "系列C", series: "系列C", volume: "7", kind: .novel),
            Book(title: "系列D", series: "系列D", volume: "1", kind: .manga),
            Book(title: "系列E", series: "系列E", volume: "上", kind: .novel),
            Book(title: "系列E", series: "系列E", volume: "下", kind: .novel)
        ]

        let latest = [
            SeriesLatest(series: "系列C", kind: .novel, latestVolume: 8, source: "金石堂"),
            SeriesLatest(series: "系列D", kind: .manga, latestVolume: 1, source: "金石堂")
        ]

        let missing = MissingVolumeCalculator.calculate(books: books, seriesLatest: latest)
        #expect(missing.count == 3)
        #expect(missing.map(\.seriesKey.series) == ["系列A", "系列B", "系列C"])
        #expect(missing[0].missingSummaryLabel == "缺第 1-3 集")
        #expect(missing[1].missingSummaryLabel == "缺第 2 集")
        #expect(missing[2].missingSummaryLabel == "缺第 8 集")
    }

    @Test("同系列換副標題或無空格黏連漏波浪號（如《每週密會》1-8 集）自動合併為同一系列且不誤報缺集")
    func multiArcSubtitlesMergeIntoSingleSeriesWithoutFalseMissing() {
        let books = [
            Book(title: "我買下了與她的每週密會~以五千圓為藉口，共度兩人時光~", volume: "1", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會~以五千圓為藉口，共度兩人時光~", volume: "2", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會~以五千圓為藉口，共度兩人時光~", volume: "3", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會~以五千圓為藉口，共度兩人時光~", volume: "4", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會～在一個屋簷下，屬於兩人的祕密～", volume: "5", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會在一個屋簷下，屬於兩人的祕密～", volume: "6", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會～在一個屋簷下，屬於兩人的祕密～", volume: "7", author: "羽田宇佐", kind: .novel),
            Book(title: "我買下了與她的每週密會～在一個屋簷下，屬於兩人的祕密～", volume: "8", author: "羽田宇佐", kind: .novel),
            // 同名漫畫仍應嚴格分離，外傳 SS 亦不可誤併
            Book(title: "我買下了與她的每週密會~以五千圓為藉口，共度兩人時光~", volume: "1", author: "羽田宇佐", kind: .manga),
            Book(title: "安達與島村", volume: "1", author: "入間人間", kind: .novel),
            Book(title: "安達與島村 SS", volume: "1", author: "入間人間", kind: .novel)
        ]

        let groups = VolumeSorter.groupBySeries(books)
        #expect(groups.count == 4)

        let weeklyNovel = groups.first(where: { $0.key.series == "我買下了與她的每週密會" && $0.key.kind == .novel })
        #expect(weeklyNovel != nil)
        #expect(weeklyNovel?.count == 8)
        #expect(weeklyNovel?.books.map(\.volume) == ["1", "2", "3", "4", "5", "6", "7", "8"])

        let weeklyManga = groups.first(where: { $0.key.series == "我買下了與她的每週密會" && $0.key.kind == .manga })
        #expect(weeklyManga?.count == 1)

        // 篩選該系列也應完整命中全部 8 本（含第 6 集）
        var criteria = LibraryFilterCriteria()
        criteria.selectedSeriesKeys = [weeklyNovel!.key]
        let filtered = LibraryFilterEngine.apply(criteria, to: books)
        #expect(filtered.count == 8)
        #expect(filtered.map(\.volume) == ["1", "2", "3", "4", "5", "6", "7", "8"])

        // 1-8 集齊全，絕不可誤報缺集
        let missing = MissingVolumeCalculator.calculate(books: books, seriesLatest: [])
        #expect(missing.isEmpty)
    }
}
