import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 5.1 書籍簡介頁（v1.9.0 全面改寫為 UIKit 原生 `UIPageViewController(.scroll)`）：
/// - 與 iOS 原生「照片」相同的 120Hz 水平分頁物理引擎：18pt 頁間距、原生垂直／水平方向鎖定、跟手輕拂即翻頁、零減速重繪卡頓。
/// - 支援點一下封面全螢幕高清放大（U3：雙指縮放、雙擊放大、下滑關閉）。
/// - 顯示實付價、出版年份、購入通路／購入日期（F4）與自訂標籤（F2），右上角支援一鍵置頂。
struct BookDetailPagerView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let books: [Book]
    let onEdit: (Book) -> Void
    let onDelete: (Book) -> Void

    @State private var currentIndex: Int
    @State private var boundaryHint: String?
    @State private var zoomingBook: Book?
    @State private var pullDismissOffset: CGFloat = 0
    @State private var didTriggerPullDismiss = false

    init(
        books: [Book],
        initialBookID: UUID,
        onEdit: @escaping (Book) -> Void,
        onDelete: @escaping (Book) -> Void
    ) {
        self.books = books
        self.onEdit = onEdit
        self.onDelete = onDelete
        let idx = books.firstIndex(where: { $0.id == initialBookID }) ?? 0
        self._currentIndex = State(initialValue: idx)
    }

    private func resolvedBook(at index: Int) -> Book? {
        guard books.indices.contains(index) else { return nil }
        let base = books[index]
        return env.books.first(where: { $0.id == base.id }) ?? base
    }

    private var currentBook: Book? {
        resolvedBook(at: currentIndex)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            YuriTheme.background.ignoresSafeArea()

            if let book = currentBook {
                VStack(spacing: 0) {
                    topBar(book: book)

                    NativeBookPageViewController(
                        count: books.count,
                        currentIndex: $currentIndex,
                        reduceMotion: reduceMotion
                    ) { index in
                        if let pageBook = resolvedBook(at: index) {
                            BookDetailContentView(
                                book: pageBook,
                                container: env.container,
                                onTapCover: { zoomingBook = pageBook },
                                onPullDownDismiss: { triggerQuickDismiss() }
                            )
                            .environmentObject(env)
                            .yuriAppearance(env)
                        } else {
                            Color.clear
                        }
                    }
                    .ignoresSafeArea(edges: .horizontal)

                    bottomPagerBar
                }
                .offset(y: pullDismissOffset)
                .scaleEffect(1 - min(pullDismissOffset / 1800, 0.05))
                .opacity(1 - min(Double(pullDismissOffset) / 650.0, 0.35))
            }

            if let boundaryHint {
                Text(boundaryHint)
                    .yuriFont(.caption, weight: .semibold)
                    .foregroundStyle(YuriTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(YuriTheme.surfaceElevated, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.75))
                    .padding(.bottom, 68)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .local)
                .onChanged { value in
                    guard !didTriggerPullDismiss else { return }
                    let dx = value.translation.width
                    let dy = value.translation.height
                    // 僅在明顯向下滑（且由頂部區起手或高速度大力下拉）時跟手位移，不干擾左右翻頁與正常閱讀捲動
                    guard dy > 24, dy > abs(dx) * 1.8 else { return }
                    if value.startLocation.y < 140 {
                        pullDismissOffset = min(dy * 0.65, 180)
                    }
                }
                .onEnded { value in
                    guard !didTriggerPullDismiss else { return }
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let predictedY = value.predictedEndTranslation.height
                    let isVerticalDown = dy > 0 && dy > abs(dx) * 1.8
                    let isFirmFastSwipe = isVerticalDown && dy >= 95 && predictedY >= 280
                    let isHeaderPull = isVerticalDown && value.startLocation.y < 140 && dy >= 85
                    if isFirmFastSwipe || isHeaderPull {
                        triggerQuickDismiss()
                    } else if pullDismissOffset > 0 {
                        withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                            pullDismissOffset = 0
                        }
                    }
                }
        )
        .yuriAppearance(env)
        .fullScreenCover(item: $zoomingBook) { book in
            CoverFullscreenZoomView(book: book, container: env.container)
                .environmentObject(env)
        }
    }

    private func triggerQuickDismiss() {
        guard !didTriggerPullDismiss else { return }
        didTriggerPullDismiss = true
        YuriHaptics.impact(.light)
        dismiss()
    }

    private func topBar(book: Book) -> some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(YuriTheme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
            }
            .accessibilityLabel(L("關閉"))

            Spacer()

            HStack(spacing: 5) {
                if book.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(YuriTheme.accent)
                }
                Text("\(currentIndex + 1)/\(max(books.count, 1))")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(YuriTheme.textSecondary)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(YuriTheme.surface, in: Capsule())

            Spacer()

            Menu {
                Button {
                    env.togglePin(for: book)
                } label: {
                    Label(
                        book.isPinned ? L("取消置頂") : L("置頂書籍"),
                        systemImage: book.isPinned ? "pin.slash" : "pin"
                    )
                }
                Button {
                    onEdit(book)
                } label: {
                    Label(L("編輯書籍"), systemImage: "pencil")
                }
                Divider()
                Button(role: .destructive) {
                    onDelete(book)
                } label: {
                    Label(L("刪除書籍"), systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(YuriTheme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
            }
            .accessibilityLabel(L("書籍操作"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var bottomPagerBar: some View {
        HStack(spacing: 14) {
            Button {
                stepBackward()
            } label: {
                Label(L("上一本"), systemImage: "chevron.left")
                    .yuriFont(.caption, weight: .semibold)
                    .foregroundStyle(currentIndex > 0 ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .yuriCard(cornerRadius: 11)
            }
            .buttonStyle(YuriPressButtonStyle())
            .opacity(currentIndex > 0 ? 1 : 0.45)

            Button {
                stepForward()
            } label: {
                HStack(spacing: 4) {
                    Text(L("下一本"))
                    Image(systemName: "chevron.right")
                }
                .yuriFont(.caption, weight: .semibold)
                .foregroundStyle(currentIndex < books.count - 1 ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .yuriCard(cornerRadius: 11)
            }
            .buttonStyle(YuriPressButtonStyle())
            .opacity(currentIndex < books.count - 1 ? 1 : 0.45)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            YuriTheme.background.overlay(alignment: .top) {
                Rectangle().fill(YuriTheme.border.opacity(0.6)).frame(height: 0.5)
            }
        )
    }

    private func stepBackward() {
        guard currentIndex > 0 else {
            showBoundaryMessage(L("已經是第一本"))
            return
        }
        YuriHaptics.selection()
        currentIndex -= 1
    }

    private func stepForward() {
        guard currentIndex < books.count - 1 else {
            showBoundaryMessage(L("已經是最後一本"))
            return
        }
        YuriHaptics.selection()
        currentIndex += 1
    }

    private func showBoundaryMessage(_ msg: String) {
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            boundaryHint = msg
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            if boundaryHint == msg {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    boundaryHint = nil
                }
            }
        }
    }
}

// MARK: - Native UIKit UIPageViewController (120Hz Silky Horizontal Paging)

private final class IndexedBookHostingController<Content: View>: UIHostingController<Content> {
    let pageIndex: Int

    init(pageIndex: Int, rootView: Content) {
        self.pageIndex = pageIndex
        super.init(rootView: rootView)
        view.backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private struct NativeBookPageViewController<PageContent: View>: UIViewControllerRepresentable {
    let count: Int
    @Binding var currentIndex: Int
    let reduceMotion: Bool
    @ViewBuilder let pageBuilder: (Int) -> PageContent

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let controller = UIPageViewController(
            transitionStyle: .scroll,
            navigationOrientation: .horizontal,
            options: [.interPageSpacing: 18]
        )
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        controller.view.backgroundColor = .clear

        if count > 0 {
            let safeIdx = min(max(currentIndex, 0), count - 1)
            let initialVC = IndexedBookHostingController(pageIndex: safeIdx, rootView: pageBuilder(safeIdx))
            controller.setViewControllers([initialVC], direction: .forward, animated: false)
            context.coordinator.displayedIndex = safeIdx
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        guard count > 0 else { return }
        let safeIdx = min(max(currentIndex, 0), count - 1)

        // 若是使用者點底部「上一本／下一本」按鈕觸發索引變化，平順執行動畫翻頁
        if context.coordinator.displayedIndex != safeIdx {
            let direction: UIPageViewController.NavigationDirection = safeIdx > context.coordinator.displayedIndex ? .forward : .reverse
            let targetVC = IndexedBookHostingController(pageIndex: safeIdx, rootView: pageBuilder(safeIdx))
            context.coordinator.displayedIndex = safeIdx
            uiViewController.setViewControllers([targetVC], direction: direction, animated: !reduceMotion)
        } else if let visible = uiViewController.viewControllers?.first as? IndexedBookHostingController<PageContent> {
            // 原地刷新目前頁內容（例如剛切換置頂或編輯完回來）而不干擾手勢狀態
            visible.rootView = pageBuilder(visible.pageIndex)
        }
    }

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: NativeBookPageViewController
        var displayedIndex: Int = 0

        init(parent: NativeBookPageViewController) {
            self.parent = parent
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let current = viewController as? IndexedBookHostingController<PageContent> else { return nil }
            let prev = current.pageIndex - 1
            guard prev >= 0, prev < parent.count else { return nil }
            return IndexedBookHostingController(pageIndex: prev, rootView: parent.pageBuilder(prev))
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let current = viewController as? IndexedBookHostingController<PageContent> else { return nil }
            let next = current.pageIndex + 1
            guard next >= 0, next < parent.count else { return nil }
            return IndexedBookHostingController(pageIndex: next, rootView: parent.pageBuilder(next))
        }

        func pageViewController(
            _ pageViewController: UIPageViewController,
            didFinishAnimating finished: Bool,
            previousViewControllers: [UIViewController],
            transitionCompleted completed: Bool
        ) {
            guard completed,
                  let visible = pageViewController.viewControllers?.first as? IndexedBookHostingController<PageContent> else {
                return
            }
            displayedIndex = visible.pageIndex
            if parent.currentIndex != visible.pageIndex {
                YuriHaptics.selection()
                parent.currentIndex = visible.pageIndex
            }
        }
    }
}

// MARK: - Single Book Detail Page Content

private struct DetailPullOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct BookDetailContentView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let book: Book
    let container: AppGroupContainer
    let onTapCover: () -> Void
    let onPullDownDismiss: () -> Void

    @State private var copiedISBN = false
    @State private var didFireOverscrollDismiss = false

    private var metadataEntries: [(label: String, value: String, isISBN: Bool)] {
        var rows: [(String, String, Bool)] = [(L("系列"), book.series, false)]
        if !book.author.isEmpty { rows.append((L("作者"), book.author, false)) }
        if !book.publisher.isEmpty { rows.append((L("出版社"), book.publisher, false)) }
        if let year = book.publishedYear { rows.append((L("出版年份"), "\(year)", false)) }
        if !book.isbn.isEmpty { rows.append(("ISBN", book.isbn, true)) }
        if let edition = book.edition, !edition.isEmpty { rows.append((L("版本"), edition, false)) }
        if book.kind.isKnown { rows.append((L("類型"), book.kind.localizedDisplayName, false)) }
        if let price = book.price {
            let note = book.priceNote.map { "（\($0)）" } ?? ""
            rows.append((L("定價"), "\(PriceSummaryCalculator.formatNTD(price))\(note)", false))
        }
        if let paid = book.paidPrice {
            rows.append((L("實付價"), PriceSummaryCalculator.formatNTD(paid), false))
        }
        if let channel = book.purchaseChannel, !channel.isEmpty {
            rows.append((L("購入通路"), channel, false))
        }
        if let boughtDate = book.purchaseDate {
            let formatted = boughtDate.formatted(date: .abbreviated, time: .omitted)
            rows.append((L("購入日期"), formatted, false))
        }
        return rows
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: DetailPullOffsetKey.self,
                        value: proxy.frame(in: .named("bookDetailScrollSpace")).minY
                    )
                }
                .frame(height: 0.1)
                // 大封面置中展示 ＋ 雜誌級柔霧氛圍光暈 ＋ U3 點一下高清放大
                VStack(spacing: 8) {
                    ZStack {
                        BookCoverView(
                            title: book.title,
                            volume: book.volume,
                            coverPath: book.coverPath,
                            coverURL: book.coverURL,
                            container: container,
                            cornerRadius: 24,
                            maxThumbnailPixelSize: 180
                        )
                        .frame(width: 220, height: 280)
                        .blur(radius: 36)
                        .opacity(colorScheme == .dark ? 0.28 : 0.22)
                        .allowsHitTesting(false)

                        Button {
                            YuriHaptics.impact(.light)
                            onTapCover()
                        } label: {
                            BookCoverView(
                                title: book.title,
                                volume: book.volume,
                                coverPath: book.coverPath,
                                coverURL: book.coverURL,
                                container: container,
                                cornerRadius: 13,
                                maxThumbnailPixelSize: 900
                            )
                            .frame(width: 178, height: 267)
                            .shadow(color: .black.opacity(colorScheme == .dark ? 0.48 : 0.22), radius: 16, y: 9)
                            .overlay(alignment: .topTrailing) {
                                if let badge = EditionBadgeFormatter.shortLabel(for: book.edition, compact: false) {
                                    EditionCornerBadge(text: badge, compact: false)
                                        .padding(7)
                                }
                            }
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color.white.opacity(0.9))
                                    .padding(6)
                                    .background(Color.black.opacity(0.45), in: Circle())
                                    .padding(7)
                            }
                        }
                        .buttonStyle(YuriPressButtonStyle(scale: 0.97))
                        .accessibilityLabel(L("點一下封面可全螢幕高清放大"))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

                // 書名 + 集數 + 標籤膠囊
                VStack(alignment: .leading, spacing: 9) {
                    Text(book.displayTitleWithVolume)
                        .yuriFont(.title3, weight: .bold)
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineSpacing(3)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            if book.isPinned {
                                YuriPillTag(text: L("已置頂"))
                            }
                            if book.kind.isKnown {
                                YuriPillTag(text: book.kind.localizedDisplayName)
                            }
                            if let edition = book.edition, !edition.isEmpty {
                                YuriPillTag(text: edition, color: YuriTheme.textPrimary, background: YuriTheme.surfaceElevated)
                            }
                            if let paid = book.paidPrice {
                                YuriPillTag(
                                    text: "\(L("實付價")) \(PriceSummaryCalculator.formatNTD(paid))",
                                    color: YuriTheme.success,
                                    background: YuriTheme.success.opacity(0.15)
                                )
                            } else if let price = book.price {
                                let label = book.priceNote != nil
                                    ? "\(PriceSummaryCalculator.formatNTD(price))（\(book.priceNote!)）"
                                    : PriceSummaryCalculator.formatNTD(price)
                                YuriPillTag(text: label, color: YuriTheme.textSecondary, background: YuriTheme.surfaceElevated.opacity(0.75))
                            }
                            ForEach(book.tags, id: \.self) { tag in
                                YuriPillTag(text: "#\(tag)", color: YuriTheme.accent, background: YuriTheme.accentSoft)
                            }
                        }
                    }
                }

                // 基本書目資訊卡（極細分隔線 ＋ ISBN 一鍵複製）
                VStack(spacing: 0) {
                    ForEach(Array(metadataEntries.enumerated()), id: \.offset) { idx, entry in
                        if idx > 0 {
                            Divider()
                                .overlay(YuriTheme.border.opacity(0.45))
                                .padding(.vertical, 9)
                        }
                        infoRow(label: entry.label, value: entry.value, isISBN: entry.isISBN)
                    }
                }
                .padding(15)
                .yuriCard(cornerRadius: 14)

                // 內容簡介與來源
                if let desc = book.description, !desc.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            HStack(spacing: 6) {
                                Capsule()
                                    .fill(YuriTheme.accent)
                                    .frame(width: 3, height: 13)
                                Text(L("內容簡介"))
                                    .yuriFont(.subheadline, weight: .bold)
                                    .foregroundStyle(YuriTheme.textPrimary)
                            }
                            Spacer()
                            if let src = book.descriptionSource, !src.isEmpty {
                                Text(Lf("來源：%@", src))
                                    .yuriFont(.caption2)
                                    .foregroundStyle(YuriTheme.textTertiary)
                            }
                        }
                        Text(desc)
                            .yuriFont(.subheadline)
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineSpacing(6)
                    }
                    .padding(15)
                    .yuriCard(cornerRadius: 14)
                }

                // 使用者備註
                if let notes = book.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Capsule()
                                .fill(YuriTheme.accent.opacity(0.75))
                                .frame(width: 3, height: 13)
                            Text(L("備註"))
                                .yuriFont(.subheadline, weight: .bold)
                                .foregroundStyle(YuriTheme.textPrimary)
                        }
                        Text(notes)
                            .yuriFont(.subheadline)
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineSpacing(5)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .yuriCard(cornerRadius: 14)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .coordinateSpace(name: "bookDetailScrollSpace")
        .onPreferenceChange(DetailPullOffsetKey.self) { minY in
            // 在頂部強力由上往下拉超過 84pt 即絲滑退出詳情頁
            if minY >= 84 && !didFireOverscrollDismiss {
                didFireOverscrollDismiss = true
                onPullDownDismiss()
            } else if minY <= 5 {
                didFireOverscrollDismiss = false
            }
        }
    }

    private func infoRow(label: String, value: String, isISBN: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .yuriFont(.caption)
                .foregroundStyle(YuriTheme.textTertiary)
                .frame(width: 60, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(value)
                .font(isISBN ? .caption.monospaced() : YuriTheme.font(.caption, weight: .medium))
                .foregroundStyle(YuriTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isISBN {
                Button {
                    UIPasteboard.general.string = value
                    YuriHaptics.impact(.light)
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        copiedISBN = true
                    }
                    Task {
                        try? await Task.sleep(nanoseconds: 1_800_000_000)
                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                            copiedISBN = false
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: copiedISBN ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .semibold))
                        Text(copiedISBN ? L("已複製") : L("複製"))
                            .yuriFont(size: 10.5, weight: .semibold)
                    }
                    .foregroundStyle(copiedISBN ? YuriTheme.success : YuriTheme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        (copiedISBN ? YuriTheme.success.opacity(0.15) : YuriTheme.accentSoft),
                        in: Capsule()
                    )
                }
                .buttonStyle(YuriPressButtonStyle(scale: 0.94))
            }
        }
    }
}

