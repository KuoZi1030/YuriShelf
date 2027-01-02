package io.github.kuozi1030.yurishelf.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CenterFocusStrong
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.outlined.AutoStories
import androidx.compose.material.icons.outlined.ShoppingBag
import androidx.compose.material.icons.outlined.VerifiedUser
import androidx.compose.material3.Icon
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import io.github.kuozi1030.yurishelf.core.model.Book
import io.github.kuozi1030.yurishelf.ui.screens.BookDetailPagerOverlay
import io.github.kuozi1030.yurishelf.ui.screens.BookFormSheet
import io.github.kuozi1030.yurishelf.ui.screens.BookshelfScreen
import io.github.kuozi1030.yurishelf.ui.screens.PurchaseCheckScreen
import io.github.kuozi1030.yurishelf.ui.screens.ScannerScreen
import io.github.kuozi1030.yurishelf.ui.screens.SettingsSheet
import io.github.kuozi1030.yurishelf.ui.screens.ToBuyScreen
import io.github.kuozi1030.yurishelf.ui.theme.LocalYuriColors
import io.github.kuozi1030.yurishelf.ui.theme.YuriShelfTheme

@androidx.camera.core.ExperimentalGetImage
@Composable
fun YuriShelfRoot(vm: MainViewModel = viewModel()) {
    val state by vm.uiState.collectAsState()
    val snackbarHostState = remember { SnackbarHostState() }

    var showPlusMenu by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var scannerState by remember { mutableStateOf<Pair<Boolean, ScanTarget>?>(null) }
    var formState by remember { mutableStateOf<Pair<Book?, Boolean>?>(null) }
    var detailState by remember { mutableStateOf<Pair<String, List<Book>>?>(null) }

    LaunchedEffect(state.statusBanner) {
        state.statusBanner?.let { msg ->
            snackbarHostState.showSnackbar(msg)
            vm.clearStatusBanner()
        }
    }

    YuriShelfTheme(
        appearanceMode = state.appearanceMode,
        surfaceMood = state.surfaceMood,
        accentTheme = state.accentTheme
    ) {
        val colors = LocalYuriColors.current
        val currentAddTarget = if (state.activeTab == MainTab.TO_BUY) ScanTarget.TO_BUY else ScanTarget.BOOKSHELF

        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(colors.background)
        ) {
            // Active tab content
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .statusBarsPadding()
            ) {
                when (state.activeTab) {
                    MainTab.BOOKSHELF -> BookshelfScreen(
                        state = state,
                        coversDir = vm.coversDir,
                        onOpenSettings = { showSettings = true },
                        onSetViewMode = vm::setViewMode,
                        onSetGrouping = vm::setGrouping,
                        onSetSortOrder = vm::setSortOrder,
                        onSetDisplayFields = vm::updateDisplayFields,
                        onSetSearchQuery = vm::setSearchQuery,
                        onSetFilter = vm::setFilter,
                        onOpenBook = { book, list -> detailState = book.id to list },
                        onEditBook = { book -> formState = book to false },
                        onDeleteBook = vm::deleteBook,
                        onTogglePin = vm::togglePin,
                        onAddToToBuy = vm::addBookToToBuy,
                        onEnrichMissingYears = { vm.enrichMissingMetadata(publishedYearOnly = true) }
                    )

                    MainTab.TO_BUY -> ToBuyScreen(
                        state = state,
                        coversDir = vm.coversDir,
                        onCheckPurchased = vm::markToBuyPurchased,
                        onEditItem = { item -> formState = item to true },
                        onDeleteItem = vm::deleteToBuyItem
                    )

                    MainTab.CHECK -> PurchaseCheckScreen(
                        state = state,
                        coversDir = vm.coversDir,
                        onLookupIsbn = vm::lookupByIsbn,
                        onSearchOnline = vm::searchOnline,
                        onAddToBookshelf = { b -> vm.saveBook(b, toBuy = false) },
                        onAddToToBuy = { b -> vm.saveBook(b, toBuy = true) }
                    )
                }
            }

            // Dismiss backdrop for compact + popover
            if (showPlusMenu) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = 0.25f))
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null
                        ) { showPlusMenu = false }
                )
            }

            // Compact + Popover Menu (above right + button)
            AnimatedVisibility(
                visible = showPlusMenu,
                enter = fadeIn() + scaleIn(initialScale = 0.88f),
                exit = fadeOut() + scaleOut(targetScale = 0.9f),
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .navigationBarsPadding()
                    .padding(end = 16.dp, bottom = 84.dp)
            ) {
                val targetLabel = if (currentAddTarget == ScanTarget.TO_BUY) "加入待買" else "加入書架"
                Column(
                    modifier = Modifier
                        .width(196.dp)
                        .shadow(12.dp, RoundedCornerShape(18.dp))
                        .clip(RoundedCornerShape(18.dp))
                        .background(colors.surface)
                        .border(0.75.dp, colors.border, RoundedCornerShape(18.dp))
                        .padding(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Text(
                        text = targetLabel,
                        color = colors.textSecondary,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                    PopoverActionRow("批次掃描", Icons.Default.Layers) {
                        showPlusMenu = false
                        scannerState = true to currentAddTarget
                    }
                    PopoverActionRow("單獨掃描", Icons.Default.CenterFocusStrong) {
                        showPlusMenu = false
                        scannerState = false to currentAddTarget
                    }
                    PopoverActionRow("手動添加", Icons.Default.Edit) {
                        showPlusMenu = false
                        formState = null to (currentAddTarget == ScanTarget.TO_BUY)
                    }
                }
            }

            // Steady Floating Capsule Dock + Right Circular + Button
            Row(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .height(60.dp)
                        .shadow(10.dp, CircleShape)
                        .clip(CircleShape)
                        .background(colors.dockSurface)
                        .border(0.75.dp, colors.border, CircleShape)
                        .padding(horizontal = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceEvenly
                ) {
                    DockTabItem(
                        label = "書架",
                        icon = Icons.Outlined.AutoStories,
                        selected = state.activeTab == MainTab.BOOKSHELF,
                        badge = 0,
                        onClick = { showPlusMenu = false; vm.selectTab(MainTab.BOOKSHELF) }
                    )
                    DockTabItem(
                        label = "待買清單",
                        icon = Icons.Outlined.ShoppingBag,
                        selected = state.activeTab == MainTab.TO_BUY,
                        badge = state.toBuyItems.size,
                        onClick = { showPlusMenu = false; vm.selectTab(MainTab.TO_BUY) }
                    )
                    DockTabItem(
                        label = "購買檢查",
                        icon = Icons.Outlined.VerifiedUser,
                        selected = state.activeTab == MainTab.CHECK,
                        badge = 0,
                        onClick = { showPlusMenu = false; vm.selectTab(MainTab.CHECK) }
                    )
                }

                Box(
                    modifier = Modifier
                        .size(58.dp)
                        .shadow(10.dp, CircleShape)
                        .clip(CircleShape)
                        .background(colors.accent)
                        .clickable { showPlusMenu = !showPlusMenu },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Default.Add,
                        contentDescription = "新增",
                        tint = colors.onAccent,
                        modifier = Modifier.size(28.dp)
                    )
                }
            }

            // Snackbar
            SnackbarHost(
                hostState = snackbarHostState,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .navigationBarsPadding()
                    .padding(bottom = 86.dp)
            )

            // Book Detail Pager Overlay
            detailState?.let { (bookId, list) ->
                BookDetailPagerOverlay(
                    books = list,
                    initialBookId = bookId,
                    coversDir = vm.coversDir,
                    onDismiss = { detailState = null },
                    onTogglePin = { book ->
                        vm.togglePin(book)
                        detailState = book.id to list.map { if (it.id == book.id) it.copy(isPinned = !it.isPinned) else it }
                    },
                    onEdit = { book ->
                        detailState = null
                        formState = book to false
                    },
                    onAddToToBuy = vm::addBookToToBuy,
                    onDelete = { book ->
                        detailState = null
                        vm.deleteBook(book)
                    }
                )
            }

            // Fullscreen Camera Scanner Overlay
            scannerState?.let { (batchMode, target) ->
                ScannerScreen(
                    batchMode = batchMode,
                    target = target,
                    onLookupIsbn = vm::lookupByIsbn,
                    onSingleScannedBook = { book ->
                        scannerState = null
                        formState = book to (target == ScanTarget.TO_BUY)
                    },
                    onBatchConfirm = { books ->
                        val isToBuy = target == ScanTarget.TO_BUY
                        books.forEach { vm.saveBook(it, toBuy = isToBuy) }
                        scannerState = null
                    },
                    onClose = { scannerState = null }
                )
            }

            // Add / Edit Form Sheet
            formState?.let { (book, toBuy) ->
                BookFormSheet(
                    initialBook = book,
                    targetToBuy = toBuy,
                    onLookupIsbn = vm::lookupByIsbn,
                    onSave = { saved ->
                        vm.saveBook(saved, toBuy = toBuy)
                        formState = null
                    },
                    onDismiss = { formState = null }
                )
            }

            // System Settings Sheet
            if (showSettings) {
                SettingsSheet(
                    state = state,
                    onSetAppearanceMode = vm::setAppearanceMode,
                    onSetSurfaceMood = vm::setSurfaceMood,
                    onSetAccentTheme = vm::setAccentTheme,
                    onSetSwipeToDelete = vm::setSwipeToDeleteEnabled,
                    onEnrichAllMetadata = { vm.enrichMissingMetadata(publishedYearOnly = false) },
                    onExportBackup = vm::exportBackupToUri,
                    onReadBackup = vm::readBackupFromUri,
                    onRestoreBackup = vm::restoreBackup,
                    onDismiss = { showSettings = false }
                )
            }
        }
    }
}

