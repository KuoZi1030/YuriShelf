import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 5.1 書架分頁：
/// - 頂部區：「我的書架」+ 總本數、右側「購買檢查」「價格整理」、下方「書架／待買」分頁切換。
/// - 工具列：單列緊湊圖示（全部／系列分組、清單／封面牆、篩選含徽章、圓形搜尋圖示；絕無排序按鈕）。
/// - 清單（首屏約 5-6 本、ISBN 單行）與 3 欄封面牆（三個點在文字下方右側空白處，不遮封面）。
/// - 系列分組（同名小說／漫畫分開，絕不顯示缺集標籤）。
/// - 空狀態僅顯示「書架還是空的」＋「手動添加」「掃描」。
struct BookshelfView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var groupingNamespace
    @Namespace private var layoutNamespace

    @State private var selectedBookForDetail: Book?
    @State private var editingBook: Book?
    @State private var deletingBook: Book?
    @State private var showFilterSheet = false
    @State private var showManualAdd = false
    @State private var showSingleScanner = false
    @State private var showBatchScanner = false
    @State private var showBatchEditSheet = false
    @State private var showBatchDeleteSheet = false
    @FocusState private var isSearchFieldFocused: Bool

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 0) {
            toolbarRow
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 10)

            if env.isSearchExpanded {
                expandedSearchBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            contentArea

            if let feedback = env.batchFeedback {
                batchFeedbackBanner(feedback)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if env.isBatchManaging {
                batchBottomActionBar
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(YuriTheme.background)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)
        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: env.batchFeedback)
        .sheet(isPresented: $showFilterSheet) {
            FilterSheetView()
                .environmentObject(env)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showBatchEditSheet) {
            BatchEditSheetView()
                .environmentObject(env)
        }
        .sheet(isPresented: $showBatchDeleteSheet) {
            BatchDeleteSheetView()
                .environmentObject(env)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingBook) { book in
            BookFormView(mode: .edit(book))
                .environmentObject(env)
        }
        .sheet(isPresented: $showManualAdd) {
            BookFormView(mode: .create(prefill: nil))
                .environmentObject(env)
        }
        .fullScreenCover(isPresented: $showSingleScanner) {
            SingleScanView()
                .environmentObject(env)
        }
        .fullScreenCover(isPresented: $showBatchScanner) {
            BatchScanView()
                .environmentObject(env)
        }
        .fullScreenCover(item: $selectedBookForDetail) { book in
            BookDetailPagerView(
                books: env.filteredBooks,
                initialBookID: book.id,
                onEdit: { target in
                    selectedBookForDetail = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        editingBook = target
                    }
                },
                onDelete: { target in
                    selectedBookForDetail = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        deletingBook = target
                    }
                }
            )
            .environmentObject(env)
        }
        .alert("確定要刪除這本書？", isPresented: Binding(
            get: { deletingBook != nil },
            set: { if !$0 { deletingBook = nil } }
        ), presenting: deletingBook) { book in
            Button("取消", role: .cancel) {
                deletingBook = nil
            }
            Button("刪除", role: .destructive) {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.deleteBook(book)
                }
                deletingBook = nil
            }
        } message: { book in
            Text("將從書架移除《\(book.displayTitleWithVolume)》。")
        }
    }

    // MARK: - Compact Icon-Only Toolbar (No Sort Button)

    private var toolbarRow: some View {
        HStack(spacing: 10) {
            // 全部／系列分組（純圖示分段控制，奶油白高亮，附繁中無障礙標籤）
            HStack(spacing: 0) {
                toolbarSegmentIcon(
                    systemName: "book.closed",
                    isSelected: env.groupingMode == .all,
                    namespace: groupingNamespace,
                    effectID: "groupingActive",
                    accessibilityLabel: "全部書籍"
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.groupingMode = .all
                    }
                }
                toolbarSegmentIcon(
                    systemName: "books.vertical",
                    isSelected: env.groupingMode == .series,
                    namespace: groupingNamespace,
                    effectID: "groupingActive",
                    accessibilityLabel: "系列分組"
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.groupingMode = .series
                    }
                }
            }
            .background(YuriTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 1))

            // 清單／封面牆／旋轉書架（純圖示分段控制，奶油白高亮，持久化）
            HStack(spacing: 0) {
                toolbarSegmentIcon(
                    systemName: "list.bullet",
                    isSelected: env.layoutMode == .list,
                    namespace: layoutNamespace,
                    effectID: "layoutActive",
                    accessibilityLabel: "清單模式"
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.layoutMode = .list
                    }
                }
                toolbarSegmentIcon(
                    systemName: "square.grid.2x2",
                    isSelected: env.layoutMode == .coverWall,
                    namespace: layoutNamespace,
                    effectID: "layoutActive",
                    accessibilityLabel: "封面牆模式"
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.layoutMode = .coverWall
                    }
                }
                toolbarSegmentIcon(
                    systemName: "view.3d",
                    isSelected: env.layoutMode == .rotating,
                    namespace: layoutNamespace,
                    effectID: "layoutActive",
                    accessibilityLabel: "旋轉書架模式"
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.layoutMode = .rotating
                    }
                }
            }
            .background(YuriTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 1))

            Spacer()

            // 批量管理按鈕（圓形圖示，與篩選／搜尋一致；進入批量模式時高亮）
            Button {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    if env.isBatchManaging {
                        env.exitBatchMode()
                    } else {
                        env.enterBatchMode()
                    }
                }
            } label: {
                Image(systemName: "checklist")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(
                        env.isBatchManaging ? YuriTheme.background : (env.books.isEmpty ? YuriTheme.textTertiary : YuriTheme.textSecondary)
                    )
                    .frame(width: 34, height: 34)
                    .background(
                        env.isBatchManaging ? YuriTheme.accent : YuriTheme.surface,
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(env.isBatchManaging ? YuriTheme.accent : YuriTheme.border, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle())
            .disabled(env.books.isEmpty)
            .opacity(env.books.isEmpty ? 0.45 : 1)
            .accessibilityLabel("批量管理書籍")

            // 篩選圖示（漏斗樣式，啟用時顯示數字徽章）
            Button {
                showFilterSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    FunnelIcon()
                        .stroke(
                            env.filterCriteria.hasActiveFilters ? YuriTheme.accent : YuriTheme.textSecondary,
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 14, height: 14)
                        .frame(width: 34, height: 34)
                        .background(
                            env.filterCriteria.hasActiveFilters ? YuriTheme.accentSoft : YuriTheme.surface,
                            in: Circle()
                        )
                        .overlay(Circle().strokeBorder(env.filterCriteria.hasActiveFilters ? YuriTheme.accentBorder : YuriTheme.border, lineWidth: 1))

                    if env.filterCriteria.activeFilterCount > 0 {
                        Text("\(env.filterCriteria.activeFilterCount)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(YuriTheme.background)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(YuriTheme.accent, in: Capsule())
                            .offset(x: 4, y: -3)
                    }
                }
            }
            .buttonStyle(YuriPressButtonStyle())
            .accessibilityLabel("篩選書籍")

            // 圓形搜尋圖示（點擊展開搜尋框）
            Button {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.isSearchExpanded.toggle()
                    if env.isSearchExpanded {
                        isSearchFieldFocused = true
                    } else {
                        env.filterCriteria.searchQuery = ""
                        isSearchFieldFocused = false
                    }
                }
            } label: {
                Image(systemName: env.isSearchExpanded ? "xmark" : "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(env.isSearchExpanded || !env.filterCriteria.searchQuery.isEmpty ? YuriTheme.accent : YuriTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(
                        (env.isSearchExpanded || !env.filterCriteria.searchQuery.isEmpty) ? YuriTheme.accentSoft : YuriTheme.surface,
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(
                        (env.isSearchExpanded || !env.filterCriteria.searchQuery.isEmpty) ? YuriTheme.accentBorder : YuriTheme.border,
                        lineWidth: 1
                    ))
            }
            .buttonStyle(YuriPressButtonStyle())
            .accessibilityLabel(env.isSearchExpanded ? "關閉搜尋" : "搜尋書架")
        }
    }

    private func toolbarSegmentIcon(
        systemName: String,
        isSelected: Bool,
        namespace: Namespace.ID,
        effectID: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isSelected ? YuriTheme.background : YuriTheme.textSecondary)
                .frame(width: 36, height: 34)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(YuriTheme.textPrimary)
                            .padding(1)
                            .matchedGeometryEffect(id: effectID, in: namespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Search Bar

    private var expandedSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(YuriTheme.textTertiary)

            TextField("搜尋書名、系列、作者或 ISBN", text: $env.filterCriteria.searchQuery)
                .font(.subheadline)
                .foregroundStyle(YuriTheme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isSearchFieldFocused)

            if !env.filterCriteria.searchQuery.isEmpty {
                Button {
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        env.filterCriteria.searchQuery = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(YuriTheme.textTertiary)
                }
                .accessibilityLabel("清除搜尋")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.accentBorder, lineWidth: 1))
    }

    // MARK: - Content Area

    @ViewBuilder
    private var contentArea: some View {
        if env.books.isEmpty {
            // 空狀態：簡約書本圖示 ＋「書架還是空的」（無多餘小字）＋ Muse 風格三顆膠囊按鈕
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                VStack(spacing: 14) {
                    Image(systemName: "book.closed")
                        .font(.system(size: 46, weight: .light))
                        .foregroundStyle(YuriTheme.textTertiary)

                    Text("書架還是空的")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                }

                threeActionPills
                    .padding(.horizontal, 16)
                    .padding(.top, 28)

                Spacer(minLength: 96)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if env.filteredBooks.isEmpty {
            VStack(spacing: 14) {
                Spacer()
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 28))
                    .foregroundStyle(YuriTheme.textTertiary)
                Text("沒有符合條件的書籍")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(YuriTheme.textSecondary)
                Button("清除搜尋與篩選") {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.filterCriteria = LibraryFilterCriteria()
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(YuriTheme.accentSoft, in: Capsule())
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if env.layoutMode == .rotating {
            ScrollView {
                RotatingBookshelfView(
                    onTapBook: { handleBookTap($0) },
                    onEditBook: { editingBook = $0 },
                    onDeleteBook: { deletingBook = $0 }
                )
                .padding(.bottom, env.isBatchManaging ? 16 : 96)
            }
            .refreshable {
                await env.refreshAllPreservingState()
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if env.groupingMode == .all {
                        booksSectionContent(env.filteredBooks)
                    } else {
                        ForEach(env.groupedFilteredBooks) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                // 規格 5.1：系列標題＋本數，書架頁絕不顯示缺集標籤；批量模式加「整組勾選」（嚴格依系列＋類型）
                                HStack(alignment: .center, spacing: 8) {
                                    Text(group.displayTitle)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(YuriTheme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(group.count) 本")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(YuriTheme.textSecondary)
                                        .fixedSize()
                                    Spacer(minLength: 4)
                                    if env.isBatchManaging {
                                        groupBatchToggleButton(for: group)
                                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                                    }
                                }
                                .padding(.top, 6)

                                booksSectionContent(group.books)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, env.isBatchManaging ? 16 : 96)
            }
            .refreshable {
                // 下拉重新整理僅刷新資料，保留分組、版面與篩選狀態
                await env.refreshAllPreservingState()
            }
        }
    }

    @ViewBuilder
    private func booksSectionContent(_ books: [Book]) -> some View {
        if env.layoutMode == .list {
            LazyVStack(spacing: 8) {
                ForEach(books) { book in
                    BookListRowView(
                        book: book,
                        container: env.container,
                        isBatchMode: env.isBatchManaging,
                        isSelected: env.selectedBookIDs.contains(book.id),
                        reduceMotion: reduceMotion,
                        onTap: { handleBookTap(book) },
                        onEdit: { editingBook = book },
                        onDelete: { deletingBook = book }
                    )
                }
            }
        } else {
            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(books) { book in
                    BookCoverWallCardView(
                        book: book,
                        container: env.container,
                        isBatchMode: env.isBatchManaging,
                        isSelected: env.selectedBookIDs.contains(book.id),
                        reduceMotion: reduceMotion,
                        onTap: { handleBookTap(book) },
                        onEdit: { editingBook = book },
                        onDelete: { deletingBook = book }
                    )
                }
            }
        }
    }

    private func handleBookTap(_ book: Book) {
        if env.isBatchManaging {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                env.toggleSelection(for: book.id)
            }
        } else {
            selectedBookForDetail = book
        }
    }

    private func groupBatchToggleButton(for group: SeriesGroup) -> some View {
        let state = env.groupSelectionState(for: group)
        let title: String
        let icon: String
        let foreground: Color
        let background: Color
        let border: Color

        switch state {
        case .none:
            title = "整組勾選"
            icon = "circle"
            foreground = YuriTheme.textSecondary
            background = YuriTheme.surface
            border = YuriTheme.border
        case .partial(let selected, let total):
            title = "已選 \(selected)/\(total)"
            icon = "minus.circle.fill"
            foreground = YuriTheme.accent
            background = YuriTheme.accentSoft
            border = YuriTheme.accentBorder
        case .all:
            title = "已全選"
            icon = "checkmark.circle.fill"
            foreground = YuriTheme.background
            background = YuriTheme.accent
            border = YuriTheme.accent
        }

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                env.toggleGroupSelection(group)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(background, in: Capsule())
            .overlay(Capsule().strokeBorder(border, lineWidth: 0.75))
        }
        .buttonStyle(YuriPressButtonStyle(scale: 0.96))
        .fixedSize()
        .accessibilityLabel("\(group.displayTitle) \(title)")
    }

    private func batchFeedbackBanner(_ feedback: AppEnvironment.BatchFeedback) -> some View {
        let tint: Color = switch feedback.kind {
        case .success: YuriTheme.success
        case .partial: YuriTheme.warning
        case .error: YuriTheme.danger
        }
        let icon: String = switch feedback.kind {
        case .success: "checkmark.circle.fill"
        case .partial: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }

        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(tint)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(feedback.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                if let detail = feedback.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 4)

            Button {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    env.dismissBatchFeedback()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(YuriTheme.textTertiary)
                    .padding(4)
            }
            .accessibilityLabel("關閉提示")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.45), lineWidth: 1)
        )
    }

    private var batchBottomActionBar: some View {
        let hasSelection = !env.selectedBookIDs.isEmpty
        return HStack(spacing: 10) {
            Button {
                showBatchEditSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                    Text("批量編輯")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(hasSelection ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, 10)
                .background(YuriTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(hasSelection ? YuriTheme.accent : YuriTheme.border, lineWidth: hasSelection ? 1.5 : 1))
            }
            .buttonStyle(YuriPressButtonStyle())
            .disabled(!hasSelection)
            .opacity(hasSelection ? 1 : 0.45)

            Button {
                showBatchDeleteSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .semibold))
                    Text("批量刪除")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(hasSelection ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, 10)
                .background(hasSelection ? YuriTheme.danger : YuriTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(hasSelection ? Color.clear : YuriTheme.border, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle())
            .disabled(!hasSelection)
            .opacity(hasSelection ? 1 : 0.45)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            YuriTheme.background
                .overlay(alignment: .top) {
                    Rectangle().fill(YuriTheme.border.opacity(0.6)).frame(height: 0.5)
                }
        )
    }

    // MARK: - Muse-Style 3 Action Capsules (Manual / Scan / Batch Scan)

    private var threeActionPills: some View {
        HStack(spacing: 10) {
            Button {
                showManualAdd = true
            } label: {
                Text("手動添加")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .padding(.horizontal, 8)
                    .background(YuriTheme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle())

            Button {
                showSingleScanner = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 14, weight: .medium))
                    Text("掃描")
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, 8)
                .background(YuriTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(YuriTheme.accent, lineWidth: 1.5))
            }
            .buttonStyle(YuriPressButtonStyle())

            Button {
                showBatchScanner = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.2.layers.3d")
                        .font(.system(size: 14, weight: .semibold))
                    Text("批次掃描")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(YuriTheme.background)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, 8)
                .background(YuriTheme.accent, in: Capsule())
            }
            .buttonStyle(YuriPressButtonStyle())
        }
    }

    private var bottomActionBar: some View {
        threeActionPills
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                YuriTheme.background
                    .overlay(alignment: .top) {
                        Rectangle().fill(YuriTheme.border.opacity(0.6)).frame(height: 0.5)
                    }
            )
    }
}

