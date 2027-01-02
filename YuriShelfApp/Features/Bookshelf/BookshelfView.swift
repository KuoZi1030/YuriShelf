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
    @State private var activeSwipeRowID: UUID?
    @State private var batchBookFrames: [UUID: CGRect] = [:]
    @State private var isScrubSelecting = false
    @State private var scrubTargetSelected: Bool?
    @State private var scrubTouchedIDs: Set<UUID> = []
    @State private var scrubLastY: CGFloat?
    @FocusState private var isSearchFieldFocused: Bool

    private var gridColumnSpacing: CGFloat {
        switch env.bookshelfDisplayOptions.coverWallColumns {
        case 2: return 12
        case 4: return 7
        default: return 10
        }
    }

    private var gridColumns: [GridItem] {
        let count = min(max(env.bookshelfDisplayOptions.coverWallColumns, 2), 4)
        return Array(repeating: GridItem(.flexible(), spacing: gridColumnSpacing), count: count)
    }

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

            if env.sortOrder != .seriesDefault {
                activeSortBanner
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

            if let deleted = env.lastDeletedBook, !env.isBatchManaging {
                deletedBookUndoToast(deleted)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 86)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if env.isBatchManaging {
                batchBottomActionBar
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(YuriTheme.background)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.layoutMode)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.groupingMode)
        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: env.batchFeedback)
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.lastDeletedBook?.id)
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
        .alert(L("確定要刪除這本書？"), isPresented: Binding(
            get: { deletingBook != nil },
            set: { if !$0 { deletingBook = nil } }
        ), presenting: deletingBook) { book in
            Button(L("取消"), role: .cancel) {
                deletingBook = nil
            }
            Button(L("刪除"), role: .destructive) {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.deleteBook(book)
                }
                deletingBook = nil
            }
        } message: { book in
            Text(Lf("將從書架移除《%@》。", book.displayTitleWithVolume))
        }
    }

    // MARK: - Compact Icon-Only Toolbar (No Sort Button)

    private var toolbarRow: some View {
        HStack(spacing: 7) {
            // 全部／系列分組（純圖示分段控制，奶油白高亮，附繁中無障礙標籤）
            HStack(spacing: 0) {
                toolbarSegmentIcon(
                    systemName: "book.closed",
                    isSelected: env.groupingMode == .all,
                    namespace: groupingNamespace,
                    effectID: "groupingActive",
                    accessibilityLabel: L("全部書籍")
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
                    accessibilityLabel: L("系列分組")
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.groupingMode = .series
                    }
                }
            }
            .background(YuriTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 1))

            // 清單／封面牆（純圖示分段控制，奶油白高亮，持久化）
            HStack(spacing: 0) {
                toolbarSegmentIcon(
                    systemName: "list.bullet",
                    isSelected: env.layoutMode == .list,
                    namespace: layoutNamespace,
                    effectID: "layoutActive",
                    accessibilityLabel: L("清單模式")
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
                    accessibilityLabel: L("封面牆模式")
                ) {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.layoutMode = .coverWall
                    }
                }
            }
            .background(YuriTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border, lineWidth: 1))

            Spacer(minLength: 2)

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
                        env.isBatchManaging ? YuriTheme.onAccent : (env.books.isEmpty ? YuriTheme.textTertiary : YuriTheme.textSecondary)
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
            .accessibilityLabel(L("批量管理書籍"))

            // 顯示設定、排序與工具選單（排序方式、封面欄數、欄位開關、特裝角標、系列折疊）
            Menu {
                Menu {
                    ForEach(LibrarySortOrder.allCases) { order in
                        displayOptionToggle(order.localizedLabel, isOn: env.sortOrder == order) {
                            env.sortOrder = order
                        }
                    }
                } label: {
                    Label("\(L("書架排序"))：\(env.sortOrder.localizedLabel)", systemImage: "arrow.up.arrow.down")
                }

                Section(L("封面牆欄數")) {
                    ForEach([2, 3, 4], id: \.self) { cols in
                        let label: String = switch cols {
                        case 2: L("2 欄（大封面）")
                        case 4: L("4 欄（精簡）")
                        default: L("3 欄（標準）")
                        }
                        displayOptionToggle(label, isOn: env.bookshelfDisplayOptions.coverWallColumns == cols) {
                            env.bookshelfDisplayOptions.coverWallColumns = cols
                        }
                    }
                }

                Section(L("書架卡片顯示欄位")) {
                    displayOptionToggle(L("類型標籤（小說／漫畫）"), isOn: env.bookshelfDisplayOptions.showKindTag) {
                        env.bookshelfDisplayOptions.showKindTag.toggle()
                    }
                    displayOptionToggle(L("作者"), isOn: env.bookshelfDisplayOptions.showAuthor) {
                        env.bookshelfDisplayOptions.showAuthor.toggle()
                    }
                    displayOptionToggle(L("出版社"), isOn: env.bookshelfDisplayOptions.showPublisher) {
                        env.bookshelfDisplayOptions.showPublisher.toggle()
                    }
                    displayOptionToggle(L("版本文字"), isOn: env.bookshelfDisplayOptions.showEdition) {
                        env.bookshelfDisplayOptions.showEdition.toggle()
                    }
                    displayOptionToggle(L("特裝／首刷封面角標"), isOn: env.bookshelfDisplayOptions.showEditionBadge) {
                        env.bookshelfDisplayOptions.showEditionBadge.toggle()
                    }
                    displayOptionToggle("ISBN", isOn: env.bookshelfDisplayOptions.showISBN) {
                        env.bookshelfDisplayOptions.showISBN.toggle()
                    }
                    displayOptionToggle(L("定價（NT$）"), isOn: env.bookshelfDisplayOptions.showPrice) {
                        env.bookshelfDisplayOptions.showPrice.toggle()
                    }
                }

                if env.groupingMode == .series && !env.groupedFilteredBooks.isEmpty {
                    let allIDs = env.groupedFilteredBooks.map(\.id)
                    let allCollapsed = allIDs.allSatisfy { env.collapsedSeriesKeys.contains($0) }
                    Section(L("系列折疊")) {
                        Button {
                            withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                if allCollapsed {
                                    env.expandAllSeries()
                                } else {
                                    env.collapseAllSeries(allIDs)
                                }
                            }
                        } label: {
                            Label(
                                allCollapsed ? L("全部展開系列") : L("全部收合系列"),
                                systemImage: allCollapsed ? "rectangle.expand.vertical" : "rectangle.compress.vertical"
                            )
                        }
                    }
                }

                if env.bookshelfDisplayOptions.isCustomized {
                    Section {
                        Button(L("恢復預設顯示")) {
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                env.bookshelfDisplayOptions = AppEnvironment.BookshelfDisplayOptions()
                            }
                        }
                    }
                }
            } label: {
                let isCustomizedOrSorted = env.bookshelfDisplayOptions.isCustomized || env.sortOrder != .seriesDefault
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isCustomizedOrSorted ? YuriTheme.accent : YuriTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(
                        isCustomizedOrSorted ? YuriTheme.accentSoft : YuriTheme.surface,
                        in: Circle()
                    )
                    .overlay(Circle().strokeBorder(
                        isCustomizedOrSorted ? YuriTheme.accentBorder : YuriTheme.border,
                        lineWidth: 1
                    ))
            }
            .accessibilityLabel(L("書架顯示設定"))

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
                            .foregroundStyle(YuriTheme.onAccent)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(YuriTheme.accent, in: Capsule())
                            .offset(x: 4, y: -3)
                    }
                }
            }
            .buttonStyle(YuriPressButtonStyle())
            .accessibilityLabel(L("篩選書籍"))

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
                    .contentTransition(.symbolEffect(.replace))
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
            .accessibilityLabel(env.isSearchExpanded ? L("關閉搜尋") : L("搜尋書架"))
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
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(isSelected ? YuriTheme.background : YuriTheme.textSecondary)
                .frame(width: 38, height: 34)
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

    private func displayOptionToggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                action()
            }
        } label: {
            if isOn {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    // MARK: - Search Bar

    private var expandedSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(YuriTheme.textTertiary)

            TextField(L("搜尋書名、系列、作者或 ISBN"), text: $env.filterCriteria.searchQuery)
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
                .accessibilityLabel(L("清除搜尋"))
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
                    ZStack {
                        Circle()
                            .fill(YuriTheme.accentSoft)
                            .frame(width: 72, height: 72)
                        Image(systemName: "book.closed")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(YuriTheme.accent)
                    }

                    Text(L("書架還是空的"))
                        .font(YuriTheme.font(size: 19, weight: .semibold))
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
                Spacer(minLength: 2)
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 28))
                    .foregroundStyle(YuriTheme.textTertiary)
                Text(L("沒有符合條件的書籍"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(YuriTheme.textSecondary)
                Button(L("清除搜尋與篩選")) {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.filterCriteria = LibraryFilterCriteria()
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(YuriTheme.accentSoft, in: Capsule())
                Spacer(minLength: 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        YuriScrollDockProbe(
                            coordinateSpaceName: "bookshelfScrollSpace",
                            isDisabled: env.isBatchManaging
                        ) {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
                                env.collapseDockIfAllowed()
                            }
                        }
                        .id("bookshelfTop")

                        if env.groupingMode == .all {
                            booksSectionContent(env.filteredBooks)
                        } else {
                            ForEach(env.groupedFilteredBooks) { group in
                                let isCollapsed = env.collapsedSeriesKeys.contains(group.id)
                                VStack(alignment: .leading, spacing: 0) {
                                    // 規格 5.1：系列標題＋本數（點擊可折疊／展開），實色底＋高 zIndex 防止卡片溢出重疊
                                    HStack(alignment: .center, spacing: 8) {
                                        Button {
                                            YuriHaptics.impact(.light)
                                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                                env.toggleSeriesCollapsed(group.id)
                                            }
                                        } label: {
                                            HStack(alignment: .center, spacing: 7) {
                                                Capsule()
                                                    .fill(YuriTheme.accent.opacity(isCollapsed ? 0.45 : 0.85))
                                                    .frame(width: 3, height: 14)
                                                Image(systemName: "chevron.down")
                                                    .font(.system(size: 10.5, weight: .bold))
                                                    .foregroundStyle(isCollapsed ? YuriTheme.textTertiary : YuriTheme.textSecondary)
                                                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                                                if group.books.contains(where: \.isPinned) {
                                                    Image(systemName: "pin.fill")
                                                        .font(.system(size: 10, weight: .bold))
                                                        .foregroundStyle(YuriTheme.accent)
                                                }
                                                Text(group.displayTitle)
                                                    .yuriFont(.subheadline, weight: .bold)
                                                    .foregroundStyle(YuriTheme.textPrimary)
                                                    .lineLimit(1)
                                                Text(Lf("%d 本", group.count))
                                                    .font(.caption2.weight(.medium).monospacedDigit())
                                                    .foregroundStyle(YuriTheme.textSecondary)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(YuriTheme.surface, in: Capsule())
                                                    .fixedSize()
                                                Spacer(minLength: 4)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("\(group.displayTitle)，共 \(group.count) 本，\(isCollapsed ? "已收合，點一下展開" : "已展開，點一下收合")")

                                        if env.isBatchManaging {
                                            groupBatchToggleButton(for: group)
                                                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                                        }
                                    }
                                    .padding(.top, 8)
                                    .padding(.bottom, isCollapsed ? 4 : 8)
                                    .background(YuriTheme.background)
                                    .zIndex(2)

                                    if !isCollapsed {
                                        booksSectionContent(group.books)
                                            .compositingGroup()
                                            .transition(.opacity)
                                            .zIndex(1)
                                    }
                                }
                                .clipped()
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: isCollapsed)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, env.isBatchManaging ? 16 : 96)
                }
                .id("\(env.groupingMode.rawValue)|\(env.layoutMode.rawValue)|\(env.bookshelfDisplayOptions.coverWallColumns)|\(env.sortOrder.rawValue)")
                .transition(.opacity)
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.2),
                    value: "\(env.groupingMode.rawValue)|\(env.layoutMode.rawValue)|\(env.bookshelfDisplayOptions.coverWallColumns)|\(env.sortOrder.rawValue)"
                )
                .coordinateSpace(name: "bookshelfScrollSpace")
                .onPreferenceChange(BatchBookFramePreferenceKey.self) { frames in
                    if env.isBatchManaging {
                        batchBookFrames = frames
                    }
                }
                .overlay(alignment: .leading) {
                    if env.isBatchManaging {
                        batchLeftScrubZone
                    }
                }
                .onChange(of: env.isBatchManaging) { _, managing in
                    if !managing {
                        resetBatchScrubState()
                        batchBookFrames = [:]
                    }
                }
                .onChange(of: env.filterCriteria) { _, _ in
                    scrollProxy.scrollTo("bookshelfTop", anchor: .top)
                }
                .onChange(of: env.scrollToTopToken) { _, _ in
                    guard env.selectedTab == .bookshelf else { return }
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        scrollProxy.scrollTo("bookshelfTop", anchor: .top)
                    }
                }
                .refreshable {
                    // 下拉重新整理僅刷新資料，保留分組、版面與篩選狀態
                    await env.refreshAllPreservingState()
                }
            }
        }
    }

    @ViewBuilder
    private func booksSectionContent(_ books: [Book]) -> some View {
        if env.layoutMode == .list {
            let canSwipeDelete = env.isSwipeDeleteEnabled
            LazyVStack(spacing: 8) {
                ForEach(books) { book in
                    let deleteActions: [YuriSwipeAction] = canSwipeDelete
                        ? [
                            YuriSwipeAction(
                                title: L("移除"),
                                systemImage: "trash",
                                tint: YuriTheme.danger,
                                foreground: Color.white
                            ) {
                                YuriHaptics.notify(.warning)
                                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                    env.quickDeleteBookWithUndo(book)
                                }
                            }
                        ]
                        : []

                    YuriSwipeRow(
                        rowID: book.id,
                        activeRowID: $activeSwipeRowID,
                        isDisabled: env.isBatchManaging,
                        reduceMotion: reduceMotion,
                        leadingAction: YuriSwipeAction(
                            title: L("編輯"),
                            systemImage: "pencil",
                            tint: YuriTheme.accent,
                            foreground: YuriTheme.onAccent
                        ) {
                            editingBook = book
                        },
                        trailingActions: deleteActions,
                        allowsFullTrailingSwipe: canSwipeDelete
                    ) {
                        BookListRowView(
                            book: book,
                            container: env.container,
                            displayOptions: env.bookshelfDisplayOptions,
                            showPublishedYear: env.sortOrder == .publishedNewest || env.sortOrder == .publishedOldest,
                            isBatchMode: env.isBatchManaging,
                            isSelected: env.selectedBookIDs.contains(book.id),
                            reduceMotion: reduceMotion,
                            onTap: {
                                if activeSwipeRowID != nil {
                                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                        activeSwipeRowID = nil
                                    }
                                } else {
                                    handleBookTap(book)
                                }
                            },
                            onTogglePin: {
                                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                    env.togglePin(for: book)
                                }
                            },
                            onEdit: { editingBook = book },
                            onDelete: { deletingBook = book }
                        )
                        .yuriContextMenu(enabled: !env.isBatchManaging) {
                            bookshelfContextMenuItems(for: book)
                        } preview: {
                            BookContextMenuPreview(book: book, container: env.container)
                        }
                        .background {
                            if env.isBatchManaging {
                                GeometryReader { proxy in
                                    Color.clear.preference(
                                        key: BatchBookFramePreferenceKey.self,
                                        value: [book.id: proxy.frame(in: .named("bookshelfScrollSpace"))]
                                    )
                                }
                            }
                        }
                    }
                }
            }
        } else {
            LazyVGrid(columns: gridColumns, spacing: gridColumnSpacing) {
                ForEach(books) { book in
                    BookCoverWallCardView(
                        book: book,
                        container: env.container,
                        displayOptions: env.bookshelfDisplayOptions,
                        showPublishedYear: env.sortOrder == .publishedNewest || env.sortOrder == .publishedOldest,
                        columnCount: env.bookshelfDisplayOptions.coverWallColumns,
                        isBatchMode: env.isBatchManaging,
                        isSelected: env.selectedBookIDs.contains(book.id),
                        reduceMotion: reduceMotion,
                        onTap: { handleBookTap(book) },
                        onTogglePin: {
                            withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                env.togglePin(for: book)
                            }
                        },
                        onEdit: { editingBook = book },
                        onDelete: { deletingBook = book }
                    )
                    .yuriContextMenu(enabled: !env.isBatchManaging) {
                        bookshelfContextMenuItems(for: book)
                    } preview: {
                        BookContextMenuPreview(book: book, container: env.container)
                    }
                    .background {
                        if env.isBatchManaging {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: BatchBookFramePreferenceKey.self,
                                    value: [book.id: proxy.frame(in: .named("bookshelfScrollSpace"))]
                                )
                            }
                        }
                    }
                }
            }
            .animation(YuriTheme.springAnimation(reduceMotion: reduceMotion), value: env.bookshelfDisplayOptions.coverWallColumns)
        }
    }

    private func handleBookTap(_ book: Book) {
        if env.isBatchManaging {
            YuriHaptics.impact(.light)
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                env.toggleSelection(for: book.id)
            }
        } else {
            selectedBookForDetail = book
        }
    }

    @ViewBuilder
    private func bookshelfContextMenuItems(for book: Book) -> some View {
        Button {
            withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                env.togglePin(for: book)
            }
        } label: {
            Label(
                book.isPinned ? L("取消置頂") : L("置頂書籍"),
                systemImage: book.isPinned ? "pin.slash" : "pin"
            )
        }

        Button {
            UIPasteboard.general.string = book.displayTitleWithVolume
            YuriHaptics.impact(.light)
            env.showToast(L("已複製書名"))
        } label: {
            Label(L("複製書名"), systemImage: "doc.on.doc")
        }

        if !book.isbn.isEmpty {
            Button {
                UIPasteboard.general.string = book.isbn
                YuriHaptics.impact(.light)
                env.showToast(Lf("已複製 ISBN：%@", book.isbn))
            } label: {
                Label(L("複製 ISBN"), systemImage: "barcode")
            }
        }

        if let nextVol = book.numericVolume.map({ $0 + 1 }) {
            Button {
                Task {
                    await env.addNextVolumeToBuy(from: book)
                }
            } label: {
                Label(Lf("將第 %d 集加入待買", nextVol), systemImage: "bag.badge.plus")
            }
        }

        Divider()

        Button {
            editingBook = book
        } label: {
            Label(L("編輯書籍"), systemImage: "pencil")
        }

        Button(role: .destructive) {
            deletingBook = book
        } label: {
            Label(L("刪除書籍"), systemImage: "trash")
        }
    }

    // MARK: - Active Non-Default Sort Chip (+ Inline Auto-Fill Publication Year Bar)

    private var activeSortBanner: some View {
        let isYearSort = (env.sortOrder == .publishedNewest || env.sortOrder == .publishedOldest)
        let missingYears = env.missingPublishedYearCount
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(LibrarySortOrder.allCases) { order in
                        displayOptionToggle(order.localizedLabel, isOn: env.sortOrder == order) {
                            env.sortOrder = order
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(YuriTheme.accent)
                        Text("\(L("書架排序"))：\(env.sortOrder.localizedLabel)")
                            .yuriFont(.caption2, weight: .semibold)
                            .foregroundStyle(YuriTheme.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(YuriTheme.accentSoft, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.75))
                }

                Spacer(minLength: 4)

                Button {
                    YuriHaptics.impact(.light)
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.sortOrder = .seriesDefault
                    }
                } label: {
                    Text(L("還原"))
                        .yuriFont(.caption2, weight: .semibold)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }
            }

            if isYearSort && (missingYears > 0 || env.isEnrichingMissingMetadata) {
                HStack(spacing: 8) {
                    if env.isEnrichingMissingMetadata {
                        ProgressView()
                            .scaleEffect(0.75)
                            .tint(YuriTheme.accent)
                        Text(env.enrichProgressText ?? L("正在補齊…"))
                            .yuriFont(.caption2)
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineLimit(1)
                    } else {
                        Image(systemName: "calendar.badge.exclamationmark")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(YuriTheme.accent)
                        Text(Lf("尚有 %d 本未填出版年份", missingYears))
                            .yuriFont(.caption2)
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if !env.isEnrichingMissingMetadata {
                        Button {
                            YuriHaptics.impact(.light)
                            Task {
                                let res = await env.enrichMissingCoversAndSynopses(publishedYearOnly: true)
                                YuriHaptics.notify(.success)
                                if res.updated > 0 {
                                    env.showToast(Lf("已補齊 %d 本書目資料", res.updated))
                                } else {
                                    env.showToast(L("全部書籍均已具備出版年份"))
                                }
                            }
                        } label: {
                            Text(L("一鍵補齊年份"))
                                .yuriFont(.caption2, weight: .semibold)
                                .foregroundStyle(YuriTheme.onAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(YuriTheme.accent, in: Capsule())
                        }
                        .buttonStyle(YuriPressButtonStyle())
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .yuriCard(cornerRadius: 11)
            }
        }
    }

    // MARK: - Batch Mode Left-Zone Drag Multi-Select

    /// 批量管理模式左側快速連選感應區（涵蓋左側封面與勾選圈；右側書名區仍可正常上下捲動）。
    private var batchLeftScrubZone: some View {
        ZStack(alignment: .leading) {
            Color.clear
                .frame(width: 74)
                .contentShape(Rectangle())

            if isScrubSelecting {
                Capsule()
                    .fill(YuriTheme.accent.opacity(0.75))
                    .frame(width: 3.5)
                    .padding(.vertical, 10)
                    .padding(.leading, 3)
                    .transition(.opacity)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("bookshelfScrollSpace"))
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let moved = hypot(dx, dy)
                    if !isScrubSelecting && moved >= 8 {
                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                            isScrubSelecting = true
                        }
                    }
                    guard isScrubSelecting else { return }
                    applyBatchScrub(at: value.location)
                }
                .onEnded { value in
                    let moved = hypot(value.translation.width, value.translation.height)
                    if !isScrubSelecting && moved < 8 {
                        // 輕點左側封面／勾選圈：直接切換該本勾選
                        if let tappedID = bookID(at: value.location) {
                            YuriHaptics.impact(.light)
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                env.toggleSelection(for: tappedID)
                            }
                        }
                    } else if isScrubSelecting {
                        applyBatchScrub(at: value.location)
                    }
                    resetBatchScrubState()
                }
        )
    }

    private func bookID(at point: CGPoint) -> UUID? {
        batchBookFrames.first { _, frame in
            frame.insetBy(dx: -8, dy: -4).contains(point)
        }?.key
    }

    private func applyBatchScrub(at location: CGPoint) {
        let hitIDs: [UUID]
        if env.layoutMode == .list {
            let minY = min(scrubLastY ?? location.y, location.y)
            let maxY = max(scrubLastY ?? location.y, location.y)
            hitIDs = batchBookFrames
                .filter { _, frame in frame.maxY >= minY && frame.minY <= maxY }
                .sorted { $0.value.minY < $1.value.minY }
                .map(\.key)
        } else {
            // 封面牆：起手在左側區，滑動中可橫跨各欄命中任意卡片
            hitIDs = batchBookFrames
                .filter { _, frame in frame.insetBy(dx: -6, dy: -4).contains(location) }
                .map(\.key)
        }
        scrubLastY = location.y

        guard !hitIDs.isEmpty else { return }

        if scrubTargetSelected == nil, let firstID = hitIDs.first {
            // 首本未勾選 → 本次滑動全選；首本已勾選 → 本次滑動全取消
            scrubTargetSelected = !env.selectedBookIDs.contains(firstID)
        }

        guard let targetSelected = scrubTargetSelected else { return }
        var changedCount = 0
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            for id in hitIDs where !scrubTouchedIDs.contains(id) {
                scrubTouchedIDs.insert(id)
                if targetSelected {
                    if env.selectedBookIDs.insert(id).inserted {
                        changedCount += 1
                    }
                } else {
                    if env.selectedBookIDs.remove(id) != nil {
                        changedCount += 1
                    }
                }
            }
        }
        if changedCount > 0 {
            YuriHaptics.selection()
        }
    }

    private func resetBatchScrubState() {
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            isScrubSelecting = false
        }
        scrubTargetSelected = nil
        scrubTouchedIDs.removeAll()
        scrubLastY = nil
    }

    private func deletedBookUndoToast(_ book: Book) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "trash.circle.fill")
                .font(.subheadline)
                .foregroundStyle(YuriTheme.danger)
            Text(Lf("已移除《%@》", book.displayTitleWithVolume))
                .font(.caption.weight(.medium))
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Button(L("復原")) {
                YuriHaptics.impact(.light)
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.undoQuickDeleteBook()
                }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(YuriTheme.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(YuriTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.9))
        .shadow(color: .black.opacity(0.32), radius: 12, y: 5)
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
            title = L("整組勾選")
            icon = "circle"
            foreground = YuriTheme.textSecondary
            background = YuriTheme.surface
            border = YuriTheme.border
        case .partial(let selected, let total):
            title = Lf("已選 %d/%d", selected, total)
            icon = "minus.circle.fill"
            foreground = YuriTheme.accent
            background = YuriTheme.accentSoft
            border = YuriTheme.accentBorder
        case .all:
            title = L("已全選")
            icon = "checkmark.circle.fill"
            foreground = YuriTheme.onAccent
            background = YuriTheme.accent
            border = YuriTheme.accent
        }

        return Button {
            YuriHaptics.impact(.light)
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
            .accessibilityLabel(L("關閉提示"))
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
                    Text(L("批量編輯"))
                        .font(YuriTheme.font(size: 14, weight: .semibold))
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
                    Text(L("批量刪除"))
                        .font(YuriTheme.font(size: 14, weight: .semibold))
                }
                .foregroundStyle(hasSelection ? Color.white : YuriTheme.textTertiary)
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
                Text(L("手動添加"))
                    .font(YuriTheme.font(size: 14, weight: .medium))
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
                    Text(L("掃描"))
                        .font(YuriTheme.font(size: 14, weight: .medium))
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
                    Text(L("批次掃描"))
                        .font(YuriTheme.font(size: 14, weight: .semibold))
                }
                .foregroundStyle(YuriTheme.onAccent)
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
}

