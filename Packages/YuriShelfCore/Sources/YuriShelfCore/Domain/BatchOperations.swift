import Foundation

/// 單一欄位的批量修改指令：不變更／設為新值／清除為空。
public enum BatchFieldPatch<Value: Equatable & Sendable>: Equatable, Sendable {
    case unchanged
    case set(Value)
    case clear

    public var isModified: Bool {
        if case .unchanged = self { return false }
        return true
    }
}

/// 批量編輯套用資料（僅操作既有書籍欄位，不引入任何閱讀／想買狀態欄位）。
public struct BatchEditPatch: Equatable, Sendable {
    public var kind: BatchFieldPatch<BookKind>
    public var publisher: BatchFieldPatch<String>
    public var author: BatchFieldPatch<String>
    public var series: BatchFieldPatch<String>
    public var edition: BatchFieldPatch<String>
    public var price: BatchFieldPatch<Int>
    public var paidPrice: BatchFieldPatch<Int>
    public var publishedYear: BatchFieldPatch<Int>
    public var purchaseChannel: BatchFieldPatch<String>
    public var addTags: [String]

    public init(
        kind: BatchFieldPatch<BookKind> = .unchanged,
        publisher: BatchFieldPatch<String> = .unchanged,
        author: BatchFieldPatch<String> = .unchanged,
        series: BatchFieldPatch<String> = .unchanged,
        edition: BatchFieldPatch<String> = .unchanged,
        price: BatchFieldPatch<Int> = .unchanged,
        paidPrice: BatchFieldPatch<Int> = .unchanged,
        publishedYear: BatchFieldPatch<Int> = .unchanged,
        purchaseChannel: BatchFieldPatch<String> = .unchanged,
        addTags: [String] = []
    ) {
        self.kind = kind
        self.publisher = publisher
        self.author = author
        self.series = series
        self.edition = edition
        self.price = price
        self.paidPrice = paidPrice
        self.publishedYear = publishedYear
        self.purchaseChannel = purchaseChannel
        self.addTags = Book.normalizeTags(addTags)
    }

    public var hasAnyChange: Bool {
        kind.isModified
            || publisher.isModified
            || author.isModified
            || series.isModified
            || edition.isModified
            || price.isModified
            || paidPrice.isModified
            || publishedYear.isModified
            || purchaseChannel.isModified
            || !addTags.isEmpty
    }

    /// 僅套用有設定或明確清除的欄位，其餘欄位保持原值不變。
    public func apply(to book: Book, now: Date = Date()) -> Book {
        var updated = book

        switch kind {
        case .unchanged:
            break
        case .set(let newKind):
            updated.kind = newKind
        case .clear:
            updated.kind = .unknown
        }

        switch publisher {
        case .unchanged:
            break
        case .set(let value):
            updated.publisher = value.trimmingCharacters(in: .whitespacesAndNewlines)
        case .clear:
            updated.publisher = ""
        }

        switch author {
        case .unchanged:
            break
        case .set(let value):
            updated.author = AuthorNormalizer.clean(value)
        case .clear:
            updated.author = ""
        }

        switch series {
        case .unchanged:
            break
        case .set(let value):
            updated.series = EbookCleaner.clean(value)
        case .clear:
            updated.series = ""
        }

        switch edition {
        case .unchanged:
            break
        case .set(let value):
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.edition = trimmed.isEmpty ? nil : trimmed
        case .clear:
            updated.edition = nil
        }

        switch price {
        case .unchanged:
            break
        case .set(let value):
            updated.price = value > 0 ? value : nil
            updated.priceNote = nil
        case .clear:
            updated.price = nil
            updated.priceNote = nil
        }

        switch paidPrice {
        case .unchanged:
            break
        case .set(let value):
            updated.paidPrice = value >= 0 ? value : nil
        case .clear:
            updated.paidPrice = nil
        }

        switch publishedYear {
        case .unchanged:
            break
        case .set(let year):
            updated.publishedYear = (1950...2100).contains(year) ? year : nil
        case .clear:
            updated.publishedYear = nil
        }

        switch purchaseChannel {
        case .unchanged:
            break
        case .set(let value):
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.purchaseChannel = trimmed.isEmpty ? nil : trimmed
        case .clear:
            updated.purchaseChannel = nil
        }

        if !addTags.isEmpty {
            updated.tags = Book.normalizeTags(updated.tags + addTags)
        }

        updated.updatedAt = now
        return updated
    }
}

/// 單筆批量操作失敗記錄，用於明確回報部分成功或失敗明細。
public struct BatchOperationFailure: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let bookTitle: String
    public let reason: String

    public init(id: UUID, bookTitle: String, reason: String) {
        self.id = id
        self.bookTitle = bookTitle
        self.reason = reason
    }
}

/// 批量編輯／刪除的完整執行結果。
public struct BatchOperationResult: Equatable, Sendable {
    public let succeededIDs: [UUID]
    public let failures: [BatchOperationFailure]

