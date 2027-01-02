package io.github.kuozi1030.yurishelf.ui.screens

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material.icons.outlined.ShoppingBag
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.ui.components.BookCoverImage
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import kotlinx.coroutines.launch
import java.io.File
import kotlin.math.roundToInt

@Composable
fun BookDetailPagerOverlay(
    books: List<Book>,
    initialBookId: String,
    coversDir: File,
    onDismiss: () -> Unit,
    onTogglePin: (Book) -> Unit,
    onEdit: (Book) -> Unit,
    onAddToToBuy: (Book) -> Unit,
    onDelete: (Book) -> Unit
) {
    if (books.isEmpty()) return
    val colors = LocalYuriColors.current
    val scope = rememberCoroutineScope()
    val startIndex = remember(books, initialBookId) {
        books.indexOfFirst { it.id == initialBookId }.coerceAtLeast(0)
    }
    val pagerState = rememberPagerState(initialPage = startIndex, pageCount = { books.size })

    var dragOffsetY by remember { mutableFloatStateOf(0f) }
    val animatedOffsetY by animateFloatAsState(targetValue = dragOffsetY, label = "dismissY")
    var zoomBook by remember { mutableStateOf<Book?>(null) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.background.copy(alpha = (1f - (animatedOffsetY / 700f)).coerceIn(0.35f, 1f)))
            .offset { IntOffset(0, animatedOffsetY.roundToInt().coerceAtLeast(0)) }
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
        ) {
            // Pull-down dismissable header bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .pointerInput(Unit) {
                        detectVerticalDragGestures(
                            onDragEnd = {
                                if (dragOffsetY > 140f) {
                                    onDismiss()
                                } else {
                                    dragOffsetY = 0f
                                }
                            },
                            onDragCancel = { dragOffsetY = 0f },
                            onVerticalDrag = { _, dragAmount ->
                                if (dragAmount > 0 || dragOffsetY > 0) {
                                    dragOffsetY = (dragOffsetY + dragAmount).coerceAtLeast(0f)
                                }
                            }
                        )
                    }
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(36.dp)
                        .clip(CircleShape)
                        .background(colors.surface)
                        .border(0.75.dp, colors.border, CircleShape)
                        .clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Default.Close, contentDescription = "關閉", tint = colors.textPrimary, modifier = Modifier.size(18.dp))
                }
                Spacer(Modifier.weight(1f))
                Text(
                    text = "${pagerState.currentPage + 1}/${books.size}",
                    color = colors.textSecondary,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(colors.surface)
                        .border(0.75.dp, colors.border, CircleShape)
                        .padding(horizontal = 12.dp, vertical = 5.dp)
                )
                Spacer(Modifier.weight(1f))
                val current = books[pagerState.currentPage]
                Box(
                    modifier = Modifier
                        .size(36.dp)
                        .clip(CircleShape)
                        .background(colors.surface)
                        .border(0.75.dp, colors.border, CircleShape)
                        .clickable { onTogglePin(current) },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = if (current.isPinned) Icons.Default.PushPin else Icons.Outlined.PushPin,
                        contentDescription = "置頂",
                        tint = if (current.isPinned) colors.accent else colors.textSecondary,
                        modifier = Modifier.size(18.dp)
                    )
                }
            }

            HorizontalPager(
                state = pagerState,
                pageSpacing = 18.dp,
                modifier = Modifier.weight(1f)
            ) { page ->
                val book = books[page]
                val scrollState = rememberScrollState()
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .verticalScroll(scrollState)
                        .pointerInput(scrollState.value) {
                            detectVerticalDragGestures(
                                onDragEnd = {
                                    if (dragOffsetY > 180f) onDismiss() else dragOffsetY = 0f
                                },
                                onDragCancel = { dragOffsetY = 0f },
                                onVerticalDrag = { _, dy ->
                                    if (scrollState.value == 0 && (dy > 0 || dragOffsetY > 0)) {
                                        dragOffsetY = (dragOffsetY + dy).coerceAtLeast(0f)
                                    }
                                }
                            )
                        }
                        .padding(horizontal = 20.dp, vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    BookCoverImage(
                        title = book.displayTitleWithVolume,
                        coverPath = book.coverPath,
                        coverURL = book.coverURL,
                        coversDir = coversDir,
                        modifier = Modifier
                            .width(176.dp)
                            .aspectRatio(0.7f)
                            .clickable { zoomBook = book },
                        cornerRadius = 14.dp
                    )
                    Spacer(Modifier.height(16.dp))
                    Text(
                        text = book.displayTitleWithVolume,
                        color = colors.textPrimary,
                        fontSize = 21.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Spacer(Modifier.height(8.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        if (book.kind.isKnown) Pill(book.kind.displayName, accent = true)
                        book.edition?.let { Pill(it, accent = false) }
                        book.publishedYear?.let { Pill("$it 年", accent = false) }
                        book.paidPrice?.let { Pill("實付 NT$$it", accent = true) }
                            ?: book.price?.let { Pill("定價 NT$$it", accent = false) }
                    }

                    Spacer(Modifier.height(16.dp))
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(colors.surface)
                            .border(0.75.dp, colors.border, RoundedCornerShape(16.dp))
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        MetaRow("系列", book.series)
                        if (book.author.isNotBlank()) MetaRow("作者", book.author)
                        if (book.publisher.isNotBlank()) MetaRow("出版社", book.publisher)
                        if (book.isbn.isNotBlank()) MetaRow("ISBN", book.isbn)
                        book.edition?.let { MetaRow("版本", it) }
                        book.publishedYear?.let { MetaRow("出版年份", "$it 年") }
                        book.price?.let { MetaRow("定價", "NT$$it") }
                        book.paidPrice?.let { MetaRow("實付價格", "NT$$it") }
                        book.purchaseChannel?.let { MetaRow("購入通路", it) }
                        if (book.tags.isNotEmpty()) MetaRow("標籤", book.tags.joinToString(" ") { "#$it" })
                    }

                    if (!book.description.isNullOrBlank()) {
                        Spacer(Modifier.height(14.dp))
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(colors.surface)
                                .border(0.75.dp, colors.border, RoundedCornerShape(16.dp))
                                .padding(14.dp)
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("內容簡介", color = colors.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                                Spacer(Modifier.weight(1f))
                                book.descriptionSource?.let {
                                    Text("來源：$it", color = colors.textSecondary, fontSize = 11.sp)
                                }
                            }
                            Spacer(Modifier.height(8.dp))
                            Text(
                                text = book.description,
                                color = colors.textSecondary,
                                fontSize = 14.sp,
                                lineHeight = 22.sp
                            )
                        }
                    }

                    if (!book.notes.isNullOrBlank()) {
                        Spacer(Modifier.height(12.dp))
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(colors.surface)
                                .border(0.75.dp, colors.border, RoundedCornerShape(16.dp))
                                .padding(14.dp)
                        ) {
                            Text("個人備註", color = colors.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                            Spacer(Modifier.height(6.dp))
                            Text(book.notes, color = colors.textSecondary, fontSize = 13.sp, lineHeight = 20.sp)
                        }
                    }

                    Spacer(Modifier.height(16.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        ActionChip("編輯", Icons.Default.Edit, colors.accent, modifier = Modifier.weight(1f)) {
                            onEdit(book)
                        }
                        ActionChip("加入待買", Icons.Outlined.ShoppingBag, colors.textPrimary, modifier = Modifier.weight(1f)) {
                            onAddToToBuy(book)
                        }
                        ActionChip("移除", Icons.Default.Delete, colors.danger, modifier = Modifier.weight(1f)) {
                            onDelete(book)
                        }
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }

            // Previous / Next bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(12.dp))
                        .background(colors.surface)
                        .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
                        .clickable(enabled = pagerState.currentPage > 0) {
                            scope.launch { pagerState.animateScrollToPage(pagerState.currentPage - 1) }
                        }
                        .padding(vertical = 10.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        "< 上一本",
                        color = if (pagerState.currentPage > 0) colors.textPrimary else colors.textSecondary.copy(alpha = 0.4f),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(12.dp))
                        .background(colors.surface)
                        .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
                        .clickable(enabled = pagerState.currentPage < books.lastIndex) {
                            scope.launch { pagerState.animateScrollToPage(pagerState.currentPage + 1) }
                        }
                        .padding(vertical = 10.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        "下一本 >",
                        color = if (pagerState.currentPage < books.lastIndex) colors.textPrimary else colors.textSecondary.copy(alpha = 0.4f),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
            }
        }
    }

    zoomBook?.let { zb ->
        FullscreenCoverZoom(book = zb, coversDir = coversDir, onClose = { zoomBook = null })
    }
}

