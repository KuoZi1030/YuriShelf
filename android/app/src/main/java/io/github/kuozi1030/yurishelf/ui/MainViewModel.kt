package io.github.kuozi1030.yurishelf.ui

import android.app.Application
import android.content.Context
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import io.github.kuozi1030.yurishelf.core.model.BackupRestoreMode
import io.github.kuozi1030.yurishelf.core.model.BackupRestoreReport
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.BookLookupResult
import io.github.kuozi1030.yurishelf.core.model.LibraryBackupArchive
import io.github.kuozi1030.yurishelf.core.model.LibrarySortOrder
import io.github.kuozi1030.yurishelf.core.model.SeriesGroup
import io.github.kuozi1030.yurishelf.core.network.BookLookupService
import io.github.kuozi1030.yurishelf.core.parsing.VolumeSorter
import io.github.kuozi1030.yurishelf.core.storage.BookRepository
import io.github.kuozi1030.yurishelf.ui.theme.YuriAccentTheme
import io.github.kuozi1030.yurishelf.ui.theme.YuriAppearanceMode
import io.github.kuozi1030.yurishelf.ui.theme.YuriSurfaceMood
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.io.File

enum class MainTab { BOOKSHELF, TO_BUY, CHECK }
enum class ShelfViewMode { LIST, COVER_WALL }
enum class ShelfGrouping { SINGLE, SERIES }
enum class ScanTarget { BOOKSHELF, TO_BUY }

data class BookshelfDisplayFields(
    val showIsbn: Boolean = false,
    val showKind: Boolean = true,
    val showAuthor: Boolean = true,
    val showPublisher: Boolean = true,
    val showEdition: Boolean = true
)

data class FilterState(
    val kind: BookKind? = null,
    val publisher: String? = null,
    val tag: String? = null,
    val missingCoverOnly: Boolean = false,
    val missingYearOnly: Boolean = false
) {
    val isActive: Boolean
        get() = kind != null || publisher != null || tag != null || missingCoverOnly || missingYearOnly
}

data class YuriUiState(
    val books: List<Book> = emptyList(),
    val toBuyItems: List<Book> = emptyList(),
    val activeTab: MainTab = MainTab.BOOKSHELF,
    val viewMode: ShelfViewMode = ShelfViewMode.LIST,
    val grouping: ShelfGrouping = ShelfGrouping.SINGLE,
    val sortOrder: LibrarySortOrder = LibrarySortOrder.SERIES_DEFAULT,
    val searchQuery: String = "",
    val filter: FilterState = FilterState(),
    val displayFields: BookshelfDisplayFields = BookshelfDisplayFields(),
    val appearanceMode: YuriAppearanceMode = YuriAppearanceMode.DARK,
    val surfaceMood: YuriSurfaceMood = YuriSurfaceMood.WARM,
    val accentTheme: YuriAccentTheme = YuriAccentTheme.ROSE,
    val swipeToDeleteEnabled: Boolean = true,
    val isEnriching: Boolean = false,
    val enrichProgressText: String? = null,
    val statusBanner: String? = null,
    val isLookingUp: Boolean = false
) {
    val missingPublishedYearCount: Int
        get() = books.count { it.publishedYear == null }

    val availablePublishers: List<String>
        get() = books.map { it.publisher }.filter { it.isNotBlank() }.distinct().sorted()

    val availableTags: List<String>
        get() = books.flatMap { it.tags }.distinct().sorted()

    val filteredAndSortedBooks: List<Book>
        get() {
            val q = searchQuery.trim().lowercase()
            val filtered = books.filter { b ->
                val matchesQ = q.isEmpty() ||
                    b.title.lowercase().contains(q) ||
                    b.series.lowercase().contains(q) ||
                    b.author.lowercase().contains(q) ||
                    b.publisher.lowercase().contains(q) ||
                    b.isbn.contains(q) ||
                    b.tags.any { it.lowercase().contains(q) }
                val matchesKind = filter.kind == null || b.kind == filter.kind
                val matchesPub = filter.publisher == null || b.publisher == filter.publisher
                val matchesTag = filter.tag == null || b.tags.contains(filter.tag)
                val matchesCover = !filter.missingCoverOnly || (b.coverPath.isNullOrBlank() && b.coverURL.isNullOrBlank())
                val matchesYear = !filter.missingYearOnly || b.publishedYear == null
                matchesQ && matchesKind && matchesPub && matchesTag && matchesCover && matchesYear
            }
            return VolumeSorter.sort(filtered, sortOrder)
        }

    val groupedSeries: List<SeriesGroup>
        get() = VolumeSorter.groupBySeries(filteredAndSortedBooks, sortOrder)

    val sortedToBuyItems: List<Book>
        get() = VolumeSorter.sort(toBuyItems, LibrarySortOrder.SERIES_DEFAULT)

    val toBuyTotalPrice: Int
        get() = toBuyItems.mapNotNull { it.effectivePaidPrice }.sum()
}