    public init(succeededIDs: [UUID], failures: [BatchOperationFailure]) {
        self.succeededIDs = succeededIDs
        self.failures = failures
    }

    public var succeededCount: Int { succeededIDs.count }
    public var failedCount: Int { failures.count }
    public var isFullSuccess: Bool { failures.isEmpty && !succeededIDs.isEmpty }
    public var isPartialSuccess: Bool { !succeededIDs.isEmpty && !failures.isEmpty }
    public var isFullFailure: Bool { succeededIDs.isEmpty && !failures.isEmpty }
}

/// 系列分組的整組勾選狀態。
public enum BatchGroupSelectionState: Equatable, Sendable {
    case none(total: Int)
    case partial(selected: Int, total: Int)
    case all(total: Int)

    public var isAllSelected: Bool {
        if case .all = self { return true }
        return false
    }

    public var selectedCount: Int {
        switch self {
        case .none: return 0
        case .partial(let selected, _): return selected
        case .all(let total): return total
        }
    }

    public var totalCount: Int {
        switch self {
        case .none(let total), .partial(_, let total), .all(let total): return total
        }
    }
}

/// 批量勾選輔助工具（全選僅限當前可見書籍、整組勾選嚴格依 `SeriesKey(series, kind)` 不跨類型）。
public enum BatchSelectionHelper {
    /// 當前可見書籍是否已全部被勾選。
    public static func areAllVisibleSelected(visibleBooks: [Book], selection: Set<UUID>) -> Bool {
        guard !visibleBooks.isEmpty else { return false }
        return visibleBooks.allSatisfy { selection.contains($0.id) }
    }

    /// 切換全選／取消全選（只作用於目前看得到的書，不勾到被篩掉的書）。
    public static func toggleSelectAllVisible(visibleBooks: [Book], currentSelection: Set<UUID>) -> Set<UUID> {
        let visibleIDs = Set(visibleBooks.map(\.id))
        guard !visibleIDs.isEmpty else { return [] }
        if visibleIDs.isSubset(of: currentSelection) {
            return currentSelection.subtracting(visibleIDs)
        } else {
            return visibleIDs
        }
    }

    /// 計算單一系列分組的勾選狀態（同名小說與漫畫各自獨立）。
    public static func groupSelectionState(for group: SeriesGroup, selection: Set<UUID>) -> BatchGroupSelectionState {
        let total = group.books.count
        guard total > 0 else { return .none(total: 0) }
        let selected = group.books.filter { selection.contains($0.id) }.count
        if selected == 0 {
            return .none(total: total)
        } else if selected == total {
            return .all(total: total)
        } else {
            return .partial(selected: selected, total: total)
        }
    }

    /// 切換整組勾選（若該組已全選則整組取消，否則整組勾選；不影響其他類型或其他系列）。
    public static func toggleGroupSelection(for group: SeriesGroup, currentSelection: Set<UUID>) -> Set<UUID> {
        let groupIDs = Set(group.books.map(\.id))
        guard !groupIDs.isEmpty else { return currentSelection }
        var next = currentSelection
        if groupIDs.isSubset(of: next) {
            next.subtract(groupIDs)
        } else {
            next.formUnion(groupIDs)
        }
        return next
    }
}

/// 批量刪除確認清單的一列（依系列＋集數由小到大彙整，如「上伊那牡丹，醉姿如百合 1、2、3、4」）。
public struct BatchDeleteSummaryLine: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayLine: String
    public let bookCount: Int

    public init(id: String, displayLine: String, bookCount: Int) {
        self.id = id
        self.displayLine = displayLine
        self.bookCount = bookCount
    }
}

public enum BatchDeleteSummaryFormatter {
    /// 將待刪除書籍依系列＋類型分組，組內依集數由小到大整理為可讀清單。
    public static func summarize(_ books: [Book]) -> [BatchDeleteSummaryLine] {
        let groups = VolumeSorter.groupBySeries(books)
        return groups.map { group in
            let withVolume = group.books.filter { !$0.volume.isEmpty }
            let withoutVolume = group.books.filter { $0.volume.isEmpty }

            var segments: [String] = []
            if !withVolume.isEmpty {
                let volumes = withVolume.map { book -> String in
                    if let edition = book.edition, !edition.isEmpty, withVolume.filter({ $0.volume == book.volume }).count > 1 {
                        return "\(book.volume)（\(edition)）"
                    }
                    return book.volume
                }.joined(separator: "、")
                segments.append("\(group.displayTitle) \(volumes)")
            }
            if !withoutVolume.isEmpty {
                let titles = withoutVolume.map(\.title).joined(separator: "、")
                segments.append(titles)
            }

            let line = segments.isEmpty ? group.displayTitle : segments.joined(separator: "；")
            return BatchDeleteSummaryLine(
                id: group.id,
                displayLine: line,
                bookCount: group.count
            )
        }
    }
}