@Composable
private fun FullscreenCoverZoom(book: Book, coversDir: File, onClose: () -> Unit) {
    var scale by remember { mutableFloatStateOf(1f) }
    val state = rememberTransformableState { zoomChange, _, _ ->
        scale = (scale * zoomChange).coerceIn(1f, 4f)
    }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.96f))
            .clickable(onClick = onClose),
        contentAlignment = Alignment.Center
    ) {
        BookCoverImage(
            title = book.displayTitleWithVolume,
            coverPath = book.coverPath,
            coverURL = book.coverURL,
            coversDir = coversDir,
            modifier = Modifier
                .fillMaxWidth(0.86f)
                .aspectRatio(0.7f)
                .graphicsLayer(scaleX = scale, scaleY = scale)
                .transformable(state),
            cornerRadius = 12.dp
        )
    }
}

@Composable
private fun MetaRow(label: String, value: String) {
    val colors = LocalYuriColors.current
    Row(modifier = Modifier.fillMaxWidth()) {
        Text(label, color = colors.textSecondary, fontSize = 13.sp, modifier = Modifier.width(68.dp))
        Text(value, color = colors.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
    }
}

@Composable
private fun Pill(text: String, accent: Boolean) {
    val colors = LocalYuriColors.current
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (accent) colors.accent.copy(alpha = 0.18f) else colors.elevated)
            .padding(horizontal = 8.dp, vertical = 4.dp)
    ) {
        Text(text, color = if (accent) colors.accent else colors.textSecondary, fontSize = 11.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun ActionChip(
    label: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    tint: Color,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val colors = LocalYuriColors.current
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(colors.surface)
            .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 10.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(4.dp))
        Text(label, color = tint, fontSize = 13.sp, fontWeight = FontWeight.Medium)
    }
}
