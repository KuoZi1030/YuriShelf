import SwiftUI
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

    @State private var selectedBookForDetail: Book?
    @State private var editingBook: Book?
    @State private var deletingBook: Book?
    @State private var showFilterSheet = false
    @State private var showManualAdd = false
    @State private var showSingleScanner = false
    @State private var showBatchScanner = false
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
                .padding(.top, 8)
                .padding(.bottom, 6)

            if env.isSearchExpanded {
                expandedSearchBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            contentArea

            if !env.books.isEmpty {
                bottomActionBar
            }
        }
        .background(YuriTheme.background)
        .sheet(isPresented: $showFilterSheet) {
            FilterSheetView()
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
            // 全部／系列分組（純圖示分段控制 + 繁中無障礙標籤）
            HStack(spacing: 2) {
                toolbarSegmentIcon(
                    systemName: "square.stack",
                    isSelected: env.groupingMode == .all,
                    accessibilityLabel: "全部書籍"
                ) {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.groupingMode = .all
                    }
                }
                toolbarSegmentIcon(
                    systemName: "books.vertical",
                    isSelected: env.groupingMode == .series,
                    accessibilityLabel: "系列分組"
                ) {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.groupingMode = .series
                    }
                }
            }
            .padding(3)
            .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 0.75))

            // 清單／封面牆（純圖示分段控制 + 持久化）
            HStack(spacing: 2) {
                toolbarSegmentIcon(
                    systemName: "list.bullet",
                    isSelected: env.layoutMode == .list,
                    accessibilityLabel: "清單模式"
                ) {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.layoutMode = .list
                    }
                }
                toolbarSegmentIcon(
                    systemName: "square.grid.3x3",
                    isSelected: env.layoutMode == .coverWall,
                    accessibilityLabel: "封面牆模式"
                ) {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.layoutMode = .coverWall
                    }
                }
            }
            .padding(3)
            .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 0.75))

            Spacer()

            // 篩選圖示（啟用時顯示數字徽章）
            Button {
                showFilterSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(env.filterCriteria.hasActiveFilters ? YuriTheme.accent : YuriTheme.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(
                            env.filterCriteria.hasActiveFilters ? YuriTheme.accentSoft : YuriTheme.surface,
                            in: Circle()
                        )
                        .overlay(Circle().strokeBorder(env.filterCriteria.hasActiveFilters ? YuriTheme.accentBorder : YuriTheme.border, lineWidth: 0.75))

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
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(env.isSearchExpanded || !env.filterCriteria.searchQuery.isEmpty ? YuriTheme.accent : YuriTheme.textSecondary)
                    .frame(width: 36, height: 36)
                    .background(
                        (env.isSearchExpanded || !env.filterCriteria.searchQuery.isEmpty) ? YuriTheme.accentSoft : YuriTheme.surface,
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(YuriTheme.border, lineWidth: 0.75))
            }
            .accessibilityLabel(env.isSearchExpanded ? "關閉搜尋" : "搜尋書架")
        }
    }

    private func toolbarSegmentIcon(
        systemName: String,
        isSelected: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                .frame(width: 34, height: 30)
                .background(isSelected ? YuriTheme.accent.opacity(0.28) : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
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
            // 規格 5.1 空狀態：僅顯示「書架還是空的」，不加額外說明小字；下方左「手動添加」、右「掃描」
            VStack(spacing: 20) {
                Spacer()
                Text("書架還是空的")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                HStack(spacing: 12) {
                    Button {
                        showManualAdd = true
                    } label: {
                        Label("手動添加", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(YuriTheme.textPrimary)
                            .frame(minWidth: 124)
                            .padding(.vertical, 12)
                            .background(YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 1))
                    }
                    Button {
                        showSingleScanner = true
                    } label: {
                        Label("掃描", systemImage: "barcode.viewfinder")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(YuriTheme.background)
                            .frame(minWidth: 124)
                            .padding(.vertical, 12)
                            .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                Spacer()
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
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if env.groupingMode == .all {
                        booksSectionContent(env.filteredBooks)
                    } else {
                        ForEach(env.groupedFilteredBooks) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                // 規格 5.1：系列標題＋本數，書架頁絕不顯示缺集標籤
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(group.displayTitle)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(YuriTheme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(group.count) 本")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(YuriTheme.textSecondary)
                                }
                                .padding(.top, 6)

                                booksSectionContent(group.books)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 16)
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
                        onTap: { selectedBookForDetail = book },
                        onEdit: { editingBook = book },
                        onDelete: { deletingBook = book }
                    )
                }
            }
        } else {
            LazyVGrid(columns: gridColumns, spacing: 14) {
                ForEach(books) { book in
                    BookCoverWallCardView(
                        book: book,
                        container: env.container,
                        onTap: { selectedBookForDetail = book },
                        onEdit: { editingBook = book },
                        onDelete: { deletingBook = book }
                    )
                }
            }
        }
    }

    // MARK: - Bottom 3 Action Buttons (Manual / Scan / Batch Scan)

    private var bottomActionBar: some View {
        HStack(spacing: 10) {
            Button {
                showManualAdd = true
            } label: {
                Label("手動添加", systemImage: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 0.75))
            }

            Button {
                showSingleScanner = true
            } label: {
                Label("掃描", systemImage: "barcode.viewfinder")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.background)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            Button {
                showBatchScanner = true
            } label: {
                Label("批次掃描", systemImage: "viewfinder.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(YuriTheme.accentSoft, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(YuriTheme.accentBorder, lineWidth: 0.75))
            }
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
}

// MARK: - Compact List Row (5–6 items per mobile screen, single-line ISBN)

private struct BookListRowView: View {
    let book: Book
    let container: AppGroupContainer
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

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    Text(book.displayTitleWithVolume)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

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
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - 3-Column Cover Wall Card (Three-dot Menu below text, never covering cover)

private struct BookCoverWallCardView: View {
    let book: Book
    let container: AppGroupContainer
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
            .onTapGesture(perform: onTap)

            Text(book.displayTitleWithVolume)
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
                .onTapGesture(perform: onTap)

            HStack(alignment: .center, spacing: 4) {
                Text(book.author.isEmpty ? " " : book.author)
                    .font(.caption2)
                    .foregroundStyle(YuriTheme.textTertiary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // 規格 5.1：三個點置於文字下方右側空白處，絕不遮擋封面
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
                .accessibilityLabel("更多操作")
            }
        }
    }
}