// MARK: - Batch Selection Checkmark Badge (Top-Left Corner of Cover)

private struct BatchCheckBadge: View {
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
    let displayOptions: AppEnvironment.BookshelfDisplayOptions
    let showPublishedYear: Bool
    let isBatchMode: Bool
    let isSelected: Bool
    let reduceMotion: Bool
    let onTap: () -> Void
    let onTogglePin: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var customSubtitleLine: String {
        var parts: [String] = []
        if displayOptions.showAuthor && !book.author.isEmpty { parts.append(book.author) }
        if displayOptions.showPublisher && !book.publisher.isEmpty { parts.append(book.publisher) }
        if displayOptions.showEdition, let edition = book.edition, !edition.isEmpty { parts.append(edition) }
        return parts.joined(separator: "・")
    }

    private var shouldShowFooterRow: Bool {
        showPublishedYear
            || (displayOptions.showISBN && !book.isbn.isEmpty)
            || (displayOptions.showKindTag && book.kind.isKnown)
            || (displayOptions.showPrice && book.effectivePaidPrice != nil)
            || !book.tags.isEmpty
    }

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
            .shadow(color: .black.opacity(0.32), radius: 4, y: 2)
            .overlay(alignment: .topLeading) {
                if isBatchMode {
                    BatchCheckBadge(isSelected: isSelected)
                        .padding(4)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .overlay(alignment: .topTrailing) {
                if !isBatchMode, displayOptions.showEditionBadge,
                   let badge = EditionBadgeFormatter.shortLabel(for: book.edition, compact: true) {
                    EditionCornerBadge(text: badge, compact: true)
                        .padding(3)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    HStack(alignment: .center, spacing: 5) {
                        if book.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(YuriTheme.accent)
                        }
                        Text(book.displayTitleWithVolume)
                            .yuriFont(.subheadline, weight: .semibold)
                            .foregroundStyle(YuriTheme.textPrimary)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if !isBatchMode {
                        // 使用系統原生隔離 Menu，確保上下邊界自動避讓且絕不透出下一列按鈕
                        Menu {
                            Button {
                                onTogglePin()
                            } label: {
                                Label(
                                    book.isPinned ? L("取消置頂") : L("置頂書籍"),
                                    systemImage: book.isPinned ? "pin.slash" : "pin"
                                )
                            }
                            Button {
                                onEdit()
                            } label: {
                                Label(L("編輯"), systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                onDelete()
                            } label: {
                                Label(L("刪除"), systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(YuriTheme.textSecondary)
                                .frame(width: 28, height: 24)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(L("更多操作"))
                    }
                }

                if !customSubtitleLine.isEmpty {
                    Text(customSubtitleLine)
                        .yuriFont(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }

                if shouldShowFooterRow {
                    HStack(spacing: 6) {
                        if displayOptions.showISBN && !book.isbn.isEmpty {
                            Text(book.isbn)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(YuriTheme.textTertiary)
                                .lineLimit(1)
                        }
                        if showPublishedYear {
                            if let year = book.publishedYear {
                                YuriPillTag(text: Lf("%@ 年", String(year)), color: YuriTheme.accent, background: YuriTheme.accentSoft)
                            } else {
                                YuriPillTag(text: L("未填年份"), color: YuriTheme.textTertiary, background: YuriTheme.surfaceElevated)
                            }
                        }
                        if displayOptions.showKindTag && book.kind.isKnown {
                            YuriPillTag(text: book.kind.localizedDisplayName)
                        }
                        ForEach(book.tags.prefix(2), id: \.self) { tag in
                            YuriPillTag(text: "#\(tag)", color: YuriTheme.textSecondary, background: YuriTheme.surfaceElevated)
                        }
                        Spacer(minLength: 0)
                        if displayOptions.showPrice, let displayPrice = book.effectivePaidPrice {
                            Text(PriceSummaryCalculator.formatNTD(displayPrice))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(book.paidPrice != nil ? YuriTheme.accent : YuriTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            (isBatchMode && isSelected) ? YuriTheme.accent.opacity(0.09) : YuriTheme.surface,
            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(
                    (isBatchMode && isSelected) ? YuriTheme.accent : YuriTheme.border.opacity(0.65),
                    lineWidth: (isBatchMode && isSelected) ? 1.5 : 0.75
                )
        )
        .shadow(color: Color.black.opacity(0.06), radius: 5, x: 0, y: 2)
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
    let displayOptions: AppEnvironment.BookshelfDisplayOptions
    let showPublishedYear: Bool
    let columnCount: Int
    let isBatchMode: Bool
    let isSelected: Bool
    let reduceMotion: Bool
    let onTap: () -> Void
    let onTogglePin: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var isCompactGrid: Bool { columnCount >= 4 }

    private var wallPrimaryMeta: String {
        var parts: [String] = []
        if displayOptions.showAuthor && !book.author.isEmpty { parts.append(book.author) }
        if displayOptions.showPublisher && !book.publisher.isEmpty { parts.append(book.publisher) }
        if displayOptions.showEdition, let edition = book.edition, !edition.isEmpty { parts.append(edition) }
        return parts.joined(separator: "・")
    }

    private var shouldShowWallBadgeRow: Bool {
        showPublishedYear
            || (displayOptions.showKindTag && book.kind.isKnown)
            || (displayOptions.showPrice && book.effectivePaidPrice != nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompactGrid ? 4 : 5) {
            BookCoverView(
                title: book.title,
                volume: book.volume,
                coverPath: book.coverPath,
                coverURL: book.coverURL,
                container: container,
                cornerRadius: isCompactGrid ? 6 : 8
            )
            .shadow(color: .black.opacity(0.36), radius: isCompactGrid ? 4 : 6, y: 3)
            .overlay(alignment: .topLeading) {
                if isBatchMode {
                    BatchCheckBadge(isSelected: isSelected)
                        .padding(isCompactGrid ? 4 : 6)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else if book.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: isCompactGrid ? 8 : 9.5, weight: .bold))
                        .foregroundStyle(YuriTheme.onAccent)
                        .padding(isCompactGrid ? 4 : 5)
                        .background(YuriTheme.accent, in: Circle())
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                        .padding(isCompactGrid ? 4 : 5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if displayOptions.showEditionBadge,
                   let badge = EditionBadgeFormatter.shortLabel(for: book.edition, compact: isCompactGrid) {
                    EditionCornerBadge(text: badge, compact: isCompactGrid)
                        .padding(isCompactGrid ? 3 : 5)
                }
            }

            Text(book.displayTitleWithVolume)
                .yuriFont(size: isCompactGrid ? 11 : 12, weight: .semibold)
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: isCompactGrid ? 27 : 30, alignment: .topLeading)

            HStack(alignment: .center, spacing: 2) {
                Text(wallPrimaryMeta.isEmpty ? " " : wallPrimaryMeta)
                    .yuriFont(size: isCompactGrid ? 9.5 : 11, weight: .regular)
                    .foregroundStyle(YuriTheme.textTertiary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // 規格 5.1：三個點置於文字下方右側空白處，絕不遮擋封面；批量模式淡出鎖定高度不跳動
                Menu {
                    Button {
                        onTogglePin()
                    } label: {
                        Label(
                            book.isPinned ? L("取消置頂") : L("置頂書籍"),
                            systemImage: book.isPinned ? "pin.slash" : "pin"
                        )
                    }
                    Button {
                        onEdit()
                    } label: {
                        Label(L("編輯"), systemImage: "pencil")
                    }
                    Divider()
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label(L("刪除"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: isCompactGrid ? 11 : 13, weight: .semibold))
                        .foregroundStyle(YuriTheme.textSecondary)
                        .frame(width: isCompactGrid ? 20 : 24, height: 20)
                        .contentShape(Rectangle())
                }
                .opacity(isBatchMode ? 0 : 1)
                .allowsHitTesting(!isBatchMode)
                .accessibilityLabel(L("更多操作"))
            }

            if shouldShowWallBadgeRow {
                HStack(spacing: 4) {
                    if showPublishedYear {
                        Text(book.publishedYear.map { Lf("%@ 年", String($0)) } ?? L("未填年份"))
                            .font(.system(size: isCompactGrid ? 8.5 : 9.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(book.publishedYear != nil ? YuriTheme.accent : YuriTheme.textTertiary)
                            .padding(.horizontal, isCompactGrid ? 4 : 5)
                            .padding(.vertical, 1.5)
                            .background(book.publishedYear != nil ? YuriTheme.accentSoft : YuriTheme.surfaceElevated, in: Capsule())
                    } else if displayOptions.showKindTag && book.kind.isKnown {
                        Text(book.kind.localizedDisplayName)
                            .font(.system(size: isCompactGrid ? 8.5 : 9.5, weight: .medium))
                            .foregroundStyle(YuriTheme.accent)
                            .padding(.horizontal, isCompactGrid ? 4 : 5)
                            .padding(.vertical, 1.5)
                            .background(YuriTheme.accentSoft, in: Capsule())
                    }
                    Spacer(minLength: 0)
                    if displayOptions.showPrice, let displayPrice = book.effectivePaidPrice {
                        Text(PriceSummaryCalculator.formatNTD(displayPrice))
                            .font(.system(size: isCompactGrid ? 9 : 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(book.paidPrice != nil ? YuriTheme.accent : YuriTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }

            if displayOptions.showISBN && !book.isbn.isEmpty {
                Text(book.isbn)
                    .font(.system(size: isCompactGrid ? 8.5 : 9.5, design: .monospaced))
                    .foregroundStyle(YuriTheme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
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

private struct BatchBookFramePreferenceKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
