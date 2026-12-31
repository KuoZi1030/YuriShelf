import Foundation

/// 規格 4.4 / 5.2 重複判定引擎。
/// - 依 ISBN-13 或 `(series + volume + kind)` 比對。
/// - 同名但不同類型（如小說第 1 集 vs 漫畫第 1 集）不算重複，絕不阻擋入庫。
public enum DuplicateDetector {
    public struct Match: Sendable {
        public let matchedBook: Book
        public let reason: Reason

        public enum Reason: String, Sendable {
            case sameISBN = "相同 ISBN"
            case sameSeriesVolumeAndKind = "同系列同集數"
        }
    }

    public static func findDuplicate(
        isbn: String,
        series: String,
        volume: String,
        kind: BookKind,
        in existingBooks: [Book],
        excludingID: UUID? = nil
    ) -> Match? {
        let normISBN = ISBNUtility.digitsOnly(isbn)
        let normSeries = normalizeForMatch(EbookCleaner.clean(series))
        let normVolKey = VolumeSortKey(volume: volume)

        for book in existingBooks {
            if let excludingID, book.id == excludingID { continue }

            // 1. 完全相同 ISBN-13
            if !normISBN.isEmpty && !book.isbn.isEmpty && normISBN == book.isbn {
                return Match(matchedBook: book, reason: .sameISBN)
            }

            // 2. 同系列 + 同集數 + 同類型（小說與漫畫嚴格分離；前導零如 "04" 與 "4" 視為同集）
            guard !normSeries.isEmpty && !normVolKey.text.isEmpty else { continue }
            let bookSeries = normalizeForMatch(book.series)
            let bookVolKey = book.volumeSortKey
            let sameVolume: Bool
            if normVolKey.category == 0 && bookVolKey.category == 0 {
                sameVolume = (normVolKey.numericValue == bookVolKey.numericValue)
            } else {
                sameVolume = (bookVolKey.text == normVolKey.text)
            }
            if bookSeries == normSeries && sameVolume {
                // 若兩邊皆有明確類型且不同（小說 vs 漫畫），絕對不算重複
                if kind.isKnown && book.kind.isKnown && kind != book.kind {
                    continue
                }
                // 兩邊類型一致（或其中一方未知）則判定重複
                if kind == book.kind || !kind.isKnown || !book.kind.isKnown {
                    return Match(matchedBook: book, reason: .sameSeriesVolumeAndKind)
                }
            }
        }
        return nil
    }

    public static func findDuplicate(for candidate: Book, in existingBooks: [Book], excludingID: UUID? = nil) -> Match? {
        findDuplicate(
            isbn: candidate.isbn,
            series: candidate.series,
            volume: candidate.volume,
            kind: candidate.kind,
            in: existingBooks,
            excludingID: excludingID
        )
    }

    public static func normalizeForMatch(_ text: String) -> String {
        text
            .replacingOccurrences(of: "　", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "！", with: "!")
            .replacingOccurrences(of: "？", with: "?")
            .replacingOccurrences(of: "～", with: "~")
            .lowercased()
    }
}
