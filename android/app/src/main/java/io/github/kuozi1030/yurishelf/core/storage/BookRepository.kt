package io.github.kuozi1030.yurishelf.core.storage

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.util.Base64
import io.github.kuozi1030.yurishelf.core.model.BackupRestoreMode
import io.github.kuozi1030.yurishelf.core.model.BackupRestoreReport
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.LibraryBackupArchive
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant

class BookRepository(context: Context) : SQLiteOpenHelper(context, DB_NAME, null, DB_VERSION) {

    val coversDir: File = File(context.filesDir, "covers").apply { mkdirs() }

    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        explicitNulls = false
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(CREATE_BOOKS_SQL)
        db.execSQL(CREATE_TOBUY_SQL)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Keep user data intact for future schema migrations
        db.execSQL(CREATE_BOOKS_SQL)
        db.execSQL(CREATE_TOBUY_SQL)
    }

    fun listBooks(): List<Book> = queryTable(TABLE_BOOKS)
    fun listToBuyItems(): List<Book> = queryTable(TABLE_TOBUY)

    fun upsertBook(book: Book) = upsertRow(TABLE_BOOKS, book.normalized().copy(updatedAt = Instant.now().toString()))
    fun upsertToBuyItem(book: Book) = upsertRow(TABLE_TOBUY, book.normalized().copy(updatedAt = Instant.now().toString()))

    fun deleteBook(id: String) {
        writableDatabase.delete(TABLE_BOOKS, "id = ?", arrayOf(id))
    }

    fun deleteToBuyItem(id: String) {
        writableDatabase.delete(TABLE_TOBUY, "id = ?", arrayOf(id))
    }

    fun moveToBuyItemToBookshelf(item: Book) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete(TABLE_TOBUY, "id = ?", arrayOf(item.id))
            val now = Instant.now().toString()
            db.insertWithOnConflict(
                TABLE_BOOKS,
                null,
                item.normalized().copy(updatedAt = now).toContentValues(),
                SQLiteDatabase.CONFLICT_REPLACE
            )
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun coverFile(filename: String): File {
        val safe = sanitizedCoverFilename(filename)
        return File(coversDir, safe)
    }

    fun countLocalCovers(): Int = coversDir.listFiles()?.count { !it.name.startsWith(".") } ?: 0

    fun exportBackupJson(appVersion: String = "1.0.0-android"): String {
        val books = listBooks()
        val toBuy = listToBuyItems()
        val filenames = (books + toBuy)
            .mapNotNull { it.coverPath?.takeIf(String::isNotEmpty) }
            .map(::sanitizedCoverFilename)
            .filter(String::isNotEmpty)
            .toSortedSet()

        val coversBase64 = mutableMapOf<String, String>()
        for (name in filenames) {
            val file = File(coversDir, name)
            if (file.exists() && file.length() > 0) {
                coversBase64[name] = Base64.encodeToString(file.readBytes(), Base64.NO_WRAP)
            }
        }

        val archive = LibraryBackupArchive(
            schemaVersion = LibraryBackupArchive.CURRENT_SCHEMA_VERSION,
            exportedAt = Instant.now().toString(),
            appVersion = appVersion,
            books = books,
            toBuyItems = toBuy,
            coversBase64 = coversBase64
        )
        return json.encodeToString(archive)
    }

    fun previewBackup(jsonText: String): LibraryBackupArchive {
        val archive = json.decodeFromString<LibraryBackupArchive>(jsonText)
        require(archive.schemaVersion <= LibraryBackupArchive.CURRENT_SCHEMA_VERSION) {
            "此備份檔版本（v${archive.schemaVersion}）較新，請先更新百合書架。"
        }
        return archive
    }

    fun restoreBackup(jsonText: String, mode: BackupRestoreMode): BackupRestoreReport {
        val archive = previewBackup(jsonText)
        var restoredCovers = 0
        for ((rawName, b64) in archive.coversBase64) {
            val safe = sanitizedCoverFilename(rawName)
            if (safe.isEmpty()) continue
            val bytes = try {
                Base64.decode(b64, Base64.DEFAULT)
            } catch (_: Exception) {
                continue
            }
            if (bytes.isEmpty()) continue
            File(coversDir, safe).writeBytes(bytes)
            restoredCovers++
        }

        val cleanBooks = archive.books.map { b ->
            val safeCover = b.coverPath?.let(::sanitizedCoverFilename)?.takeIf(String::isNotEmpty)
            b.normalized().copy(coverPath = safeCover)
        }
        val cleanToBuy = archive.toBuyItems.map { b ->
            val safeCover = b.coverPath?.let(::sanitizedCoverFilename)?.takeIf(String::isNotEmpty)
            b.normalized().copy(coverPath = safeCover)
        }

        val db = writableDatabase
        db.beginTransaction()
        try {
            if (mode == BackupRestoreMode.REPLACE) {
                db.delete(TABLE_BOOKS, null, null)
                db.delete(TABLE_TOBUY, null, null)
            }
            for (b in cleanBooks) {
                db.insertWithOnConflict(TABLE_BOOKS, null, b.toContentValues(), SQLiteDatabase.CONFLICT_REPLACE)
            }
            for (b in cleanToBuy) {
                db.insertWithOnConflict(TABLE_TOBUY, null, b.toContentValues(), SQLiteDatabase.CONFLICT_REPLACE)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }

        if (mode == BackupRestoreMode.REPLACE) {
            val active = (cleanBooks + cleanToBuy).mapNotNull { it.coverPath }.toSet()
            coversDir.listFiles()?.forEach { file ->
                if (file.name !in active) file.delete()
            }
        }

        return BackupRestoreReport(cleanBooks.size, cleanToBuy.size, restoredCovers)
    }

    private fun queryTable(table: String): List<Book> {
        val list = mutableListOf<Book>()
        readableDatabase.rawQuery("SELECT * FROM $table", null).use { cursor ->
            while (cursor.moveToNext()) {
                list.add(cursor.toBook())
            }
        }
        return list
    }

    private fun upsertRow(table: String, book: Book) {
        writableDatabase.insertWithOnConflict(
            table,
            null,
            book.toContentValues(),
            SQLiteDatabase.CONFLICT_REPLACE
        )
    }

    private fun Book.toContentValues(): ContentValues = ContentValues().apply {
        put("id", id)
        put("title", title)
        put("series", series)
        put("volume", volume)
        put("author", author)
        put("publisher", publisher)
        put("edition", edition)
        put("isbn", isbn)
        put("kind", kind.rawValue)
        put("cover_path", coverPath)
        put("cover_url", coverURL)
        put("description", description)
        put("description_source", descriptionSource)
        put("price", price)
        put("paid_price", paidPrice)
        put("price_note", priceNote)
        put("published_year", publishedYear)
        put("purchase_channel", purchaseChannel)
        put("purchase_date", purchaseDate)
        put("tags_json", json.encodeToString(tags))
        put("is_pinned", if (isPinned) 1 else 0)
        put("notes", notes)
        put("created_at", createdAt)
        put("updated_at", updatedAt)
    }

    private fun Cursor.toBook(): Book {
        fun str(col: String): String = getColumnIndex(col).let { if (it >= 0 && !isNull(it)) getString(it) else "" }
        fun optStr(col: String): String? = getColumnIndex(col).let { if (it >= 0 && !isNull(it)) getString(it) else null }
        fun optInt(col: String): Int? = getColumnIndex(col).let { if (it >= 0 && !isNull(it)) getInt(it) else null }
        val tagsJson = optStr("tags_json")
        val tags = if (!tagsJson.isNullOrBlank()) {
            try {
                json.decodeFromString<List<String>>(tagsJson)
            } catch (_: Exception) {
                emptyList()
            }
        } else emptyList()

        return Book(
            id = str("id"),
            title = str("title"),
            series = str("series"),
            volume = str("volume"),
            author = str("author"),
            publisher = str("publisher"),
            edition = optStr("edition"),
            isbn = str("isbn"),
            kind = BookKind.fromRaw(str("kind")),
            coverPath = optStr("cover_path"),
            coverURL = optStr("cover_url"),
            description = optStr("description"),
            descriptionSource = optStr("description_source"),
            price = optInt("price"),
            paidPrice = optInt("paid_price"),
            priceNote = optStr("price_note"),
            publishedYear = optInt("published_year"),
            purchaseChannel = optStr("purchase_channel"),
            purchaseDate = optStr("purchase_date"),
            tags = tags,
            isPinned = (optInt("is_pinned") ?: 0) != 0,
            notes = optStr("notes"),
            createdAt = str("created_at").ifEmpty { Instant.now().toString() },
            updatedAt = str("updated_at").ifEmpty { Instant.now().toString() }
        )
    }

    private fun sanitizedCoverFilename(raw: String): String {
        val base = File(raw).name
        return if (base == "." || base == ".." || base.contains("/") || base.contains("\\")) "" else base
    }

    companion object {
        private const val DB_NAME = "yurishelf.db"
        private const val DB_VERSION = 1
        private const val TABLE_BOOKS = "books"
        private const val TABLE_TOBUY = "tobuy_items"

        private fun createTableSql(name: String) = """
            CREATE TABLE IF NOT EXISTS $name (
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
                paid_price INTEGER,
                price_note TEXT,
                published_year INTEGER,
                purchase_channel TEXT,
                purchase_date TEXT,
                tags_json TEXT,
                is_pinned INTEGER NOT NULL DEFAULT 0,
                notes TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            )
        """.trimIndent()

        private val CREATE_BOOKS_SQL = createTableSql(TABLE_BOOKS)
        private val CREATE_TOBUY_SQL = createTableSql(TABLE_TOBUY)
    }
}