@Composable
private fun DockTabItem(
    label: String,
    icon: ImageVector,
    selected: Boolean,
    badge: Int,
    onClick: () -> Unit
) {
    val colors = LocalYuriColors.current
    Column(
        modifier = Modifier
            .clip(RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box {
            Icon(
                imageVector = icon,
                contentDescription = label,
                tint = if (selected) colors.textPrimary else colors.textSecondary,
                modifier = Modifier.size(21.dp)
            )
            if (badge > 0) {
                Box(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .clip(CircleShape)
                        .background(colors.accent)
                        .padding(horizontal = 4.dp, vertical = 1.dp)
                ) {
                    Text(
                        text = if (badge > 99) "99+" else "$badge",
                        color = colors.onAccent,
                        fontSize = 9.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            }
        }
        Spacer(Modifier.height(2.dp))
        Text(
            text = label,
            color = if (selected) colors.textPrimary else colors.textSecondary,
            fontSize = 10.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal
        )
    }
}

@Composable
private fun PopoverActionRow(label: String, icon: ImageVector, onClick: () -> Unit) {
    val colors = LocalYuriColors.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = colors.accent, modifier = Modifier.size(19.dp))
        Spacer(Modifier.width(10.dp))
        Text(label, color = colors.textPrimary, fontSize = 14.sp, fontWeight = FontWeight.Medium)
    }
}
