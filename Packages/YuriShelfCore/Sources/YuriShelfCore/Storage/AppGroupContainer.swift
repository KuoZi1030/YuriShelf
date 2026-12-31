import Foundation

/// App Group 共享容器管理（供主 App 與 WidgetKit 同步 SQLite 與封面快取）。
/// 若側載環境尚未設定 App Group 權限，會自動降級至 Application Support，確保絕不閃退。
public struct AppGroupContainer: Sendable {
    public static let defaultGroupIdentifier = "group.com.yurishelf.app"

    public let rootURL: URL
    public let isUsingAppGroup: Bool

    public init(groupIdentifier: String? = nil, customRootURL: URL? = nil) {
        if let customRootURL {
            self.rootURL = customRootURL
            self.isUsingAppGroup = false
            try? FileManager.default.createDirectory(at: customRootURL, withIntermediateDirectories: true)
            return
        }

        let resolvedGroupID = groupIdentifier
            ?? (Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String)
            ?? Self.defaultGroupIdentifier

        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: resolvedGroupID) {
            let dir = groupURL.appendingPathComponent("YuriShelfData", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.rootURL = dir
            self.isUsingAppGroup = true
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let dir = appSupport.appendingPathComponent("YuriShelfData", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.rootURL = dir
            self.isUsingAppGroup = false
        }
    }

    public var databaseURL: URL {
        rootURL.appendingPathComponent("yurishelf.sqlite")
    }

    public var coversDirectoryURL: URL {
        let dir = rootURL.appendingPathComponent("Covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public var widgetSnapshotURL: URL {
        rootURL.appendingPathComponent("widget_snapshot.json")
    }

    public func coverFileURL(named filename: String) -> URL {
        coversDirectoryURL.appendingPathComponent(filename)
    }
}

/// 專供主畫面小工具讀取的輕量快照（僅含總本數與最近 3 張封面資訊，無額外資訊）。
public struct WidgetShelfSnapshot: Codable, Sendable {
    public struct RecentBookCover: Codable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let volume: String
        public let coverFilename: String?

        public init(id: String, title: String, volume: String, coverFilename: String?) {
            self.id = id
            self.title = title
            self.volume = volume
            self.coverFilename = coverFilename
        }
    }

    public let totalCount: Int
    public let recentBooks: [RecentBookCover]
    public let updatedAt: Date

    public init(totalCount: Int, recentBooks: [RecentBookCover], updatedAt: Date = Date()) {
        self.totalCount = totalCount
        self.recentBooks = recentBooks
        self.updatedAt = updatedAt
    }

    public static let empty = WidgetShelfSnapshot(totalCount: 0, recentBooks: [])
}
