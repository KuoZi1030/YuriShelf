package io.github.kuozi1030.yurishelf.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.FormatListBulleted
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.FilterList
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Sort
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.outlined.AutoStories
import androidx.compose.material.icons.outlined.Book
import androidx.compose.material.icons.outlined.CollectionsBookmark
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.LibrarySortOrder
import io.github.kuozi1030.yurishelf.core.model.SeriesGroup
import io.github.kuozi1030.yurishelf.ui.BookshelfDisplayFields
import io.github.kuozi1030.yurishelf.ui.FilterState
import io.github.kuozi1030.yurishelf.ui.ShelfGrouping
import io.github.kuozi1030.yurishelf.ui.ShelfViewMode
import io.github.kuozi1030.yurishelf.ui.YuriUiState
import io.github.kuozi1030.yurishelf.ui.components.BookCoverImage
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import java.io.File

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookshelfScreen(
    state: YuriUiState,
    coversDir: File,
    onOpenSettings: () -> Unit,
    onSetViewMode: (ShelfViewMode) -> Unit,
    onSetGrouping: (ShelfGrouping) -> Unit,
    onSetSortOrder: (LibrarySortOrder) -> Unit,
    onSetDisplayFields: (BookshelfDisplayFields) -> Unit,
    onSetSearchQuery: (String) -> Unit,
    onSetFilter: (FilterState) -> Unit,
    onOpenBook: (Book, List<Book>) -> Unit,
    onEditBook: (Book) -> Unit,
    onDeleteBook: (Book) -> Unit,
    onTogglePin: (Book) -> Unit,
    onAddToToBuy: (Book) -> Unit,
    onEnrichMissingYears: () -> Unit
) {
    val colors = LocalYuriColors.current
    var showSearch by remember { mutableStateOf(state.searchQuery.isNotEmpty()) }
    var showSortMenu by remember { mutableStateOf(false) }
    var showFieldsMenu by remember { mutableStateOf(false) }
    var showFilterSheet by remember { mutableStateOf(false) }

    val displayedBooks = state.filteredAndSortedBooks
    val groupedSeries = state.groupedSeries
    val isYearSort = state.sortOrder == LibrarySortOrder.PUBLISHED_NEWEST ||
        state.sortOrder == LibrarySortOrder.PUBLISHED_OLDEST

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.background)
    ) {
        // Header
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("我的書架", color = colors.textSecondary, fontSize = 15.sp, fontWeight = FontWeight.Medium)
            Spacer(Modifier.width(8.dp))
            Text(
                text = "${state.books.size}",
                color = colors.textPrimary,
                fontSize = 26.sp,
                fontWeight = FontWeight.Bold
            )
            Spacer(Modifier.width(4.dp))
            Text("本", color = colors.textSecondary, fontSize = 14.sp)
            Spacer(Modifier.weight(1f))
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(colors.surface)
                    .border(0.75.dp, colors.border, CircleShape)
                    .clickable(onClick = onOpenSettings)
                    .padding(horizontal = 12.dp, vertical = 7.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Default.Settings, contentDescription = "設定", tint = colors.textPrimary, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(5.dp))
                    Text("設定", color = colors.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                }
            }
        }

        // Toolbar row
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            // Single / Series toggle
            SegmentedPill(
                items = listOf(
                    ShelfGrouping.SINGLE to Icons.Outlined.Book,
                    ShelfGrouping.SERIES to Icons.Outlined.CollectionsBookmark
                ),
                selected = state.grouping,
                onSelect = onSetGrouping
            )
            // List / Cover Wall toggle
            SegmentedPill(
                items = listOf(
                    ShelfViewMode.LIST to Icons.AutoMirrored.Filled.FormatListBulleted,
                    ShelfViewMode.COVER_WALL to Icons.Default.GridView
                ),
                selected = state.viewMode,
                onSelect = onSetViewMode
            )

            Spacer(Modifier.weight(1f))

            // Sort menu button
            Box {
                RoundIconButton(
                    icon = Icons.Default.Sort,
                    active = state.sortOrder != LibrarySortOrder.SERIES_DEFAULT,
                    contentDescription = "書架排序",
                    onClick = { showSortMenu = true }
                )
                DropdownMenu(
                    expanded = showSortMenu,
                    onDismissRequest = { showSortMenu = false },
                    modifier = Modifier.background(colors.surface)
                ) {
                    LibrarySortOrder.entries.forEach { order ->
                        DropdownMenuItem(
                            text = {
                                Text(
                                    text = (if (state.sortOrder == order) "✓ " else "") + order.label,
                                    color = if (state.sortOrder == order) colors.accent else colors.textPrimary,
                                    fontSize = 14.sp
                                )
                            },
                            onClick = {
                                onSetSortOrder(order)
                                showSortMenu = false
                            }
                        )
                    }
                }
            }

            // Display fields toggle
            Box {
                RoundIconButton(
                    icon = Icons.Default.Tune,
                    active = false,
                    contentDescription = "顯示欄位",
                    onClick = { showFieldsMenu = true }
                )
                DropdownMenu(
                    expanded = showFieldsMenu,
                    onDismissRequest = { showFieldsMenu = false },
                    modifier = Modifier.background(colors.surface)
                ) {
                    val df = state.displayFields
                    FieldToggleItem("顯示 ISBN", df.showIsbn) { onSetDisplayFields(df.copy(showIsbn = !df.showIsbn)) }
                    FieldToggleItem("顯示小說／漫畫標", df.showKind) { onSetDisplayFields(df.copy(showKind = !df.showKind)) }
                    FieldToggleItem("顯示作者", df.showAuthor) { onSetDisplayFields(df.copy(showAuthor = !df.showAuthor)) }
                    FieldToggleItem("顯示出版社", df.showPublisher) { onSetDisplayFields(df.copy(showPublisher = !df.showPublisher)) }
                    FieldToggleItem("顯示版本", df.showEdition) { onSetDisplayFields(df.copy(showEdition = !df.showEdition)) }
                }
            }

            RoundIconButton(
                icon = Icons.Default.FilterList,
                active = state.filter.isActive,
                contentDescription = "篩選",
                onClick = { showFilterSheet = true }
            )
            RoundIconButton(
                icon = if (showSearch) Icons.Default.Close else Icons.Default.Search,
                active = showSearch || state.searchQuery.isNotEmpty(),
                contentDescription = "搜尋",
                onClick = {
                    if (showSearch) onSetSearchQuery("")
                    showSearch = !showSearch
                }
            )
        }

        AnimatedVisibility(visible = showSearch) {
            OutlinedTextField(
                value = state.searchQuery,
                onValueChange = onSetSearchQuery,
                placeholder = { Text("搜尋書名、作者、出版社、標籤或 ISBN", color = colors.textSecondary, fontSize = 14.sp) },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedContainerColor = colors.surface,
                    unfocusedContainerColor = colors.surface,
                    focusedBorderColor = colors.accent,
                    unfocusedBorderColor = colors.border,
                    focusedTextColor = colors.textPrimary,
                    unfocusedTextColor = colors.textPrimary
                ),
                trailingIcon = {
                    if (state.searchQuery.isNotEmpty()) {
                        IconButton(onClick = { onSetSearchQuery("") }) {
                            Icon(Icons.Default.Close, contentDescription = "清除", tint = colors.textSecondary)
                        }
                    }
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp)
            )
        }

        // Active sort / missing published year strip
        if (state.sortOrder != LibrarySortOrder.SERIES_DEFAULT) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(colors.surface)
                    .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = state.sortOrder.label,
                    color = colors.accent,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold
                )
                Spacer(Modifier.weight(1f))
                if (isYearSort && state.missingPublishedYearCount > 0) {
                    Text(
                        text = if (state.isEnriching) state.enrichProgressText ?: "補齊中..." else "缺 ${state.missingPublishedYearCount} 本年份・一鍵補齊",
                        color = colors.accent,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(colors.accent.copy(alpha = 0.14f))
                            .clickable(enabled = !state.isEnriching, onClick = onEnrichMissingYears)
                            .padding(horizontal = 8.dp, vertical = 4.dp)
                    )
                } else {
                    Text(
                        text = "重設",
                        color = colors.textSecondary,
                        fontSize = 12.sp,
                        modifier = Modifier.clickable { onSetSortOrder(LibrarySortOrder.SERIES_DEFAULT) }
                    )
                }
            }
        }

        if (state.isEnriching) {
            LinearProgressIndicator(
                color = colors.accent,
                trackColor = colors.elevated,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 2.dp)
            )
        }

        // Content
        if (displayedBooks.isEmpty()) {
            EmptyBookshelfPlaceholder(hasAnyBooks = state.books.isNotEmpty(), onClearFilter = {
                onSetFilter(FilterState())
                onSetSearchQuery("")
            })
        } else if (state.viewMode == ShelfViewMode.COVER_WALL) {
            LazyVerticalGrid(
                columns = GridCells.Fixed(3),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 110.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                if (state.grouping == ShelfGrouping.SERIES) {
                    groupedSeries.forEach { group ->
                        item(span = { GridItemSpan(3) }) {
                            SeriesHeaderRow(group = group)
                        }
                        items(group.books, key = { it.id }) { book ->
                            CoverWallCard(
                                book = book,
                                coversDir = coversDir,
                                showYearBadge = isYearSort,
                                onClick = { onOpenBook(book, displayedBooks) }
                            )
                        }
                    }
                } else {
                    items(displayedBooks, key = { it.id }) { book ->
                        CoverWallCard(
                            book = book,
                            coversDir = coversDir,
                            showYearBadge = isYearSort,
                            onClick = { onOpenBook(book, displayedBooks) }
                        )
                    }
                }
            }
        } else {
            LazyColumn(
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 110.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                if (state.grouping == ShelfGrouping.SERIES) {
                    groupedSeries.forEach { group ->
                        item(key = "hdr_${group.id}") {
                            SeriesHeaderRow(group = group)
                        }
                        items(group.books, key = { it.id }) { book ->
                            SwipeableBookListRow(
                                book = book,
                                coversDir = coversDir,
                                displayFields = state.displayFields,
                                showYearBadge = isYearSort,
                                swipeDeleteEnabled = state.swipeToDeleteEnabled,
                                onClick = { onOpenBook(book, displayedBooks) },
                                onEdit = { onEditBook(book) },
                                onDelete = { onDeleteBook(book) },
                                onTogglePin = { onTogglePin(book) },
                                onAddToToBuy = { onAddToToBuy(book) }
                            )
                        }
                    }
                } else {
                    items(displayedBooks, key = { it.id }) { book ->
                        SwipeableBookListRow(
                            book = book,
                            coversDir = coversDir,
                            displayFields = state.displayFields,
                            showYearBadge = isYearSort,
                            swipeDeleteEnabled = state.swipeToDeleteEnabled,
                            onClick = { onOpenBook(book, displayedBooks) },
                            onEdit = { onEditBook(book) },
                            onDelete = { onDeleteBook(book) },
                            onTogglePin = { onTogglePin(book) },
                            onAddToToBuy = { onAddToToBuy(book) }
                        )
                    }
                }
            }
        }
    }

    if (showFilterSheet) {
        ModalBottomSheet(
            onDismissRequest = { showFilterSheet = false },
            containerColor = colors.surface
        ) {
            FilterSheetContent(
                state = state,
                onApply = {
                    onSetFilter(it)
                    showFilterSheet = false
                }
            )
        }
    }
}

