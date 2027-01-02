package io.github.kuozi1030.yurishelf.core.model

import io.github.kuozi1030.yurishelf.core.parsing.AuthorNormalizer
import io.github.kuozi1030.yurishelf.core.parsing.EbookCleaner
import io.github.kuozi1030.yurishelf.core.parsing.ISBNUtility
import io.github.kuozi1030.yurishelf.core.parsing.TitleNormalizer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.util.UUID

@Serializable
enum class BookKind(val rawValue: String) {
    @SerialName("小說")
    NOVEL("小說"),

    @SerialName("漫畫")
    MANGA("漫畫"),

    @SerialName("")
    UNKNOWN("");

    val isKnown: Boolean get() = this != UNKNOWN
    val displayName: String get() = rawValue
    val sortRank: Int
        get() = when (this) {
            NOVEL -> 0
            MANGA -> 1
            UNKNOWN -> 2
        }

    companion object {
        fun fromRaw(raw: String?): BookKind {
            val trimmed = raw?.trim().orEmpty()
            if (trimmed.isEmpty()) return UNKNOWN
            if (trimmed == "小說" || trimmed.contains("輕小說") || trimmed.contains("小說")) return NOVEL
            val lower = trimmed.lowercase()
            if (trimmed == "漫畫" || trimmed.contains("漫畫") || lower.contains("manga") || lower.contains("comic")) {
                return MANGA
            }
            return UNKNOWN
        }
    }
}

@Serializable
data class Book(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val title: String,
    val series: String = title,
    val volume: String = "",
    val author: String = "",
    val publisher: String = "",
    val edition: String? = null,
    val isbn: String = "",
    val kind: BookKind = BookKind.UNKNOWN,
    val coverPath: String? = null,
    val coverURL: String? = null,
    val description: String? = null,
    val descriptionSource: String? = null,
    val price: Int? = null,
    val paidPrice: Int? = null,
    val priceNote: String? = null,
    val publishedYear: Int? = null,
    val purchaseChannel: String? = null,
    val purchaseDate: String? = null,
    val tags: List<String> = emptyList(),
    val isPinned: Boolean = false,
    val notes: String? = null,
    val createdAt: String = Instant.now().toString(),
    val updatedAt: String = Instant.now().toString()
) {
    val effectivePaidPrice: Int? get() = paidPrice ?: price

    val displayTitleWithVolume: String
        get() = if (volume.isEmpty()) title else "$title $volume"

    val subtitleLine: String
        get() = buildList {
            if (author.isNotEmpty()) add(author)
            if (publisher.isNotEmpty()) add(publisher)
            if (!edition.isNullOrEmpty()) add(edition)
        }.joinToString("・")

    val seriesKey: SeriesKey
        get() {
            val base = series.ifEmpty { title }
            val canonical = TitleNormalizer.canonicalSeriesForGrouping(base)
            return SeriesKey(canonical.ifEmpty { base }, kind)
        }

    val volumeSortKey: VolumeSortKey
        get() = VolumeSortKey.of(volume)

    val numericVolume: Int?
        get() = volumeSortKey.integerVolume

    val createdEpochMillis: Long
        get() = parseIsoMillis(createdAt)

    fun normalized(): Book {
        val cleanedTitle = EbookCleaner.clean(title)
        val cleanedSeries = EbookCleaner.clean(series.ifBlank { cleanedTitle }).ifBlank { cleanedTitle }
        return copy(
            title = cleanedTitle,
            series = cleanedSeries,
            volume = volume.trim(),
            author = AuthorNormalizer.clean(author),
            publisher = publisher.trim(),
            edition = edition?.trim()?.takeIf { it.isNotEmpty() },
            isbn = ISBNUtility.digitsOnly(isbn),
            description = description?.trim()?.takeIf { it.isNotEmpty() },
            descriptionSource = descriptionSource?.trim()?.takeIf { it.isNotEmpty() },
            price = price?.takeIf { it > 0 },
            paidPrice = paidPrice?.takeIf { it >= 0 },
            priceNote = priceNote?.trim()?.takeIf { it.isNotEmpty() },
            publishedYear = publishedYear?.takeIf { it in 1950..2100 },
            purchaseChannel = purchaseChannel?.trim()?.takeIf { it.isNotEmpty() },
            tags = normalizeTags(tags),
            notes = notes?.trim()?.takeIf { it.isNotEmpty() }
        )
    }

    companion object {
        fun normalizeTags(raw: List<String>): List<String> {
            val seen = mutableSetOf<String>()
            val out = mutableListOf<String>()
            for (item in raw) {
                val trimmed = item.trim().trim('#', '＃').trim()
                if (trimmed.isEmpty()) continue
                if (seen.add(trimmed.lowercase())) out.add(trimmed)
            }
            return out
        }

        fun parseIsoMillis(iso: String?): Long {
            if (iso.isNullOrBlank()) return 0L
            return try {
                Instant.parse(iso).toEpochMilli()
            } catch (_: Exception) {
                0L
            }
        }
    }
}