class MainViewModel(application: Application) : AndroidViewModel(application) {
    val repository = BookRepository(application)
    val lookupService = BookLookupService()
    private val prefs = application.getSharedPreferences("yuri_prefs", Context.MODE_PRIVATE)

    val coversDir: File get() = repository.coversDir

    private val _uiState = MutableStateFlow(loadInitialState())
    val uiState: StateFlow<YuriUiState> = _uiState.asStateFlow()

    init {
        reloadFromDb()
    }

    private fun loadInitialState(): YuriUiState = YuriUiState(
        appearanceMode = YuriAppearanceMode.fromRaw(prefs.getString("appearanceMode", null)),
        surfaceMood = YuriSurfaceMood.fromRaw(prefs.getString("surfaceMood", null)),
        accentTheme = YuriAccentTheme.fromRaw(prefs.getString("accentTheme", null)),
        sortOrder = LibrarySortOrder.fromRaw(prefs.getString("sortOrder", null)),
        viewMode = if (prefs.getString("viewMode", "list") == "cover") ShelfViewMode.COVER_WALL else ShelfViewMode.LIST,
        swipeToDeleteEnabled = prefs.getBoolean("swipeToDelete", true),
        displayFields = BookshelfDisplayFields(
            showIsbn = prefs.getBoolean("df_isbn", false),
            showKind = prefs.getBoolean("df_kind", true),
            showAuthor = prefs.getBoolean("df_author", true),
            showPublisher = prefs.getBoolean("df_publisher", true),
            showEdition = prefs.getBoolean("df_edition", true)
        )
    )

    fun reloadFromDb() {
        viewModelScope.launch(Dispatchers.IO) {
            val books = repository.listBooks()
            val toBuy = repository.listToBuyItems()
            _uiState.update { it.copy(books = books, toBuyItems = toBuy) }
        }
    }

    fun selectTab(tab: MainTab) = _uiState.update { it.copy(activeTab = tab) }
    fun setViewMode(mode: ShelfViewMode) {
        prefs.edit().putString("viewMode", if (mode == ShelfViewMode.COVER_WALL) "cover" else "list").apply()
        _uiState.update { it.copy(viewMode = mode) }
    }
    fun setGrouping(grouping: ShelfGrouping) = _uiState.update { it.copy(grouping = grouping) }
    fun setSortOrder(order: LibrarySortOrder) {
        prefs.edit().putString("sortOrder", order.rawValue).apply()
        _uiState.update { it.copy(sortOrder = order) }
    }
    fun setSearchQuery(q: String) = _uiState.update { it.copy(searchQuery = q) }
    fun setFilter(filter: FilterState) = _uiState.update { it.copy(filter = filter) }
    fun clearStatusBanner() = _uiState.update { it.copy(statusBanner = null) }

    fun updateDisplayFields(fields: BookshelfDisplayFields) {
        prefs.edit()
            .putBoolean("df_isbn", fields.showIsbn)
            .putBoolean("df_kind", fields.showKind)
            .putBoolean("df_author", fields.showAuthor)
            .putBoolean("df_publisher", fields.showPublisher)
            .putBoolean("df_edition", fields.showEdition)
            .apply()
        _uiState.update { it.copy(displayFields = fields) }
    }

    fun setAppearanceMode(mode: YuriAppearanceMode) {
        prefs.edit().putString("appearanceMode", mode.rawValue).apply()
        _uiState.update { it.copy(appearanceMode = mode) }
    }

    fun setSurfaceMood(mood: YuriSurfaceMood) {
        prefs.edit().putString("surfaceMood", mood.rawValue).apply()
        _uiState.update { it.copy(surfaceMood = mood) }
    }

    fun setAccentTheme(theme: YuriAccentTheme) {
        prefs.edit().putString("accentTheme", theme.rawValue).apply()
        _uiState.update { it.copy(accentTheme = theme) }
    }

    fun setSwipeToDeleteEnabled(enabled: Boolean) {
        prefs.edit().putBoolean("swipeToDelete", enabled).apply()
        _uiState.update { it.copy(swipeToDeleteEnabled = enabled) }
    }

    fun saveBook(book: Book, toBuy: Boolean = false) {
        viewModelScope.launch(Dispatchers.IO) {
            if (toBuy) {
                repository.upsertToBuyItem(book)
            } else {
                repository.upsertBook(book)
            }
            reloadFromDb()
            _uiState.update { it.copy(statusBanner = if (toBuy) "已儲存到待買清單" else "已儲存到書架") }
        }
    }

    fun togglePin(book: Book) {
        viewModelScope.launch(Dispatchers.IO) {
            repository.upsertBook(book.copy(isPinned = !book.isPinned))
            reloadFromDb()
        }
    }

    fun deleteBook(book: Book) {
        viewModelScope.launch(Dispatchers.IO) {
            repository.deleteBook(book.id)
            reloadFromDb()
            _uiState.update { it.copy(statusBanner = "已從書架移除「${book.displayTitleWithVolume}」") }
        }
    }