@Composable
private fun SeriesHeaderRow(group: SeriesGroup) {
    val colors = LocalYuriColors.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 6.dp, bottom = 2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = group.displayTitle,
            color = colors.textPrimary,
            fontSize = 15.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Spacer(Modifier.width(8.dp))
        Text(
            text = "${group.count} 本",
            color = colors.accent,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SwipeableBookListRow(
    book: Book,
    coversDir: File,
    displayFields: BookshelfDisplayFields,
    showYearBadge: Boolean,
    swipeDeleteEnabled: Boolean,
    onClick: () -> Unit,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    onTogglePin: () -> Unit,
    onAddToToBuy: () -> Unit
) {
    val colors = LocalYuriColors.current
    val dismissState = rememberSwipeToDismissBoxState(
        confirmValueChange = { value ->
            when (value) {
                SwipeToDismissBoxValue.StartToEnd -> {
                    onEdit()
                    false
                }
                SwipeToDismissBoxValue.EndToStart -> {
                    if (swipeDeleteEnabled) {
                        onDelete()
                        true
                    } else false
                }
                else -> false
            }
        }
    )

    SwipeToDismissBox(
        state = dismissState,
        enableDismissFromStartToEnd = true,
        enableDismissFromEndToStart = swipeDeleteEnabled,
        backgroundContent = {
            val dir = dismissState.dismissDirection
            val bg = when (dir) {
                SwipeToDismissBoxValue.StartToEnd -> colors.accent.copy(alpha = 0.22f)
                SwipeToDismissBoxValue.EndToStart -> colors.danger.copy(alpha = 0.25f)
                else -> colors.background
            }
            val align = if (dir == SwipeToDismissBoxValue.StartToEnd) Alignment.CenterStart else Alignment.CenterEnd
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clip(RoundedCornerShape(14.dp))
                    .background(bg)
                    .padding(horizontal = 20.dp),
                contentAlignment = align
            ) {
                if (dir == SwipeToDismissBoxValue.StartToEnd) {
                    Icon(Icons.Default.Edit, contentDescription = "編輯", tint = colors.accent)
                } else if (dir == SwipeToDismissBoxValue.EndToStart) {
                    Icon(Icons.Default.Delete, contentDescription = "刪除", tint = colors.danger)
                }
            }
        }
    ) {
        BookListRowCard(
            book = book,
            coversDir = coversDir,
            displayFields = displayFields,
            showYearBadge = showYearBadge,
            onClick = onClick,
            onEdit = onEdit,
            onDelete = onDelete,
            onTogglePin = onTogglePin,
            onAddToToBuy = onAddToToBuy
        )
    }
}

@Composable
private fun BookListRowCard(
    book: Book,
    coversDir: File,
    displayFields: BookshelfDisplayFields,
    showYearBadge: Boolean,
    onClick: () -> Unit,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    onTogglePin: () -> Unit,
    onAddToToBuy: () -> Unit
) {
    val colors = LocalYuriColors.current
    var menuExpanded by remember { mutableStateOf(false) }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(colors.surface)
            .border(0.75.dp, colors.border, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        BookCoverImage(
            title = book.displayTitleWithVolume,
            coverPath = book.coverPath,
            coverURL = book.coverURL,
            coversDir = coversDir,
            modifier = Modifier
                .width(56.dp)
                .aspectRatio(0.7f),
            cornerRadius = 8.dp
        )
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (book.isPinned) {
                    Icon(
                        Icons.Default.PushPin,
                        contentDescription = "已置頂",
                        tint = colors.accent,
                        modifier = Modifier.size(13.dp)
                    )
                    Spacer(Modifier.width(4.dp))
                }
                Text(
                    text = book.displayTitleWithVolume,
                    color = colors.textPrimary,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }

            val metaParts = buildList {
                if (displayFields.showAuthor && book.author.isNotBlank()) add(book.author)
                if (displayFields.showPublisher && book.publisher.isNotBlank()) add(book.publisher)
                if (displayFields.showEdition && !book.edition.isNullOrBlank()) add(book.edition)
            }
            if (metaParts.isNotEmpty()) {
                Spacer(Modifier.height(3.dp))
                Text(
                    text = metaParts.joinToString("・"),
                    color = colors.textSecondary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Spacer(Modifier.height(5.dp))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (displayFields.showIsbn && book.isbn.isNotBlank()) {
                    Text(book.isbn, color = colors.textSecondary, fontSize = 11.sp)
                }
                if (displayFields.showKind && book.kind.isKnown) {
                    TagBadge(text = book.kind.displayName, accent = true)
                }
                if (showYearBadge) {
                    val label = book.publishedYear?.let { "$it 年" } ?: "未填年份"
                    TagBadge(text = label, accent = book.publishedYear != null)
                }
            }
        }

        Box {
            IconButton(onClick = { menuExpanded = true }) {
                Icon(Icons.Default.MoreHoriz, contentDescription = "更多", tint = colors.textSecondary)
            }
            DropdownMenu(
                expanded = menuExpanded,
                onDismissRequest = { menuExpanded = false },
                modifier = Modifier.background(colors.surface)
            ) {
                DropdownMenuItem(
                    text = { Text(if (book.isPinned) "取消置頂" else "置頂到最上方", color = colors.textPrimary) },
                    onClick = { menuExpanded = false; onTogglePin() }
                )
                DropdownMenuItem(
                    text = { Text("編輯書籍", color = colors.textPrimary) },
                    onClick = { menuExpanded = false; onEdit() }
                )
                DropdownMenuItem(
                    text = { Text("加入待買清單", color = colors.textPrimary) },
                    onClick = { menuExpanded = false; onAddToToBuy() }
                )
                DropdownMenuItem(
                    text = { Text("從書架移除", color = colors.danger) },
                    onClick = { menuExpanded = false; onDelete() }
                )
            }
        }
    }
}

@Composable
private fun CoverWallCard(
    book: Book,
    coversDir: File,
    showYearBadge: Boolean,
    onClick: () -> Unit
) {
    val colors = LocalYuriColors.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
    ) {
        Box {
            BookCoverImage(
                title = book.displayTitleWithVolume,
                coverPath = book.coverPath,
                coverURL = book.coverURL,
                coversDir = coversDir,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(0.7f),
                cornerRadius = 10.dp
            )
            if (book.isPinned) {
                Box(
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(6.dp)
                        .clip(CircleShape)
                        .background(colors.accent)
                        .padding(4.dp)
                ) {
                    Icon(Icons.Default.PushPin, contentDescription = null, tint = colors.onAccent, modifier = Modifier.size(11.dp))
                }
            }
            if (showYearBadge) {
                val label = book.publishedYear?.let { "$it 年" } ?: "未填"
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(6.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(colors.background.copy(alpha = 0.85f))
                        .padding(horizontal = 5.dp, vertical = 2.dp)
                ) {
                    Text(label, color = if (book.publishedYear != null) colors.accent else colors.textSecondary, fontSize = 10.sp)
                }
            }
        }
        Spacer(Modifier.height(5.dp))
        Text(
            text = book.displayTitleWithVolume,
            color = colors.textPrimary,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            lineHeight = 15.sp
        )
    }
}

