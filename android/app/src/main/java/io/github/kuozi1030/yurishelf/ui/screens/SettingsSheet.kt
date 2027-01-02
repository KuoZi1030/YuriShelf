package io.github.kuozi1030.yurishelf.ui.screens

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.kuozi1030.yurishelf.BuildConfig
import io.github.kuozi1030.yurishelf.core.model.BackupRestoreMode
import io.github.kuozi1030.yurishelf.core.model.LibraryBackupArchive
import io.github.kuozi1030.yurishelf.ui.YuriUiState
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import io.github.kuozi1030.yurishelf.ui.theme.YuriAccentTheme
import io.github.kuozi1030.yurishelf.ui.theme.YuriAppearanceMode
import io.github.kuozi1030.yurishelf.ui.theme.YuriSurfaceMood
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsSheet(
    state: YuriUiState,
    onSetAppearanceMode: (YuriAppearanceMode) -> Unit,
    onSetSurfaceMood: (YuriSurfaceMood) -> Unit,
    onSetAccentTheme: (YuriAccentTheme) -> Unit,
    onSetSwipeToDelete: (Boolean) -> Unit,
    onEnrichAllMetadata: () -> Unit,
    onExportBackup: suspend (Uri) -> Result<String>,
    onReadBackup: suspend (Uri) -> Result<Pair<String, LibraryBackupArchive>>,
    onRestoreBackup: suspend (String, BackupRestoreMode) -> Result<*>,
    onDismiss: () -> Unit
) {
    val colors = LocalYuriColors.current
    val scope = rememberCoroutineScope()
    var message by remember { mutableStateOf<String?>(null) }
    var pendingRestore by remember { mutableStateOf<Pair<String, LibraryBackupArchive>?>(null) }

    val exportLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        if (uri != null) {
            scope.launch {
                val res = onExportBackup(uri)
                message = res.getOrElse { "匯出失敗：${it.message}" }
            }
        }
    }

    val importLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            scope.launch {
                onReadBackup(uri)
                    .onSuccess { pendingRestore = it }
                    .onFailure { message = "讀取備份失敗：${it.message}" }
            }
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = colors.surface) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("系統設定", color = colors.textPrimary, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                Text("v${BuildConfig.VERSION_NAME}", color = colors.textSecondary, fontSize = 12.sp)
            }

            // Group 1: Appearance
            SettingsCard("外觀與色彩搭配") {
                Text("明暗模式", color = colors.textSecondary, fontSize = 12.sp)
                Spacer(Modifier.height(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    YuriAppearanceMode.entries.forEach { mode ->
                        val sel = state.appearanceMode == mode
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (sel) colors.accent.copy(alpha = 0.2f) else colors.elevated)
                                .border(0.75.dp, if (sel) colors.accent else colors.border, RoundedCornerShape(10.dp))
                                .clickable { onSetAppearanceMode(mode) }
                                .padding(vertical = 9.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(mode.displayName, color = if (sel) colors.accent else colors.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                }

                Spacer(Modifier.height(12.dp))
                Text("底色氛圍", color = colors.textSecondary, fontSize = 12.sp)
                Spacer(Modifier.height(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    YuriSurfaceMood.entries.forEach { mood ->
                        val sel = state.surfaceMood == mood
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (sel) colors.accent.copy(alpha = 0.16f) else colors.elevated)
                                .border(0.75.dp, if (sel) colors.accent else colors.border, RoundedCornerShape(10.dp))
                                .clickable { onSetSurfaceMood(mood) }
                                .padding(8.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(20.dp)
                                    .clip(CircleShape)
                                    .background(Color(if (colors.isDark) mood.darkBg else mood.lightBg))
                                    .border(1.dp, colors.border, CircleShape)
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(mood.displayName, color = if (sel) colors.accent else colors.textPrimary, fontSize = 11.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                }

                Spacer(Modifier.height(12.dp))
                Text("主題強調色", color = colors.textSecondary, fontSize = 12.sp)
                Spacer(Modifier.height(6.dp))
                LazyVerticalGrid(
                    columns = GridCells.Fixed(4),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.height(112.dp),
                    userScrollEnabled = false
                ) {
                    items(YuriAccentTheme.entries) { theme ->
                        val sel = state.accentTheme == theme
                        Column(
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (sel) colors.elevated else Color.Transparent)
                                .border(if (sel) 1.dp else 0.dp, if (sel) colors.accent else Color.Transparent, RoundedCornerShape(10.dp))
                                .clickable { onSetAccentTheme(theme) }
                                .padding(vertical = 6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(22.dp)
                                    .clip(CircleShape)
                                    .background(Color(if (colors.isDark) theme.darkHex else theme.lightHex))
                            )
                            Spacer(Modifier.height(3.dp))
                            Text(theme.displayName, color = colors.textSecondary, fontSize = 10.sp, maxLines = 1)
                        }
                    }
                }
            }

            // Group 2: Gestures & Metadata
            SettingsCard("手勢與書目資料") {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("列表左滑快速移除", color = colors.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                        Text("關閉後僅能從選單或詳情頁刪除", color = colors.textSecondary, fontSize = 12.sp)
                    }
                    Switch(
                        checked = state.swipeToDeleteEnabled,
                        onCheckedChange = onSetSwipeToDelete,
                        colors = SwitchDefaults.colors(checkedThumbColor = colors.onAccent, checkedTrackColor = colors.accent)
                    )
                }
                Spacer(Modifier.height(10.dp))
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(colors.elevated)
                        .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
                        .clickable(enabled = !state.isEnriching, onClick = onEnrichAllMetadata)
                        .padding(vertical = 11.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = if (state.isEnriching) state.enrichProgressText ?: "補齊中..." else "批次補齊缺漏封面、簡介與出版年份",
                        color = colors.accent,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }

            // Group 3: Backup & Restore (iOS v1.9.2 compatible)
            SettingsCard("完整備份與還原（相容 iOS 備份）") {
                Text(
                    "可直接匯入 iPhone 版百合書架匯出的 JSON 備份檔，含書架、待買清單與封面。",
                    color = colors.textSecondary,
                    fontSize = 12.sp,
                    lineHeight = 17.sp
                )
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(colors.accent)
                            .clickable { exportLauncher.launch("YuriShelf-Backup.json") }
                            .padding(vertical = 11.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("匯出備份", color = colors.onAccent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(colors.elevated)
                            .border(0.75.dp, colors.border, RoundedCornerShape(12.dp))
                            .clickable { importLauncher.launch(arrayOf("application/json", "*/*")) }
                            .padding(vertical = 11.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("匯入還原", color = colors.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                    }
                }
            }

            message?.let { msg ->
                Text(msg, color = colors.accent, fontSize = 13.sp)
            }
        }
    }

    pendingRestore?.let { (rawJson, archive) ->
        AlertDialog(
            onDismissRequest = { pendingRestore = null },
            containerColor = colors.surface,
            title = { Text("還原書庫備份", color = colors.textPrimary) },
            text = {
                Text(
                    "此備份包含 ${archive.books.size} 本書架、${archive.toBuyItems.size} 本待買與 ${archive.coversBase64.size} 張封面（來源版本 ${archive.appVersion}）。",
                    color = colors.textSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    scope.launch {
                        onRestoreBackup(rawJson, BackupRestoreMode.MERGE)
                            .onFailure { message = "還原失敗：${it.message}" }
                        pendingRestore = null
                    }
                }) {
                    Text("合併匯入", color = colors.accent)
                }
            },
            dismissButton = {
                TextButton(onClick = {
                    scope.launch {
                        onRestoreBackup(rawJson, BackupRestoreMode.REPLACE)
                            .onFailure { message = "還原失敗：${it.message}" }
                        pendingRestore = null
                    }
                }) {
                    Text("完整覆蓋", color = colors.danger)
                }
            }
        )
    }
}

@Composable
private fun SettingsCard(title: String, content: @Composable () -> Unit) {
    val colors = LocalYuriColors.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(colors.background)
            .border(0.75.dp, colors.border, RoundedCornerShape(16.dp))
            .padding(14.dp)
    ) {
        Text(title, color = colors.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(10.dp))
        content()
    }
}