// MARK: - U3 Fullscreen Pinch-to-Zoom Cover Viewer

private struct CoverFullscreenZoomView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let book: Book
    let container: AppGroupContainer

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var dismissDragY: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black
                .opacity(max(0.25, 1.0 - abs(dismissDragY) / 380.0))
                .ignoresSafeArea()

            BookCoverView(
                title: book.title,
                volume: book.volume,
                coverPath: book.coverPath,
                coverURL: book.coverURL,
                container: container,
                cornerRadius: 12,
                maxThumbnailPixelSize: 1600
            )
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .padding(.horizontal, 24)
            .scaleEffect(scale)
            .offset(x: offset.width, y: offset.height + dismissDragY)
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        let next = lastScale * value
                        scale = min(max(next, 1.0), 4.0)
                    }
                    .onEnded { _ in
                        if scale <= 1.05 {
                            withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                                scale = 1.0
                                lastScale = 1.0
                                offset = .zero
                                lastOffset = .zero
                            }
                        } else {
                            lastScale = scale
                        }
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        if scale > 1.05 {
                            offset = CGSize(
                                width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                        } else if value.translation.height > 0 {
                            dismissDragY = value.translation.height
                        }
                    }
                    .onEnded { value in
                        if scale > 1.05 {
                            lastOffset = offset
                        } else if value.translation.height > 110 {
                            dismiss()
                        } else {
                            withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                                dismissDragY = 0
                            }
                        }
                    }
            )
            .onTapGesture(count: 2) {
                YuriHaptics.impact(.light)
                withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                    if scale > 1.2 {
                        scale = 1.0
                        lastScale = 1.0
                        offset = .zero
                        lastOffset = .zero
                    } else {
                        scale = 2.4
                        lastScale = 2.4
                    }
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.16), in: Circle())
                    }
                    .accessibilityLabel(L("關閉"))
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)

                Spacer()

                VStack(spacing: 4) {
                    Text(book.displayTitleWithVolume)
                        .yuriFont(.subheadline, weight: .semibold)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    Text(L("雙指縮放・雙擊放大・下滑關閉"))
                        .yuriFont(.caption2)
                        .foregroundStyle(Color.white.opacity(0.65))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.55), in: Capsule())
                .padding(.bottom, 26)
            }
        }
        .statusBarHidden(true)
        .yuriAppearance(env)
    }
}