// MARK: - Batch Selection Checkmark Badge (Top-Left Corner of Cover)

struct BatchCheckBadge: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? YuriTheme.accent : Color.black.opacity(0.55))
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.white)
            } else {
                Circle()
                    .strokeBorder(YuriTheme.textPrimary.opacity(0.9), lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }
}

// MARK: - Compact List Row (5–6 items per mobile screen, single-line ISBN)

private struct BookListRowView: View {
    let book: Book
    let container: AppGroupContainer
    let isBatchMode: Bool
    let isSelected: Bool
    let reduceMotion: Bool
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            BookCoverView(
                title: book.title,
                volume: book.volume,
                coverPath: book.coverPath,
                coverURL: book.coverURL,
                container: container,
                cornerRadius: 6
            )
            .frame(width: 52, height: 78)
            .overlay(alignment: .topLeading) {
                if isBatchMode {
                    BatchCheckBadge(isSelected: isSelected)
                        .padding(4)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    Text(book.displayTitleWithVolume)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !isBatchMode {
                        // 使用系統原生隔離 Menu，確保上下邊界自動避讓且絕不透出下一列按鈕
                        Menu {
                            Button {
                                onEdit()
                            } label: {
                                Label("編輯", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                onDelete()
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(YuriTheme.textSecondary)
                                .frame(width: 28, height: 24)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("更多操作")
                    }
                }

                if !book.subtitleLine.isEmpty {
                    Text(book.subtitleLine)
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if !book.isbn.isEmpty {
                        Text(book.isbn)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(YuriTheme.textTertiary)
                            .lineLimit(1)
                    }
                    if book.kind.isKnown {
                        YuriPillTag(text: book.kind.displayName)
                    }
                    Spacer(minLength: 0)
                    if let price = book.price {
                        Text(PriceSummaryCalculator.formatNTD(price))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            (isBatchMode && isSelected) ? YuriTheme.accent.opacity(0.09) : YuriTheme.surface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    (isBatchMode && isSelected) ? YuriTheme.accent : YuriTheme.border.opacity(0.6),
                    lineWidth: (isBatchMode && isSelected) ? 1.5 : 0.75
                )
        )
        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: isSelected)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: isBatchMode)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - 3-Column Cover Wall Card (Three-dot Menu below text, never covering cover)

private struct BookCoverWallCardView: View {
    let book: Book
    let container: AppGroupContainer
    let isBatchMode: Bool
    let isSelected: Bool
    let reduceMotion: Bool
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BookCoverView(
                title: book.title,
                volume: book.volume,
                coverPath: book.coverPath,
                coverURL: book.coverURL,
                container: container,
                cornerRadius: 8
            )
            .overlay(alignment: .topLeading) {
                if isBatchMode {
                    BatchCheckBadge(isSelected: isSelected)
                        .padding(6)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }

            Text(book.displayTitleWithVolume)
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)

            HStack(alignment: .center, spacing: 4) {
                Text(book.author.isEmpty ? " " : book.author)
                    .font(.caption2)
                    .foregroundStyle(YuriTheme.textTertiary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // 規格 5.1：三個點置於文字下方右側空白處，絕不遮擋封面；批量模式淡出鎖定高度不跳動
                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label("編輯", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("刪除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(YuriTheme.textSecondary)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .opacity(isBatchMode ? 0 : 1)
                .allowsHitTesting(!isBatchMode)
                .accessibilityLabel("更多操作")
            }
        }
        .padding(4)
        .background(
            (isBatchMode && isSelected) ? YuriTheme.accent.opacity(0.10) : Color.clear,
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    (isBatchMode && isSelected) ? YuriTheme.accent : Color.clear,
                    lineWidth: 1.5
                )
        )
        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: isSelected)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: isBatchMode)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}