data class SeriesKey(
    val series: String,
    val kind: BookKind
) : Comparable<SeriesKey> {
    fun displayTitle(alwaysShowKind: Boolean = false, hasSiblingKind: Boolean = false): String {
        return if ((alwaysShowKind || hasSiblingKind) && kind.isKnown) {
            "$series(${kind.displayName})"
        } else {
            series
        }
    }

    override fun compareTo(other: SeriesKey): Int {
        val nameCmp = series.compareTo(other.series, ignoreCase = true)
        if (nameCmp != 0) return nameCmp
        return kind.sortRank.compareTo(other.kind.sortRank)
    }
}

data class VolumeSortKey(
    val category: Int,
    val numericValue: Double,
    val integerVolume: Int?,
    val text: String
) : Comparable<VolumeSortKey> {
    override fun compareTo(other: VolumeSortKey): Int {
        if (category != other.category) return category.compareTo(other.category)
        if (numericValue != other.numericValue) return numericValue.compareTo(other.numericValue)
        return text.compareTo(other.text, ignoreCase = true)
    }

    companion object {
        private val specialOrder = mapOf(
            "上" to 1.0, "前" to 1.0, "前篇" to 1.0, "前編" to 1.0,
            "中" to 2.0, "中篇" to 2.0, "中編" to 2.0,
            "下" to 3.0, "後" to 3.0, "後篇" to 3.0, "後編" to 3.0,
            "全" to 4.0, "完" to 5.0, "外傳" to 6.0, "番外" to 7.0
        )

        fun of(volume: String): VolumeSortKey {
            val trimmed = volume.trim()
            if (trimmed.isEmpty()) {
                return VolumeSortKey(3, Double.POSITIVE_INFINITY, null, trimmed)
            }
            val intVal = trimmed.toIntOrNull()
            if (intVal != null && intVal > 0) {
                return VolumeSortKey(0, intVal.toDouble(), intVal, trimmed)
            }
            val dblVal = trimmed.toDoubleOrNull()
            if (dblVal != null && dblVal > 0.0) {
                val asInt = if (dblVal == Math.rint(dblVal)) dblVal.toInt() else null
                return VolumeSortKey(0, dblVal, asInt, trimmed)
            }
            specialOrder[trimmed]?.let { rank ->
                return VolumeSortKey(1, rank, null, trimmed)
            }
            return VolumeSortKey(2, Double.POSITIVE_INFINITY, null, trimmed)
        }
    }
}

data class SeriesGroup(
    val key: SeriesKey,
    val displayTitle: String,
    val books: List<Book>
) {
    val id: String get() = "${key.series}|${key.kind.rawValue}"
    val count: Int get() = books.size
}

enum class LibrarySortOrder(val rawValue: String, val label: String) {
    SERIES_DEFAULT("seriesDefault", "預設（系列＋集數）"),
    ADDED_NEWEST("addedNewest", "入書架時間（最新優先）"),
    ADDED_OLDEST("addedOldest", "入書架時間（最早優先）"),
    PUBLISHED_NEWEST("publishedNewest", "出版年份（新書優先）"),
    PUBLISHED_OLDEST("publishedOldest", "出版年份（舊書優先）"),
    PRICE_HIGH_TO_LOW("priceHighToLow", "價格（由高到低）"),
    PRICE_LOW_TO_HIGH("priceLowToHigh", "價格（由低到高）"),
    AUTHOR_AZ("authorAZ", "作者名稱"),
    PUBLISHER_AZ("publisherAZ", "出版社名稱"),
    SERIES_VOLUME_COUNT_DESC("seriesVolumeCountDesc", "系列本數（最多優先）");

    companion object {
        fun fromRaw(raw: String?): LibrarySortOrder =
            entries.firstOrNull { it.rawValue == raw } ?: SERIES_DEFAULT
    }
}

data class BookLookupResult(
    val isbn: String = "",
    val found: Boolean = false,
    val title: String = "",
    val series: String = title,
    val volume: String = "",
    val author: String = "",
    val publisher: String = "",
    val edition: String? = null,
    val kind: BookKind = BookKind.UNKNOWN,
    val coverURL: String? = null,
    val description: String? = null,
    val descriptionSource: String? = null,
    val price: Int? = null,
    val priceNote: String? = null,
    val publishedYear: Int? = null,
    val source: String = "",
    val sourceLanguage: String = "taiwan"
) {
    fun toBook(): Book = Book(
        title = title.ifBlank { series },
        series = series.ifBlank { title },
        volume = volume,
        author = author,
        publisher = publisher,
        edition = edition,
        isbn = ISBNUtility.digitsOnly(isbn),
        kind = kind,
        coverURL = coverURL,
        description = description,
        descriptionSource = descriptionSource,
        price = price,
        priceNote = priceNote,
        publishedYear = publishedYear
    ).normalized()
}

/**
 * 100% compatible with iOS `LibraryBackupArchive` JSON schemaVersion 1.
 */
@Serializable
data class LibraryBackupArchive(
    val schemaVersion: Int = CURRENT_SCHEMA_VERSION,
    val exportedAt: String = Instant.now().toString(),
    val appVersion: String = "1.0.0-android",
    val books: List<Book> = emptyList(),
    val toBuyItems: List<Book> = emptyList(),
    val coversBase64: Map<String, String> = emptyMap()
) {
    companion object {
        const val CURRENT_SCHEMA_VERSION = 1
    }
}

enum class BackupRestoreMode {
    MERGE,
    REPLACE
}

data class BackupRestoreReport(
    val restoredBooks: Int,
    val restoredToBuy: Int,
    val restoredCovers: Int
)
