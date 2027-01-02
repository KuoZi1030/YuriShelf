package io.github.kuozi1030.yurishelf.ui.screens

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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.NewReleases
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookLookupResult
import io.github.kuozi1030.yurishelf.core.parsing.DuplicateDetector
import io.github.kuozi1030.yurishelf.core.parsing.ISBNUtility
import io.github.kuozi1030.yurishelf.core.parsing.MissingVolumeCalculator
import io.github.kuozi1030.yurishelf.ui.YuriUiState
import io.github.kuozi1030.yurishelf.ui.components.BookCoverImage
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import kotlinx.coroutines.launch
import java.io.File

@Composable
fun PurchaseCheckScreen(
    state: YuriUiState,
    coversDir: File,
    onLookupIsbn: suspend (String) -> BookLookupResult?,
    onSearchOnline: suspend (String) -> List<BookLookupResult>,
    onAddToBookshelf: (Book) -> Unit,
    onAddToToBuy: (Book) -> Unit
) {
    val colors = LocalYuriColors.current
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var searching by remember { mutableStateOf(false) }
    var onlineResults by remember { mutableStateOf<List<BookLookupResult>>(emptyList()) }
    var primaryMatch by remember { mutableStateOf<Book?>(null) }
    var hasSearched by remember { mutableStateOf(false) }

    fun runCheck() {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return
        scope.launch {
            searching = true
            hasSearched = true
            primaryMatch = null
            onlineResults = emptyList()

            val digits = ISBNUtility.digitsOnly(trimmed)
            if (digits.length in 10..13 && trimmed.all { it.isDigit() || it == '-' }) {
                val res = onLookupIsbn(digits)
                if (res != null) {
                    primaryMatch = res.toBook()
                }
            } else {
                val results = onSearchOnline(trimmed)
                onlineResults = results
                primaryMatch = results.firstOrNull()?.toBook()
            }
            searching = false
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.background)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("購買檢查", color = colors.textPrimary, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("輸入書名或 ISBN 檢查是否已擁有", color = colors.textSecondary, fontSize = 13.sp) },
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
                modifier = Modifier.weight(1f)
            )
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .background(colors.accent)
                    .clickable(enabled = !searching && query.isNotBlank()) { runCheck() }
                    .padding(horizontal = 16.dp, vertical = 15.dp),
                contentAlignment = Alignment.Center
            ) {
                if (searching) {
                    CircularProgressIndicator(color = colors.onAccent, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                } else {
                    Text("檢查", color = colors.onAccent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        LazyColumn(
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 110.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            primaryMatch?.let { candidate ->
                item {
                    val dup = DuplicateDetector.findDuplicate(
                        isbn = candidate.isbn,
                        series = candidate.series,
                        volume = candidate.volume,
                        kind = candidate.kind,
                        existingBooks = state.books
                    )
                    val sameSeriesOwned = state.books.filter {
                        DuplicateDetector.normalizeForMatch(it.seriesKey.series) ==
                            DuplicateDetector.normalizeForMatch(candidate.seriesKey.series) &&
                            (!candidate.kind.isKnown || !it.kind.isKnown || it.kind == candidate.kind)
                    }
                    val missing = MissingVolumeCalculator.missingVolumesForSeries(sameSeriesOwned)

                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(colors.surface)
                            .border(1.dp, if (dup != null) colors.success.copy(alpha = 0.6f) else colors.accent.copy(alpha = 0.5f), RoundedCornerShape(16.dp))
                            .padding(14.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                imageVector = if (dup != null) Icons.Default.CheckCircle else Icons.Default.NewReleases,
                                contentDescription = null,
                                tint = if (dup != null) colors.success else colors.accent,
                                modifier = Modifier.size(20.dp)
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                text = if (dup != null) "已經有了（${dup.reason}）" else "還沒有這本",
                                color = if (dup != null) colors.success else colors.accent,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }
                        Spacer(Modifier.height(10.dp))
                        Row {
                            BookCoverImage(
                                title = candidate.displayTitleWithVolume,
                                coverPath = candidate.coverPath,
                                coverURL = candidate.coverURL,
                                coversDir = coversDir,
                                modifier = Modifier
                                    .width(68.dp)
                                    .aspectRatio(0.7f),
                                cornerRadius = 8.dp
                            )
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(candidate.displayTitleWithVolume, color = colors.textPrimary, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                                if (candidate.subtitleLine.isNotEmpty()) {
                                    Spacer(Modifier.height(3.dp))
                                    Text(candidate.subtitleLine, color = colors.textSecondary, fontSize = 12.sp)
                                }
                                candidate.price?.let { p ->
                                    Spacer(Modifier.height(4.dp))
                                    Text("NT$$p", color = colors.accent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                }
                            }
                        }

                        if (sameSeriesOwned.isNotEmpty()) {
                            Spacer(Modifier.height(10.dp))
                            val ownedVols = sameSeriesOwned.mapNotNull { it.numericVolume }.distinct().sorted()
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(colors.elevated)
                                    .padding(10.dp)
                            ) {
                                Text(
                                    text = if (ownedVols.isNotEmpty()) "同系列已擁有：第 ${ownedVols.joinToString("、")} 集" else "同系列已擁有 ${sameSeriesOwned.size} 本",
                                    color = colors.textSecondary,
                                    fontSize = 12.sp
                                )
                                Text(
                                    text = if (missing.isNotEmpty()) "同系列缺少：第 ${missing.joinToString("、")} 集" else "同系列目前無中間缺集",
                                    color = if (missing.isNotEmpty()) colors.accent else colors.textSecondary,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium
                                )
                            }
                        }

                        if (dup == null) {
                            Spacer(Modifier.height(12.dp))
                            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(RoundedCornerShape(11.dp))
                                        .background(colors.accent)
                                        .clickable { onAddToBookshelf(candidate) }
                                        .padding(vertical = 10.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("加入書架", color = colors.onAccent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                }
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clip(RoundedCornerShape(11.dp))
                                        .background(colors.elevated)
                                        .border(0.75.dp, colors.border, RoundedCornerShape(11.dp))
                                        .clickable { onAddToToBuy(candidate) }
                                        .padding(vertical = 10.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("加入待買", color = colors.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                                }
                            }
                        }
                    }
                }
            }

            if (onlineResults.isNotEmpty()) {
                item {
                    Text(
                        text = "台灣書目搜尋結果（${onlineResults.size}）",
                        color = colors.textSecondary,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
                items(onlineResults) { res ->
                    val b = res.toBook()
                    val alreadyOwned = DuplicateDetector.findDuplicate(b.isbn, b.series, b.volume, b.kind, state.books) != null
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(colors.surface)
                            .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
                            .padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        BookCoverImage(
                            title = b.displayTitleWithVolume,
                            coverPath = null,
                            coverURL = b.coverURL,
                            coversDir = coversDir,
                            modifier = Modifier
                                .width(44.dp)
                                .aspectRatio(0.7f),
                            cornerRadius = 6.dp
                        )
                        Spacer(Modifier.width(10.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(b.displayTitleWithVolume, color = colors.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text(
                                text = listOfNotNull(
                                    b.author.takeIf(String::isNotBlank),
                                    b.publisher.takeIf(String::isNotBlank),
                                    b.price?.let { "NT$$it" }
                                ).joinToString("・"),
                                color = colors.textSecondary,
                                fontSize = 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        if (alreadyOwned) {
                            Text("已有", color = colors.success, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(horizontal = 8.dp))
                        } else {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(colors.accent.copy(alpha = 0.18f))
                                    .clickable { onAddToToBuy(b) }
                                    .padding(horizontal = 8.dp, vertical = 6.dp)
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Default.Add, contentDescription = null, tint = colors.accent, modifier = Modifier.size(14.dp))
                                    Text("待買", color = colors.accent, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                                }
                            }
                        }
                    }
                }
            } else if (hasSearched && !searching && primaryMatch == null) {
                item {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 36.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("查無相關書籍，試試更短的關鍵字或直接掃條碼", color = colors.textSecondary, fontSize = 13.sp)
                    }
                }
            }
        }
    }
}
