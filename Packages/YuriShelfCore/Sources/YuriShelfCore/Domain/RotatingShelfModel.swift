import Foundation

/// 旋轉書架上方展示本數上限選項。
public enum RotatingShelfDisplayLimit: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case five = "5"
    case ten = "10"
    case fifteen = "15"
    case twenty = "20"
    case all = "all"

    public var id: String { rawValue }

    public var maxCount: Int? {
        switch self {
        case .five: return 5
        case .ten: return 10
        case .fifteen: return 15
        case .twenty: return 20
        case .all: return nil
        }
    }

    public var displayName: String {
        switch self {
        case .five: return "展示 5 本"
        case .ten: return "展示 10 本"
        case .fifteen: return "展示 15 本"
        case .twenty: return "展示 20 本"
        case .all: return "全部展示"
        }
    }

    public var shortLabel: String {
        switch self {
        case .five: return "5 本"
        case .ten: return "10 本"
        case .fifteen: return "15 本"
        case .twenty: return "20 本"
        case .all: return "全部"
        }
    }
}

/// 旋轉書架環形舞台上的單一席位（使用 `slotOffset` 作為唯一 ID，即使開啟重複填充也不會發生 ID 衝突）。
public struct RotatingShelfSlot: Identifiable, Equatable, Sendable {
    public let slotOffset: Int
    public let bookIndex: Int
    public let angleRadians: Double
    public let isActive: Bool
    public let displayNumber: String
    public let archiveCode: String

    public var id: Int { slotOffset }

    /// 深度權重：`+1.0` 為正前方焦點，`-1.0` 為正後方背面，用於畫家演算法 Z-order 排序。
    public var depthScore: Double {
        cos(angleRadians)
    }

    public init(
        slotOffset: Int,
        bookIndex: Int,
        angleRadians: Double,
        isActive: Bool
    ) {
        self.slotOffset = slotOffset
        self.bookIndex = bookIndex
        self.angleRadians = angleRadians
        self.isActive = isActive
        self.displayNumber = String(format: "%02d", bookIndex + 1)
        self.archiveCode = String(format: "NO.%03d", bookIndex + 1)
    }
}

/// 旋轉書架核心數學：處理展示上限裁切、環形席位分佈、重複填充（墊底輪迴）與邊界停駐。
public enum RotatingShelfLayoutMath {
    /// 依使用者選擇的展示上限裁切上方旋轉書架要顯示的書籍清單。
    public static func carouselItems<T>(from items: [T], limit: RotatingShelfDisplayLimit) -> [T] {
        guard let maxCount = limit.maxCount, items.count > maxCount else {
            return items
        }
        return Array(items.prefix(maxCount))
    }

    /// 系列分組模式下，為每個系列挑選一本代表書進入上方旋轉書架（優先挑有封面的第一集）。
    public static func representativeBooks(from groups: [SeriesGroup]) -> [Book] {
        groups.compactMap { group in
            group.books.first(where: { $0.coverPath != nil || ($0.coverURL?.isEmpty == false) }) ?? group.books.first
        }
    }

    /// 將索引安全限制在 `0 ..< count`（若 `count == 0` 回傳 `0`）。
    public static func clampedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    /// 將任意整數索引以模運算循環映射至 `0 ..< count`。
    public static func wrappedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let mod = index % count
        return mod >= 0 ? mod : mod + count
    }

    public static func nextIndex(from index: Int, count: Int, repeatFill: Bool) -> Int {
        guard count > 0 else { return 0 }
        let safe = clampedIndex(index, count: count)
        if repeatFill {
            return wrappedIndex(safe + 1, count: count)
        }
        return min(safe + 1, count - 1)
    }

    public static func previousIndex(from index: Int, count: Int, repeatFill: Bool) -> Int {
        guard count > 0 else { return 0 }
        let safe = clampedIndex(index, count: count)
        if repeatFill {
            return wrappedIndex(safe - 1, count: count)
        }
        return max(safe - 1, 0)
    }

    public static func canStepPrevious(from index: Int, count: Int, repeatFill: Bool) -> Bool {
        guard count > 1 else { return false }
        return repeatFill || clampedIndex(index, count: count) > 0
    }

    public static func canStepNext(from index: Int, count: Int, repeatFill: Bool) -> Bool {
        guard count > 1 else { return false }
        return repeatFill || clampedIndex(index, count: count) < count - 1
    }

    /// 計算旋轉圓環上的可見席位列表：
    /// - `repeatFill == true`：無論藏書多寡（≥ 1 本）皆以 `maxRingSeats`（預設 10）席位填滿圓環，墊底時從第 1 本無縫接續輪迴。
    /// - `repeatFill == false`：僅展示不重複且位於 `[0, totalCount)` 內的鄰近書籍，第 1 本左側與最後一本右側留空停在邊界。
    public static func visibleSlots(
        totalCount: Int,
        activeIndex: Int,
        maxRingSeats: Int = 10,
        repeatFill: Bool
    ) -> [RotatingShelfSlot] {
        guard totalCount > 0 else { return [] }
        let ringSeats = max(3, maxRingSeats)
        let safeActive = clampedIndex(activeIndex, count: totalCount)

        // 左右對稱席位偏移（例如 10 席位為 -4...5，涵蓋完整 360° 圓環）
        let leftHalf = (ringSeats - 1) / 2
        let rightHalf = ringSeats - 1 - leftHalf
        let stepAngle = (2.0 * Double.pi) / Double(ringSeats)

        var slots: [RotatingShelfSlot] = []
        slots.reserveCapacity(ringSeats)

        for offset in (-leftHalf)...rightHalf {
            let targetIndex: Int
            if repeatFill {
                targetIndex = wrappedIndex(safeActive + offset, count: totalCount)
            } else {
                let candidate = safeActive + offset
                guard candidate >= 0 && candidate < totalCount else { continue }
                targetIndex = candidate
            }

            let angle = Double(offset) * stepAngle
            slots.append(
                RotatingShelfSlot(
                    slotOffset: offset,
                    bookIndex: targetIndex,
                    angleRadians: angle,
                    isActive: offset == 0
                )
            )
        }
        return slots
    }
}
