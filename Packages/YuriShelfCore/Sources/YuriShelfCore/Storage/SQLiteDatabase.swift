import Foundation
import SQLite3

public enum SQLiteError: Error, LocalizedError, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case executionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "SQLite 開啟失敗：\(msg)"
        case .prepareFailed(let msg): return "SQLite 敘述準備失敗：\(msg)"
        case .executionFailed(let msg): return "SQLite 執行失敗：\(msg)"
        }
    }
}

private let SQLITE_TRANSIENT_DESTRUCTOR = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// 零第三方依賴、執行緒安全的原生 SQLite3 封裝（WAL 模式，支援主 App 與 Widget 同步讀取）。
public final class SQLiteDatabase: @unchecked Sendable {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.yurishelf.sqlite.queue")

    public init(path: String) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(handle)
            throw SQLiteError.openFailed(message)
        }
        self.db = handle
        try configureAndMigrate()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private func configureAndMigrate() throws {
        try execute("PRAGMA journal_mode = WAL;")
        try execute("PRAGMA synchronous = NORMAL;")
        try execute("PRAGMA busy_timeout = 5000;")

        try execute("""
        CREATE TABLE IF NOT EXISTS books (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL,
            series TEXT NOT NULL,
            volume TEXT NOT NULL DEFAULT '',
            author TEXT NOT NULL DEFAULT '',
            publisher TEXT NOT NULL DEFAULT '',
            edition TEXT,
            isbn TEXT NOT NULL DEFAULT '',
            kind TEXT NOT NULL DEFAULT '',
            cover_path TEXT,
            cover_url TEXT,
            description TEXT,
            description_source TEXT,
            price INTEGER,
            price_note TEXT,
            notes TEXT,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """)

        try execute("CREATE INDEX IF NOT EXISTS idx_books_series_kind ON books(series, kind);")
        try execute("CREATE INDEX IF NOT EXISTS idx_books_isbn ON books(isbn);")

        try execute("""
        CREATE TABLE IF NOT EXISTS series_latest (
            series TEXT NOT NULL,
            kind TEXT NOT NULL,
            latest_volume INTEGER NOT NULL,
            source TEXT NOT NULL DEFAULT '',
            checked_at REAL NOT NULL,
            PRIMARY KEY (series, kind)
        );
        """)

        try execute("""
        CREATE TABLE IF NOT EXISTS discover_items (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL,
            series TEXT NOT NULL,
            author TEXT NOT NULL DEFAULT '',
            publisher TEXT NOT NULL DEFAULT '',
            kind TEXT NOT NULL DEFAULT '',
            latest_volume INTEGER,
            volume_label TEXT,
            price INTEGER,
            cover_url TEXT,
            source TEXT NOT NULL DEFAULT '',
            description TEXT,
            isbn TEXT,
            data_date TEXT NOT NULL DEFAULT ''
        );
        """)

        try execute("""
        CREATE TABLE IF NOT EXISTS to_buy_items (
            id TEXT PRIMARY KEY NOT NULL,
            title TEXT NOT NULL,
            series TEXT NOT NULL,
            volume TEXT NOT NULL DEFAULT '',
            author TEXT NOT NULL DEFAULT '',
            publisher TEXT NOT NULL DEFAULT '',
            edition TEXT,
            isbn TEXT NOT NULL DEFAULT '',
            kind TEXT NOT NULL DEFAULT '',
            cover_path TEXT,
            cover_url TEXT,
            description TEXT,
            description_source TEXT,
            price INTEGER,
            price_note TEXT,
            notes TEXT,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        """)

        try execute("CREATE INDEX IF NOT EXISTS idx_to_buy_series_kind ON to_buy_items(series, kind);")
        try execute("CREATE INDEX IF NOT EXISTS idx_to_buy_isbn ON to_buy_items(isbn);")

        try execute("""
        CREATE TABLE IF NOT EXISTS app_meta (
            key TEXT PRIMARY KEY NOT NULL,
            value TEXT NOT NULL
        );
        """)

        // v1.9.0 無損欄位遷移（舊書庫升級零資料遺失）
        for table in ["books", "to_buy_items"] {
            try ensureColumn(table: table, column: "paid_price", definition: "INTEGER")
            try ensureColumn(table: table, column: "published_year", definition: "INTEGER")
            try ensureColumn(table: table, column: "purchase_channel", definition: "TEXT")
            try ensureColumn(table: table, column: "purchase_date", definition: "REAL")
            try ensureColumn(table: table, column: "tags", definition: "TEXT NOT NULL DEFAULT ''")
            try ensureColumn(table: table, column: "is_pinned", definition: "INTEGER NOT NULL DEFAULT 0")
        }
    }

    private func ensureColumn(table: String, column: String, definition: String) throws {
        let existingColumns: [String] = try read { conn in
            try conn.query("PRAGMA table_info(\(table));") { row in
                row.text(1)
            }
        }
        guard !existingColumns.contains(column) else { return }
        try execute("ALTER TABLE \(table) ADD COLUMN \(column) \(definition);")
    }

    public func execute(_ sql: String) throws {
        try queue.sync {
            try executeUnsafe(sql)
        }
    }

    private func executeUnsafe(_ sql: String) throws {
        guard let db else { throw SQLiteError.executionFailed("Database closed") }
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
            sqlite3_free(errMsg)
            throw SQLiteError.executionFailed(msg)
        }
    }

    public func withTransaction<T>(_ body: (SQLiteConnection) throws -> T) throws -> T {
        try queue.sync {
            try executeUnsafe("BEGIN IMMEDIATE TRANSACTION;")
            do {
                let conn = SQLiteConnection(db: db)
                let result = try body(conn)
                try executeUnsafe("COMMIT;")
                return result
            } catch {
                try? executeUnsafe("ROLLBACK;")
                throw error
            }
        }
    }

    public func read<T>(_ body: (SQLiteConnection) throws -> T) throws -> T {
        try queue.sync {
            let conn = SQLiteConnection(db: db)
            return try body(conn)
        }
    }
}

