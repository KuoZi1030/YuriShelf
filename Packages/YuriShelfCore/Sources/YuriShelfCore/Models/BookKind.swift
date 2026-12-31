import Foundation

/// 書籍類型：小說、漫畫，查無結果時留空（遵守資料誠實原則）。
public enum BookKind: String, Codable, CaseIterable, Hashable, Sendable {
    case novel = "小說"
    case manga = "漫畫"
    case unknown = ""

    public var isKnown: Bool {
        self != .unknown
    }

    public var displayName: String {
        rawValue
    }

    /// 供穩定排序用的次序鍵（小說 → 漫畫 → 未分類）。
    public var sortRank: Int {
        switch self {
        case .novel: return 0
        case .manga: return 1
        case .unknown: return 2
        }
    }

    public static func fromRaw(_ raw: String?) -> BookKind {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return .unknown
        }
        if trimmed == "小說" || trimmed.contains("輕小說") || trimmed.contains("小說") {
            return .novel
        }
        if trimmed == "漫畫" || trimmed.contains("漫畫") || trimmed.lowercased().contains("manga") || trimmed.lowercased().contains("comic") {
            return .manga
        }
        return .unknown
    }
}
