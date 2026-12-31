import SwiftUI
import YuriShelfCore

/// 規格 5.1 書籍簡介頁：
/// - 點擊封面／書名／卡片進入（絕不直接進入編輯表單；編輯入口在右上角與三個點選單）。
/// - 依目前清單順序左右跟手拖移切換上一本／下一本，附邊界阻力回彈與「已經是第一本／最後一本」提示、位置指示（如 `1/72`）與左右按鈕。
/// - 水平手勢僅在水平位移大於垂直位移時啟動，絕不與上下捲動衝突。
struct BookDetailPagerView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let books: [Book]
    let onEdit: (Book) -> Void
    let onDelete: (Book) -> Void

    @State private var currentIndex: Int
    @State private var dragOffsetX: CGFloat = 0
    @State private var boundaryHint: String?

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

    private var currentBook: Book? {
        guard books.indices.contains(currentIndex) else { return nil }
        let base = books[currentIndex]
        return env.books.first(where: { $0.id == base.id }) ?? base
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            YuriTheme.background.ignoresSafeArea()

            if let book = currentBook {
                VStack(spacing: 0) {
                    topBar(book: book)

                    GeometryReader { geo in
                        BookDetailContentView(book: book, container: env.container)
                            .frame(width: geo.size.width)
                            .offset(x: dragOffsetX)
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 18)
                                    .onChanged { value in
                                        let dx = value.translation.width
                                        let dy = value.translation.height
                                        // 只在明顯水平滑動時跟手位移，不干擾上下捲動
                                        guard abs(dx) > abs(dy) * 1.15 else { return }
                                        let isAtStart = (currentIndex == 0 && dx > 0)
                                        let isAtEnd = (currentIndex == books.count - 1 && dx < 0)
                                        if isAtStart || isAtEnd {
                                            // 邊界阻力回彈
                                            dragOffsetX = dx * 0.28
                                        } else {
                                            dragOffsetX = dx
                                        }
                                    }
                                    .onEnded { value in
                                        let dx = value.translation.width
                                        let dy = value.translation.height
                                        let threshold = max(64, geo.size.width * 0.18)

                                        if abs(dx) > abs(dy) * 1.1 {
                                            if dx < -threshold {
                                                stepForward(width: geo.size.width)
                                                return
                                            } else if dx > threshold {
                                                stepBackward(width: geo.size.width)
                                                return
                                            } else if (currentIndex == 0 && dx > 30) {
                                                showBoundaryMessage("已經是第一本")
                                            } else if (currentIndex == books.count - 1 && dx < -30) {
                                                showBoundaryMessage("已經是最後一本")
                                            }
                                        }

                                        withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                                            dragOffsetX = 0
                                        }
                                    }
                            )
                    }

                    bottomPagerBar
                }
            }

            if let boundaryHint {
                Text(boundaryHint)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(YuriTheme.surfaceElevated, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.75))
                    .padding(.bottom, 68)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .preferredColorScheme(.dark)
        .focusable()
        .onKeyPress(.leftArrow) {
            stepBackward(width: 320)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            stepForward(width: 320)
            return .handled
        }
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
            }
            .accessibilityLabel("關閉")

            Spacer()

            Text("\(currentIndex + 1)/\(max(books.count, 1))")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(YuriTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(YuriTheme.surface, in: Capsule())

            Spacer()

            Menu {
                Button {
                    onEdit(book)
                } label: {
                    Label("編輯書籍", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    onDelete(book)
                } label: {
                    Label("刪除書籍", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(YuriTheme.surface, in: Circle())
            }
            .accessibilityLabel("書籍操作")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var bottomPagerBar: some View {
        HStack(spacing: 14) {
            Button {
                stepBackward(width: 320)
            } label: {
                Label("上一本", systemImage: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(currentIndex > 0 ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                stepForward(width: 320)
            } label: {
                HStack(spacing: 4) {
                    Text("下一本")
                    Image(systemName: "chevron.right")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(currentIndex < books.count - 1 ? YuriTheme.textPrimary : YuriTheme.textTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            YuriTheme.background.overlay(alignment: .top) {
                Rectangle().fill(YuriTheme.border.opacity(0.6)).frame(height: 0.5)
            }
        )
    }

    private func stepBackward(width: CGFloat) {
        guard currentIndex > 0 else {
            withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                dragOffsetX = 0
            }
            showBoundaryMessage("已經是第一本")
            return
        }
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            currentIndex -= 1
            dragOffsetX = 0
        }
    }

    private func stepForward(width: CGFloat) {
        guard currentIndex < books.count - 1 else {
            withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                dragOffsetX = 0
            }
            showBoundaryMessage("已經是最後一本")
            return
        }
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            currentIndex += 1
            dragOffsetX = 0
        }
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

private struct BookDetailContentView: View {
    let book: Book
    let container: AppGroupContainer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 大封面置中展示
                HStack {
                    Spacer()
                    BookCoverView(
                        title: book.title,
                        volume: book.volume,
                        coverPath: book.coverPath,
                        coverURL: book.coverURL,
                        container: container,
                        cornerRadius: 12
                    )
                    .frame(width: 176, height: 264)
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
                    Spacer()
                }
                .padding(.top, 6)

                // 書名 + 集數 + 標籤
                VStack(alignment: .leading, spacing: 8) {
                    Text(book.displayTitleWithVolume)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(YuriTheme.textPrimary)

                    HStack(spacing: 8) {
                        if book.kind.isKnown {
                            YuriPillTag(text: book.kind.displayName)
                        }
                        if let edition = book.edition, !edition.isEmpty {
                            YuriPillTag(text: edition, color: YuriTheme.textPrimary, background: YuriTheme.surfaceElevated)
                        }
                        if let price = book.price {
                            let label = book.priceNote != nil
                                ? "\(PriceSummaryCalculator.formatNTD(price))（\(book.priceNote!)）"
                                : PriceSummaryCalculator.formatNTD(price)
                            YuriPillTag(text: label, color: YuriTheme.textSecondary, background: YuriTheme.surface)
                        }
                    }
                }

                // 基本書目資訊卡
                VStack(spacing: 10) {
                    infoRow(label: "系列", value: book.series)
                    if !book.author.isEmpty { infoRow(label: "作者", value: book.author) }
                    if !book.publisher.isEmpty { infoRow(label: "出版社", value: book.publisher) }
                    if !book.isbn.isEmpty { infoRow(label: "ISBN", value: book.isbn, monospaced: true) }
                    if let edition = book.edition, !edition.isEmpty { infoRow(label: "版本", value: edition) }
                    if book.kind.isKnown { infoRow(label: "類型", value: book.kind.displayName) }
                    if let price = book.price {
                        let note = book.priceNote.map { "（\($0)）" } ?? ""
                        infoRow(label: "定價", value: "\(PriceSummaryCalculator.formatNTD(price))\(note)")
                    }
                }
                .padding(14)
                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))

                // 內容簡介與來源
                if let desc = book.description, !desc.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("內容簡介")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(YuriTheme.textPrimary)
                            Spacer()
                            if let src = book.descriptionSource, !src.isEmpty {
                                Text("簡介來源：\(src)")
                                    .font(.caption2)
                                    .foregroundStyle(YuriTheme.textTertiary)
                            }
                        }
                        Text(desc)
                            .font(.subheadline)
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineSpacing(5)
                    }
                    .padding(14)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
                }

                // 使用者備註
                if let notes = book.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("備註")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(YuriTheme.textPrimary)
                        Text(notes)
                            .font(.subheadline)
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineSpacing(4)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private func infoRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.caption)
                .foregroundStyle(YuriTheme.textTertiary)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(monospaced ? .caption.monospaced() : .caption.weight(.medium))
                .foregroundStyle(YuriTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
    }
}