@Composable
private fun TagBadge(text: String, accent: Boolean) {
    val colors = LocalYuriColors.current
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(if (accent) colors.accent.copy(alpha = 0.16f) else colors.elevated)
            .padding(horizontal = 6.dp, vertical = 2.dp)
    ) {
        Text(
            text = text,
            color = if (accent) colors.accent else colors.textSecondary,
            fontSize = 11.sp,
            fontWeight = FontWeight.Medium
        )
    }
}

@Composable
private fun <T> SegmentedPill(
    items: List<Pair<T, androidx.compose.ui.graphics.vector.ImageVector>>,
    selected: T,
    onSelect: (T) -> Unit
) {
    val colors = LocalYuriColors.current
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(colors.surface)
            .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        items.forEach { (value, icon) ->
            val isSel = value == selected
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (isSel) colors.accent.copy(alpha = 0.22f) else colors.surface)
                    .clickable { onSelect(value) }
                    .padding(horizontal = 9.dp, vertical = 6.dp)
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = if (isSel) colors.accent else colors.textSecondary,
                    modifier = Modifier.size(17.dp)
                )
            }
        }
    }
}

@Composable
private fun RoundIconButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    active: Boolean,
    contentDescription: String,
    onClick: () -> Unit
) {
    val colors = LocalYuriColors.current
    Box(
        modifier = Modifier
            .size(34.dp)
            .clip(CircleShape)
            .background(if (active) colors.accent.copy(alpha = 0.2f) else colors.surface)
            .border(0.75.dp, if (active) colors.accent else colors.border, CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = contentDescription,
            tint = if (active) colors.accent else colors.textSecondary,
            modifier = Modifier.size(17.dp)
        )
    }
}