public enum SQLiteValue: Sendable {
    case text(String)
    case int(Int)
    case double(Double)
    case null

    public static func optionalText(_ value: String?) -> SQLiteValue {
        if let value { return .text(value) }
        return .null
    }

    public static func optionalInt(_ value: Int?) -> SQLiteValue {
        if let value { return .int(value) }
        return .null
    }

    public static func optionalDouble(_ value: Double?) -> SQLiteValue {
        if let value { return .double(value) }
        return .null
    }
}

public struct SQLiteRow {
    fileprivate let stmt: OpaquePointer

    public func text(_ index: Int32) -> String {
        guard let ptr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: ptr)
    }

    public func optionalText(_ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: ptr)
    }

    public func int(_ index: Int32) -> Int {
        Int(sqlite3_column_int64(stmt, index))
    }

    public func optionalInt(_ index: Int32) -> Int? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return Int(sqlite3_column_int64(stmt, index))
    }

    public func double(_ index: Int32) -> Double {
        sqlite3_column_double(stmt, index)
    }

    public func optionalDouble(_ index: Int32) -> Double? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_double(stmt, index)
    }
}

public struct SQLiteConnection {
    fileprivate let db: OpaquePointer?

    public func run(_ sql: String, bindings: [SQLiteValue] = []) throws {
        guard let db else { throw SQLiteError.executionFailed("Database closed") }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SQLiteError.prepareFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        bind(bindings, to: stmt)
        let rc = sqlite3_step(stmt)
        if rc != SQLITE_DONE && rc != SQLITE_ROW {
            throw SQLiteError.executionFailed(String(cString: sqlite3_errmsg(db)))
        }
    }

    public func query<T>(_ sql: String, bindings: [SQLiteValue] = [], map: (SQLiteRow) -> T) throws -> [T] {
        guard let db else { throw SQLiteError.executionFailed("Database closed") }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SQLiteError.prepareFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        bind(bindings, to: stmt)
        var results: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                results.append(map(SQLiteRow(stmt: stmt)))
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw SQLiteError.executionFailed(String(cString: sqlite3_errmsg(db)))
            }
        }
        return results
    }

    private func bind(_ bindings: [SQLiteValue], to stmt: OpaquePointer) {
        for (offset, value) in bindings.enumerated() {
            let idx = Int32(offset + 1)
            switch value {
            case .text(let str):
                sqlite3_bind_text(stmt, idx, str, -1, SQLITE_TRANSIENT_DESTRUCTOR)
            case .int(let intVal):
                sqlite3_bind_int64(stmt, idx, Int64(intVal))
            case .double(let dblVal):
                sqlite3_bind_double(stmt, idx, dblVal)
            case .null:
                sqlite3_bind_null(stmt, idx)
            }
        }
    }
}
