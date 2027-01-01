import SwiftUI
import UIKit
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

                    // 使用 iOS 原生分頁物理引擎（預載前後各 2 頁），左右滑動下一本無縫緊貼滑入，絕不出現黑幕空白或反向回彈
                    TabView(selection: $currentIndex) {
                        ForEach(books.indices, id: \.self) { idx in
                            Group {
                                if abs(idx - currentIndex) <= 2, let pageBook = resolvedBook(at: idx) {
                                    BookDetailContentView(book: pageBook, container: env.container)
                                } else {
                                    Color.clear
                                }
                            }
                            .tag(idx)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: currentIndex) { _, _ in
                        YuriHaptics.selection()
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
        .yuriAppearance(env)
        .focusable()
        .onKeyPress(.leftArrow) {
            stepBackward()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            stepForward()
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
            .accessibilityLabel(L("關閉"))

            Spacer()

            Text("\(currentIndex + 1)/\(max(books.count, 1))")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(YuriTheme.textSecondary)
                .contentTransition(.numericText())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(YuriTheme.surface, in: Capsule())

            Spacer()

            Menu {
                Button {
                    onEdit(book)
                } label: {
                    Label(L("編輯書籍"), systemImage: "pencil")
                }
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
                    .font(.caption.weight(.semibold))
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
                .font(.caption.weight(.semibold))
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
        withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
            currentIndex -= 1
        }
    }

    private func stepForward() {
        guard currentIndex < books.count - 1 else {
            showBoundaryMessage(L("已經是最後一本"))
            return
        }
        withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
            currentIndex += 1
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let book: Book
    let container: AppGroupContainer

    @State private var copiedISBN = false

    private var metadataEntries: [(label: String, value: String, isISBN: Bool)] {
        var rows: [(String, String, Bool)] = [(L("系列"), book.series, false)]
        if !book.author.isEmpty { rows.append((L("作者"), book.author, false)) }
        if !book.publisher.isEmpty { rows.append((L("出版社"), book.publisher, false)) }
        if !book.isbn.isEmpty { rows.append(("ISBN", book.isbn, true)) }
        if let edition = book.edition, !edition.isEmpty { rows.append((L("版本"), edition, false)) }
        if book.kind.isKnown { rows.append((L("類型"), book.kind.localizedDisplayName, false)) }
        if let price = book.price {
            let note = book.priceNote.map { "（\($0)）" } ?? ""
            rows.append((L("定價"), "\(PriceSummaryCalculator.formatNTD(price))\(note)", false))
        }
        return rows
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // 大封面置中展示 ＋ 雜誌級柔霧氛圍光暈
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
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

                // 書名 + 集數 + 標籤
                VStack(alignment: .leading, spacing: 9) {
                    Text(book.displayTitleWithVolume)
                        .font(YuriTheme.font(size: 20, weight: .bold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineSpacing(3)

                    HStack(spacing: 7) {
                        if book.kind.isKnown {
                            YuriPillTag(text: book.kind.localizedDisplayName)
                        }
                        if let edition = book.edition, !edition.isEmpty {
                            YuriPillTag(text: edition, color: YuriTheme.textPrimary, background: YuriTheme.surfaceElevated)
                        }
                        if let price = book.price {
                            let label = book.priceNote != nil
                                ? "\(PriceSummaryCalculator.formatNTD(price))（\(book.priceNote!)）"
                                : PriceSummaryCalculator.formatNTD(price)
                            YuriPillTag(text: label, color: YuriTheme.textSecondary, background: YuriTheme.surfaceElevated.opacity(0.75))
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
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(YuriTheme.textPrimary)
                            }
                            Spacer()
                            if let src = book.descriptionSource, !src.isEmpty {
                                Text(Lf("來源：%@", src))
                                    .font(.caption2)
                                    .foregroundStyle(YuriTheme.textTertiary)
                            }
                        }
                        Text(desc)
                            .font(.subheadline)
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
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(YuriTheme.textPrimary)
                        }
                        Text(notes)
                            .font(.subheadline)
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
    }

    private func infoRow(label: String, value: String, isISBN: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .font(.caption)
                .foregroundStyle(YuriTheme.textTertiary)
                .frame(width: 54, alignment: .leading)
            Text(value)
                .font(isISBN ? .caption.monospaced() : .caption.weight(.medium))
                .foregroundStyle(YuriTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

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
                            .font(YuriTheme.font(size: 10.5, weight: .semibold))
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
