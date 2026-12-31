import Foundation

/// 全域「集數最小優先」排序鍵。
/// 數字集數按數值排序（1 → 2 → ... → 10），非數字集數（上／中／下等）依自然順序排列，不與數字缺集計算混淆。
public struct VolumeSortKey: Comparable, Hashable, Sendable {
    public let category: Int
    public let numericValue: Double
    public let integerVolume: Int?
    public let text: String

    public init(volume: String) {
        let trimmed = volume.trimmingCharacters(in: .whitespacesAndNewlines)
        self.text = trimmed

        if trimmed.isEmpty {
            self.category = 3
            self.numericValue = .infinity
            self.integerVolume = nil
            return
        }

        // 純數字或小數（如 "1", "04", "10", "1.5"）
        if let intVal = Int(trimmed), intVal > 0 {
            self.category = 0
            self.numericValue = Double(intVal)
            self.integerVolume = intVal
            return
        }

        if let dblVal = Double(trimmed), dblVal > 0 {
            self.category = 0
            self.numericValue = dblVal
            self.integerVolume = (dblVal.rounded() == dblVal) ? Int(dblVal) : nil
            return
        }

        // 常見非數字分冊標記（上／中／下、前／後、全）
        let specialOrder: [String: Double] = [
            "上": 1, "前": 1, "前篇": 1, "前編": 1,
            "中": 2, "中篇": 2, "中編": 2,
            "下": 3, "後": 3, "後篇": 3, "後編": 3,
            "全": 4, "完": 5, "外傳": 6, "番外": 7
        ]
        if let rank = specialOrder[trimmed] {
            self.category = 1
            self.numericValue = rank
            self.integerVolume = nil
            return
        }

        self.category = 2
        self.numericValue = .infinity
        self.integerVolume = nil
    }

    public static func < (lhs: VolumeSortKey, rhs: VolumeSortKey) -> Bool {
        if lhs.category != rhs.category {
            return lhs.category < rhs.category
        }
        if lhs.numericValue != rhs.numericValue {
            return lhs.numericValue < rhs.numericValue
        }
        return lhs.text.localizedStandardCompare(rhs.text) == .orderedAscending
    }
}

/// 系列複合鍵：同名小說與漫畫嚴格分離（series + kind）。
public struct SeriesKey: Hashable, Codable, Comparable, Sendable {
    public let series: String
    public let kind: BookKind

    public init(series: String, kind: BookKind) {
        self.series = series.trimmingCharacters(in: .whitespacesAndNewlines)
        self.kind = kind
    }

    /// 供介面顯示的系列標題；當同系列同時有小說與漫畫，或需明確區分時加上 (小說) / (漫畫)。
    public func displayTitle(alwaysShowKind: Bool = false, hasSiblingKind: Bool = false) -> String {
        if (alwaysShowKind || hasSiblingKind), kind.isKnown {
            return "\(series)(\(kind.displayName))"
        }
        return series
    }

    public static func < (lhs: SeriesKey, rhs: SeriesKey) -> Bool {
        let nameCmp = lhs.series.localizedStandardCompare(rhs.series)
        if nameCmp != .orderedSame {
            return nameCmp == .orderedAscending
        }
        return lhs.kind.sortRank < rhs.kind.sortRank
    }
}
