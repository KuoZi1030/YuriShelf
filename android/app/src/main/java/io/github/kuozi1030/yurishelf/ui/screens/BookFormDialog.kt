package io.github.kuozi1030.yurishelf.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.core.model.BookKind
import io.github.kuozi1030.yurishelf.core.model.BookLookupResult
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BookFormSheet(
    initialBook: Book?,
    targetToBuy: Boolean,
    onLookupIsbn: suspend (String) -> BookLookupResult?,
    onSave: (Book) -> Unit,
    onDismiss: () -> Unit
) {
    val colors = LocalYuriColors.current
    val scope = rememberCoroutineScope()

    var title by remember { mutableStateOf(initialBook?.title.orEmpty()) }
    var series by remember { mutableStateOf(initialBook?.series.orEmpty()) }
    var volume by remember { mutableStateOf(initialBook?.volume.orEmpty()) }
    var author by remember { mutableStateOf(initialBook?.author.orEmpty()) }
    var publisher by remember { mutableStateOf(initialBook?.publisher.orEmpty()) }
    var edition by remember { mutableStateOf(initialBook?.edition.orEmpty()) }
    var isbn by remember { mutableStateOf(initialBook?.isbn.orEmpty()) }
    var kind by remember { mutableStateOf(initialBook?.kind ?: BookKind.UNKNOWN) }
    var price by remember { mutableStateOf(initialBook?.price?.toString().orEmpty()) }
    var paidPrice by remember { mutableStateOf(initialBook?.paidPrice?.toString().orEmpty()) }
    var publishedYear by remember { mutableStateOf(initialBook?.publishedYear?.toString().orEmpty()) }
    var purchaseChannel by remember { mutableStateOf(initialBook?.purchaseChannel.orEmpty()) }
    var tags by remember { mutableStateOf(initialBook?.tags?.joinToString(", ").orEmpty()) }
    var coverURL by remember { mutableStateOf(initialBook?.coverURL.orEmpty()) }
    var description by remember { mutableStateOf(initialBook?.description.orEmpty()) }
    var notes by remember { mutableStateOf(initialBook?.notes.orEmpty()) }
    var lookingUp by remember { mutableStateOf(false) }

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = colors.surface) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = when {
                        initialBook != null -> "編輯書籍"
                        targetToBuy -> "新增到待買清單"
                        else -> "新增到書架"
                    },
                    color = colors.textPrimary,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold
                )
                Spacer(Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text("取消", color = colors.textSecondary) }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                FormField("ISBN", isbn, { isbn = it }, Modifier.weight(1f), KeyboardType.Number)
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(10.dp))
                        .background(colors.accent.copy(alpha = 0.2f))
                        .border(0.75.dp, colors.accent, RoundedCornerShape(10.dp))
                        .clickable(enabled = !lookingUp && isbn.length >= 10) {
                            scope.launch {
                                lookingUp = true
                                val res = onLookupIsbn(isbn)
                                if (res != null) {
                                    title = res.title.ifEmpty { title }
                                    series = res.series.ifEmpty { series }
                                    volume = res.volume.ifEmpty { volume }
                                    author = res.author.ifEmpty { author }
                                    publisher = res.publisher.ifEmpty { publisher }
                                    edition = res.edition ?: edition
                                    if (res.kind.isKnown) kind = res.kind
                                    res.price?.let { price = it.toString() }
                                    res.publishedYear?.let { publishedYear = it.toString() }
                                    res.coverURL?.let { coverURL = it }
                                    res.description?.let { description = it }
                                }
                                lookingUp = false
                            }
                        }
                        .padding(horizontal = 12.dp, vertical = 14.dp)
                ) {
                    if (lookingUp) {
                        CircularProgressIndicator(color = colors.accent, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
                    } else {
                        Text("查詢", color = colors.accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                }
            }

            FormField("書名 *", title, { title = it })
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FormField("集數", volume, { volume = it }, Modifier.weight(1f))
                FormField("出版年份", publishedYear, { publishedYear = it }, Modifier.weight(1f), KeyboardType.Number)
            }
            FormField("系列（留空同書名）", series, { series = it })
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FormField("作者", author, { author = it }, Modifier.weight(1f))
                FormField("出版社", publisher, { publisher = it }, Modifier.weight(1f))
            }
            FormField("版本（如首刷限定版）", edition, { edition = it })

            Text("類型", color = colors.textSecondary, fontSize = 12.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(BookKind.UNKNOWN to "未分類", BookKind.MANGA to "漫畫", BookKind.NOVEL to "小說").forEach { (k, label) ->
                    FilterChip(
                        selected = kind == k,
                        onClick = { kind = k },
                        label = { Text(label) }
                    )
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FormField("定價 (NT$)", price, { price = it }, Modifier.weight(1f), KeyboardType.Number)
                FormField("實付價 (NT$)", paidPrice, { paidPrice = it }, Modifier.weight(1f), KeyboardType.Number)
            }
            FormField("購入通路（選填）", purchaseChannel, { purchaseChannel = it })
            FormField("標籤（以逗號分隔）", tags, { tags = it })
            FormField("備註", notes, { notes = it })

            Spacer(Modifier.height(6.dp))
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (title.isNotBlank()) colors.accent else colors.elevated)
                    .clickable(enabled = title.isNotBlank()) {
                        val base = initialBook ?: Book(title = title)
                        onSave(
                            base.copy(
                                title = title.trim(),
                                series = series.trim().ifEmpty { title.trim() },
                                volume = volume.trim(),
                                author = author.trim(),
                                publisher = publisher.trim(),
                                edition = edition.trim().takeIf(String::isNotEmpty),
                                isbn = isbn.trim(),
                                kind = kind,
                                price = price.toIntOrNull(),
                                paidPrice = paidPrice.toIntOrNull(),
                                publishedYear = publishedYear.toIntOrNull(),
                                purchaseChannel = purchaseChannel.trim().takeIf(String::isNotEmpty),
                                tags = tags.split(',', '，').map { it.trim() }.filter(String::isNotEmpty),
                                coverURL = coverURL.trim().takeIf(String::isNotEmpty),
                                description = description.trim().takeIf(String::isNotEmpty),
                                notes = notes.trim().takeIf(String::isNotEmpty)
                            )
                        )
                    }
                    .padding(vertical = 13.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    "儲存",
                    color = if (title.isNotBlank()) colors.onAccent else colors.textSecondary,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
    }
}

@Composable
private fun FormField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    keyboardType: KeyboardType = KeyboardType.Text
) {
    val colors = LocalYuriColors.current
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label, fontSize = 12.sp) },
        singleLine = true,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        shape = RoundedCornerShape(12.dp),
        colors = OutlinedTextFieldDefaults.colors(
            focusedBorderColor = colors.accent,
            unfocusedBorderColor = colors.border,
            focusedTextColor = colors.textPrimary,
            unfocusedTextColor = colors.textPrimary,
            focusedLabelColor = colors.accent,
            unfocusedLabelColor = colors.textSecondary
        ),
        modifier = modifier.fillMaxWidth()
    )
}