    fun deleteToBuyItem(item: Book) {
        viewModelScope.launch(Dispatchers.IO) {
            repository.deleteToBuyItem(item.id)
            reloadFromDb()
        }
    }

    fun markToBuyPurchased(item: Book) {
        viewModelScope.launch(Dispatchers.IO) {
            repository.moveToBuyItemToBookshelf(item)
            reloadFromDb()
            _uiState.update { it.copy(statusBanner = "已移入書架：「${item.displayTitleWithVolume}」") }
        }
    }

    fun addBookToToBuy(book: Book) {
        viewModelScope.launch(Dispatchers.IO) {
            repository.upsertToBuyItem(book)
            reloadFromDb()
            _uiState.update { it.copy(statusBanner = "已加入待買清單") }
        }
    }

    suspend fun lookupByIsbn(isbn: String): BookLookupResult? {
        _uiState.update { it.copy(isLookingUp = true) }
        return try {
            lookupService.lookupByIsbn(isbn)
        } finally {
            _uiState.update { it.copy(isLookingUp = false) }
        }
    }

    suspend fun searchOnline(keyword: String): List<BookLookupResult> =
        lookupService.search(keyword)

    fun enrichMissingMetadata(publishedYearOnly: Boolean = false) {
        if (_uiState.value.isEnriching) return
        val targets = _uiState.value.books.filter { b ->
            if (publishedYearOnly) {
                b.publishedYear == null
            } else {
                b.publishedYear == null || b.description.isNullOrBlank() || (b.coverPath.isNullOrBlank() && b.coverURL.isNullOrBlank())
            }
        }
        if (targets.isEmpty()) {
            _uiState.update { it.copy(statusBanner = if (publishedYearOnly) "所有書籍都已有出版年份" else "所有書籍資料已齊全") }
            return
        }

        viewModelScope.launch(Dispatchers.IO) {
            _uiState.update { it.copy(isEnriching = true, enrichProgressText = "正在補齊 0/${targets.size} 本...") }
            val semaphore = Semaphore(4)
            var done = 0
            var updated = 0

            val jobs = targets.map { book ->
                async {
                    semaphore.withPermit {
                        val res = if (book.isbn.length in 10..13) {
                            lookupService.lookupByIsbn(book.isbn)
                        } else {
                            lookupService.lookupByTitle(book.title, book.volume, book.kind)
                        }
                        if (res != null) {
                            val merged = book.copy(
                                coverURL = book.coverURL ?: res.coverURL,
                                description = book.description ?: res.description,
                                descriptionSource = book.descriptionSource ?: res.descriptionSource,
                                publishedYear = book.publishedYear ?: res.publishedYear,
                                price = book.price ?: res.price,
                                author = book.author.ifBlank { res.author },
                                publisher = book.publisher.ifBlank { res.publisher },
                                kind = if (book.kind.isKnown) book.kind else res.kind
                            )
                            if (merged != book) {
                                repository.upsertBook(merged)
                                synchronized(this@MainViewModel) { updated++ }
                            }
                        }
                        synchronized(this@MainViewModel) {
                            done++
                            _uiState.update { it.copy(enrichProgressText = "正在補齊 $done/${targets.size} 本...") }
                        }
                    }
                }
            }
            jobs.awaitAll()
            reloadFromDb()
            _uiState.update {
                it.copy(
                    isEnriching = false,
                    enrichProgressText = null,
                    statusBanner = "補齊完成，已更新 $updated 本書目資料"
                )
            }
        }
    }

    suspend fun exportBackupToUri(uri: Uri): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val json = repository.exportBackupJson()
            getApplication<Application>().contentResolver.openOutputStream(uri)?.use { out ->
                out.write(json.toByteArray(Charsets.UTF_8))
            } ?: error("無法寫入所選檔案")
            "已匯出備份（${_uiState.value.books.size} 本書架、${_uiState.value.toBuyItems.size} 本待買）"
        }
    }

    suspend fun readBackupFromUri(uri: Uri): Result<Pair<String, LibraryBackupArchive>> = withContext(Dispatchers.IO) {
        runCatching {
            val text = getApplication<Application>().contentResolver.openInputStream(uri)?.use { input ->
                input.bufferedReader(Charsets.UTF_8).readText()
            } ?: error("無法讀取所選檔案")
            val preview = repository.previewBackup(text)
            text to preview
        }
    }

    suspend fun restoreBackup(jsonText: String, mode: BackupRestoreMode): Result<BackupRestoreReport> =
        withContext(Dispatchers.IO) {
            runCatching {
                val report = repository.restoreBackup(jsonText, mode)
                reloadFromDb()
                _uiState.update {
                    it.copy(statusBanner = "還原完成：${report.restoredBooks} 本書架、${report.restoredToBuy} 本待買、${report.restoredCovers} 張封面")
                }
                report
            }
        }
}
