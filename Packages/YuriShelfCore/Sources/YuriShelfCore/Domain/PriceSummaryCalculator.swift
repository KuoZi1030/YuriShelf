import Foundation

/// 規格 5.4 價格整理統計結果。
public struct PriceSummary: Sendable {
    public struct BucketSubtotal: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let bookCount: Int
        public let pricedCount: Int
        public let totalPrice: Int
    }

    public enum PriceBasis: String, CaseIterable, Sendable {
        case listPrice
        case actualPaid
    }

    public let totalBooks: Int
    public let pricedBooksCount: Int
    public let totalPrice: Int
    public let averagePrice: Int
    public let paidRecordedCount: Int
    public let totalSavingsVsList: Int

    public let novelTotalPrice: Int
    public let novelCount: Int
    public let mangaTotalPrice: Int
    public let mangaCount: Int
    public let unknownKindTotalPrice: Int
    public let unknownKindCount: Int

    public let novelRatio: Double
    public let mangaRatio: Double

    public let seriesSubtotals: [BucketSubtotal]
    public let publisherSubtotals: [BucketSubtotal]
    public let topPricedBooks: [Book]
    public let unpricedBooks: [Book]
}

public enum PriceSummaryCalculator {
    public static func calculate(from books: [Book], basis: PriceSummary.PriceBasis = .listPrice) -> PriceSummary {
        let sortedBooks = VolumeSorter.sort(books)
        let priceFor: (Book) -> Int? = { book in
            switch basis {
            case .listPrice:
                return (book.price ?? 0) > 0 ? book.price : nil
            case .actualPaid:
                if let paid = book.paidPrice, paid >= 0 { return paid }
                return (book.price ?? 0) > 0 ? book.price : nil
            }
        }

        let pricedBooks = sortedBooks.filter { priceFor($0) != nil }
        let unpricedBooks = sortedBooks.filter { priceFor($0) == nil }

        let totalPrice = pricedBooks.reduce(0) { $0 + (priceFor($1) ?? 0) }
        let averagePrice = pricedBooks.isEmpty ? 0 : Int((Double(totalPrice) / Double(pricedBooks.count)).rounded())

        let paidRecordedBooks = sortedBooks.filter { $0.paidPrice != nil }
        let totalSavingsVsList = paidRecordedBooks.reduce(0) { acc, book in
            guard let list = book.price, list > 0, let paid = book.paidPrice else { return acc }
            return acc + (list - paid)
        }

        let novelBooks = sortedBooks.filter { $0.kind == .novel }
        let mangaBooks = sortedBooks.filter { $0.kind == .manga }
        let unknownBooks = sortedBooks.filter { $0.kind == .unknown }

        let novelTotal = novelBooks.reduce(0) { $0 + (priceFor($1) ?? 0) }
        let mangaTotal = mangaBooks.reduce(0) { $0 + (priceFor($1) ?? 0) }
        let unknownTotal = unknownBooks.reduce(0) { $0 + (priceFor($1) ?? 0) }

        let knownKindTotal = novelTotal + mangaTotal
        let novelRatio = knownKindTotal > 0 ? Double(novelTotal) / Double(knownKindTotal) : 0
        let mangaRatio = knownKindTotal > 0 ? Double(mangaTotal) / Double(knownKindTotal) : 0

        // 系列小計（同名小說與漫畫分開）
        let groups = VolumeSorter.groupBySeries(sortedBooks)
        let seriesSubtotals: [PriceSummary.BucketSubtotal] = groups.map { group in
            let priced = group.books.filter { priceFor($0) != nil }
            let sum = priced.reduce(0) { $0 + (priceFor($1) ?? 0) }
            return PriceSummary.BucketSubtotal(
                id: group.id,
                name: group.displayTitle,
                bookCount: group.count,
                pricedCount: priced.count,
                totalPrice: sum
            )
        }.sorted { lhs, rhs in
            if lhs.totalPrice != rhs.totalPrice { return lhs.totalPrice > rhs.totalPrice }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }

        // 出版社小計
        let byPublisher = Dictionary(grouping: sortedBooks) { book in
            book.publisher.isEmpty ? "未填寫出版社" : book.publisher
        }
        let publisherSubtotals: [PriceSummary.BucketSubtotal] = byPublisher.map { pub, items in
            let priced = items.filter { priceFor($0) != nil }
            let sum = priced.reduce(0) { $0 + (priceFor($1) ?? 0) }
            return PriceSummary.BucketSubtotal(
                id: pub,
                name: pub,
                bookCount: items.count,
                pricedCount: priced.count,
                totalPrice: sum
            )
        }.sorted { lhs, rhs in
            if lhs.totalPrice != rhs.totalPrice { return lhs.totalPrice > rhs.totalPrice }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }

        // 定價／實付最高書籍
        let topPricedBooks = pricedBooks.sorted { lhs, rhs in
            let lp = priceFor(lhs) ?? 0
            let rp = priceFor(rhs) ?? 0
            if lp != rp { return lp > rp }
            return VolumeSorter.areInIncreasingOrder(lhs, rhs)
        }

        return PriceSummary(
            totalBooks: sortedBooks.count,
            pricedBooksCount: pricedBooks.count,
            totalPrice: totalPrice,
            averagePrice: averagePrice,
            paidRecordedCount: paidRecordedBooks.count,
            totalSavingsVsList: totalSavingsVsList,
            novelTotalPrice: novelTotal,
            novelCount: novelBooks.count,
            mangaTotalPrice: mangaTotal,
            mangaCount: mangaBooks.count,
            unknownKindTotalPrice: unknownTotal,
            unknownKindCount: unknownBooks.count,
            novelRatio: novelRatio,
            mangaRatio: mangaRatio,
            seriesSubtotals: seriesSubtotals,
            publisherSubtotals: publisherSubtotals,
            topPricedBooks: topPricedBooks,
            unpricedBooks: unpricedBooks
        )
    }

    /// 新台幣千分位格式化（例如 `NT$1,280`，零 NumberFormatter 配置開銷）。
    public static func formatNTD(_ amount: Int) -> String {
        let negative = amount < 0
        let digits = String(abs(amount))
        var result = ""
        result.reserveCapacity(digits.count + digits.count / 3 + 4)
        for (idx, ch) in digits.reversed().enumerated() {
            if idx > 0 && idx % 3 == 0 {
                result.append(",")
            }
            result.append(ch)
        }
        let formatted = String(result.reversed())
        return negative ? "-NT$\(formatted)" : "NT$\(formatted)"
    }
}