@Composable
private fun FieldToggleItem(label: String, checked: Boolean, onToggle: () -> Unit) {
    val colors = LocalYuriColors.current
    DropdownMenuItem(
        text = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Checkbox(
                    checked = checked,
                    onCheckedChange = null,
                    colors = CheckboxDefaults.colors(checkedColor = colors.accent)
                )
                Spacer(Modifier.width(8.dp))
                Text(label, color = colors.textPrimary, fontSize = 14.sp)
            }
        },
        onClick = onToggle
    )
}

@Composable
private fun FilterSheetContent(state: YuriUiState, onApply: (FilterState) -> Unit) {
    val colors = LocalYuriColors.current
    var draft by remember { mutableStateOf(state.filter) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 12.dp)
            .padding(bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("篩選條件", color = colors.textPrimary, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = { draft = FilterState() }) {
                Text("清除全部", color = colors.textSecondary)
            }
        }

        Text("書籍類型", color = colors.textSecondary, fontSize = 13.sp)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf(null to "全部", BookKind.NOVEL to "小說", BookKind.MANGA to "漫畫").forEach { (kind, label) ->
                FilterChip(
                    selected = draft.kind == kind,
                    onClick = { draft = draft.copy(kind = kind) },
                    label = { Text(label) },
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = colors.accent.copy(alpha = 0.2f),
                        selectedLabelColor = colors.accent
                    )
                )
            }
        }

        Text("資料缺漏", color = colors.textSecondary, fontSize = 13.sp)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilterChip(
                selected = draft.missingCoverOnly,
                onClick = { draft = draft.copy(missingCoverOnly = !draft.missingCoverOnly) },
                label = { Text("缺封面") }
            )
            FilterChip(
                selected = draft.missingYearOnly,
                onClick = { draft = draft.copy(missingYearOnly = !draft.missingYearOnly) },
                label = { Text("缺出版年份") }
            )
        }

        if (state.availableTags.isNotEmpty()) {
            Text("標籤", color = colors.textSecondary, fontSize = 13.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                state.availableTags.take(5).forEach { tag ->
                    FilterChip(
                        selected = draft.tag == tag,
                        onClick = { draft = draft.copy(tag = if (draft.tag == tag) null else tag) },
                        label = { Text("#$tag") }
                    )
                }
            }
        }

        Spacer(Modifier.height(6.dp))
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(colors.accent)
                .clickable { onApply(draft) }
                .padding(vertical = 13.dp),
            contentAlignment = Alignment.Center
        ) {
            Text("套用篩選", color = colors.onAccent, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun EmptyBookshelfPlaceholder(hasAnyBooks: Boolean, onClearFilter: () -> Unit) {
    val colors = LocalYuriColors.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(32.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(
            imageVector = if (hasAnyBooks) Icons.Outlined.AutoStories else Icons.Default.AutoAwesome,
            contentDescription = null,
            tint = colors.accent.copy(alpha = 0.7f),
            modifier = Modifier.size(44.dp)
        )
        Spacer(Modifier.height(12.dp))
        Text(
            text = if (hasAnyBooks) "沒有符合條件的書籍" else "書架目前是空的",
            color = colors.textPrimary,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold
        )
        Spacer(Modifier.height(6.dp))
        Text(
            text = if (hasAnyBooks) "試著調整搜尋關鍵字或篩選條件" else "點右下角的「+」開始掃條碼或手動新增，也可以到設定匯入 iOS 備份檔",
            color = colors.textSecondary,
            fontSize = 13.sp
        )
        if (hasAnyBooks) {
            Spacer(Modifier.height(12.dp))
            TextButton(onClick = onClearFilter) {
                Text("清除篩選", color = colors.accent)
            }
        }
    }
}
