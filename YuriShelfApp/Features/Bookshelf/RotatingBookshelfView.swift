import SwiftUI
import UIKit
import YuriShelfCore

/// 第 3 種書架模式「旋轉書架」：
/// - 上半部：檔案館極細格紋舞台＋雙引擎立體旋轉書架（預設方案 B：SceneKit 真 3D，可一鍵切換方案 A：SwiftUI 簡約透視）、
///   專屬設定選單（展示 5/10/15/20 本或全部展示＋重複填充開關）、焦點資訊列與 `< 01 / N >` 控制。
/// - 下半部：`02 / ARCHIVE INDEX` 極簡純列表（完整相容搜尋、篩選、全部／系列分組與批量管理）。
struct RotatingBookshelfView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onTapBook: (Book) -> Void
    let onEditBook: (Book) -> Void
    let onDeleteBook: (Book) -> Void

    @State private var activeIndex: Int = 0

    /// 上方旋轉書架來源書籍（全部模式取篩選後全部書；系列分組模式取每個系列的代表書，再依展示上限裁切）。
    private var sourceCarouselBooks: [Book] {
        if env.groupingMode == .series {
            return RotatingShelfLayoutMath.representativeBooks(from: env.groupedFilteredBooks)
        }
        return env.filteredBooks
    }

    private var carouselBooks: [Book] {
        RotatingShelfLayoutMath.carouselItems(from: sourceCarouselBooks, limit: env.rotatingDisplayLimit)
    }

    private var safeActiveIndex: Int {
        RotatingShelfLayoutMath.clampedIndex(activeIndex, count: carouselBooks.count)
    }

    private var activeBook: Book? {
        guard !carouselBooks.isEmpty else { return nil }
        return carouselBooks[safeActiveIndex]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // MARK: 上半部 — 旋轉書架主舞台
            rotatingHeroStage
                .padding(.bottom, 18)

            // MARK: 下半部 — 檔案館純列表
            archiveIndexSection
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
        }
        .onChange(of: carouselBooks.count) { _, newCount in
            activeIndex = RotatingShelfLayoutMath.clampedIndex(activeIndex, count: newCount)
        }
        .onChange(of: env.groupingMode) { _, _ in
            activeIndex = 0
        }
        .onChange(of: env.rotatingDisplayLimit) { _, _ in
            activeIndex = RotatingShelfLayoutMath.clampedIndex(activeIndex, count: carouselBooks.count)
        }
    }

    // MARK: - Top Rotating Hero Stage

    private var rotatingHeroStage: some View {
        ZStack(alignment: .top) {
            ArchivalGridBackdrop()
                .allowsHitTesting(false)

            VStack(spacing: 10) {
                stageControlHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                // 雙引擎旋轉舞台（預設方案 B：SceneKit 真 3D；一鍵切方案 A：SwiftUI 簡約透視）
                Group {
                    if env.rotatingEngine == .sceneKit3D {
                        SceneKitRotatingShelfView(
                            books: carouselBooks,
                            activeIndex: $activeIndex,
                            repeatFill: env.rotatingRepeatFill,
                            container: env.container,
                            isBatchMode: env.isBatchManaging,
                            selectedBookIDs: env.selectedBookIDs,
                            reduceMotion: reduceMotion,
                            onTapActiveBook: onTapBook
                        )
                    } else {
                        SwiftUIRotatingShelfView(
                            books: carouselBooks,
                            activeIndex: $activeIndex,
                            repeatFill: env.rotatingRepeatFill,
                            container: env.container,
                            isBatchMode: env.isBatchManaging,
                            selectedBookIDs: env.selectedBookIDs,
                            reduceMotion: reduceMotion,
                            onTapActiveBook: onTapBook
                        )
                    }
                }
                .frame(height: 292)
                .frame(maxWidth: .infinity)

                if let book = activeBook {
                    activeBookSummaryBar(book)
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                }

                paginationControls
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
            }
        }
    }

    /// 舞台頂部精簡控制列：左側展示摘要、右側「3D 實體／簡約透視」切換＋「展示數／重複填充」設定選單。
    private var stageControlHeader: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(env.groupingMode == .series ? "01 / SERIES CAROUSEL" : "01 / ROTATING SHELF")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(YuriTheme.textTertiary)
                HStack(spacing: 5) {
                    Text(env.rotatingDisplayLimit.shortLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(YuriTheme.textSecondary)
                    Text("·")
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textTertiary)
                    Text(env.rotatingRepeatFill ? "重複輪迴" : "邊界停駐")
                        .font(.caption2)
                        .foregroundStyle(env.rotatingRepeatFill ? YuriTheme.accent : YuriTheme.textTertiary)
                }
            }

            Spacer(minLength: 4)

            // 方案 B（SceneKit 真 3D）與方案 A（SwiftUI 簡約透視）一鍵無縫切換
            HStack(spacing: 0) {
                engineChip(title: "3D 實體", engine: .sceneKit3D)
                engineChip(title: "簡約透視", engine: .swiftUI25D)
            }
            .padding(2)
            .background(YuriTheme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 0.9))

            // 旋轉書架專屬設定選單（展示本數上限＋重複填充開關）
            Menu {
                Section("旋轉書架展示本數") {
                    ForEach(RotatingShelfDisplayLimit.allCases) { limit in
                        Button {
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                env.rotatingDisplayLimit = limit
                            }
                        } label: {
                            if env.rotatingDisplayLimit == limit {
                                Label(limit.displayName, systemImage: "checkmark")
                            } else {
                                Text(limit.displayName)
                            }
                        }
                    }
                }

                Section("輪迴填充設定") {
                    Button {
                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                            env.rotatingRepeatFill.toggle()
                        }
                    } label: {
                        Label(
                            env.rotatingRepeatFill ? "重複填充：開啟（墊底從頭輪迴）" : "重複填充：關閉（墊底停止）",
                            systemImage: env.rotatingRepeatFill ? "repeat.circle.fill" : "arrow.right.to.line"
                        )
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .frame(width: 32, height: 30)
                    .background(YuriTheme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(YuriTheme.border, lineWidth: 0.9))
            }
            .accessibilityLabel("旋轉書架設定")
        }
    }

    private func engineChip(title: String, engine: AppEnvironment.RotatingShelfEngine) -> some View {
        let isSelected = env.rotatingEngine == engine
        return Button {
            guard env.rotatingEngine != engine else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                env.rotatingEngine = engine
            }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? YuriTheme.background : YuriTheme.textSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(isSelected ? YuriTheme.textPrimary : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func activeBookSummaryBar(_ book: Book) -> some View {
        let isSelected = env.selectedBookIDs.contains(book.id)
        let seriesCountText: String? = {
            guard env.groupingMode == .series,
                  let group = env.groupedFilteredBooks.first(where: { $0.seriesKey == book.seriesKey }) else {
                return nil
            }
            return "系列共 \(group.count) 本"
        }()

        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(book.displayTitleWithVolume)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(2)
                    if env.isBatchManaging && isSelected {
                        YuriPillTag(text: "已選", color: YuriTheme.background, background: YuriTheme.accent)
                    }
                }

                let metaParts = [book.subtitleLine, seriesCountText ?? "", book.kind.isKnown ? book.kind.displayName : ""]
                    .filter { !$0.isEmpty }
                if !metaParts.isEmpty {
                    Text(metaParts.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                onTapBook(book)
            } label: {
                Image(systemName: env.isBatchManaging ? (isSelected ? "checkmark.circle.fill" : "circle") : "arrow.up.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(env.isBatchManaging && isSelected ? YuriTheme.accent : YuriTheme.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(YuriTheme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(YuriTheme.border, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle())
            .accessibilityLabel(env.isBatchManaging ? "勾選目前書籍" : "查看書籍詳情")
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onTapBook(book)
        }
    }

    private var paginationControls: some View {
        let total = carouselBooks.count
        let canPrev = RotatingShelfLayoutMath.canStepPrevious(from: safeActiveIndex, count: total, repeatFill: env.rotatingRepeatFill)
        let canNext = RotatingShelfLayoutMath.canStepNext(from: safeActiveIndex, count: total, repeatFill: env.rotatingRepeatFill)
        let currentLabel = String(format: "%02d", total == 0 ? 0 : safeActiveIndex + 1)
        let totalLabel = String(format: "%02d", total)

        return HStack(spacing: 10) {
            if sourceCarouselBooks.count > total {
                Text("上方精選 \(total) / \(sourceCarouselBooks.count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(YuriTheme.textTertiary)
            }

            Spacer()

            HStack(spacing: 14) {
                Button {
                    let prev = RotatingShelfLayoutMath.previousIndex(from: safeActiveIndex, count: total, repeatFill: env.rotatingRepeatFill)
                    if prev != safeActiveIndex {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                            activeIndex = prev
                        }
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(canPrev ? YuriTheme.textPrimary : YuriTheme.textTertiary.opacity(0.4))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .disabled(!canPrev)
                .accessibilityLabel("上一本")

                Text("\(currentLabel) / \(totalLabel)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(YuriTheme.textSecondary)
                    .monospacedDigit()

                Button {
                    let next = RotatingShelfLayoutMath.nextIndex(from: safeActiveIndex, count: total, repeatFill: env.rotatingRepeatFill)
                    if next != safeActiveIndex {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                            activeIndex = next
                        }
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(canNext ? YuriTheme.textPrimary : YuriTheme.textTertiary.opacity(0.4))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .disabled(!canNext)
                .accessibilityLabel("下一本")
            }
        }
    }

    // MARK: - Bottom Pure Archive Index List

    private var archiveIndexSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("02 / ARCHIVE INDEX")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(YuriTheme.textTertiary)
                    Rectangle()
                        .fill(YuriTheme.border.opacity(0.75))
                        .frame(height: 0.75)
                    Rectangle()
                        .fill(YuriTheme.textSecondary)
                        .frame(width: 4, height: 4)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(env.groupingMode == .series ? "系列藏書列表" : "全部書籍列表")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(YuriTheme.textPrimary)
                    Spacer()
                    Text("\(env.filteredBooks.count) 本")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(YuriTheme.textTertiary)
                }
            }

            if env.groupingMode == .all {
                LazyVStack(spacing: 0) {
                    ForEach(Array(env.filteredBooks.enumerated()), id: \.element.id) { idx, book in
                        pureArchiveRow(book: book, indexNumber: idx + 1)
                        if idx < env.filteredBooks.count - 1 {
                            Divider()
                                .overlay(YuriTheme.border.opacity(0.55))
                                .padding(.leading, 66)
                        }
                    }
                }
            } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(env.groupedFilteredBooks) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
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
                                    groupBatchButton(for: group)
                                }
                            }
                            .padding(.top, 4)

                            ForEach(Array(group.books.enumerated()), id: \.element.id) { idx, book in
                                pureArchiveRow(book: book, indexNumber: idx + 1)
                                if idx < group.books.count - 1 {
                                    Divider()
                                        .overlay(YuriTheme.border.opacity(0.55))
                                        .padding(.leading, 66)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func pureArchiveRow(book: Book, indexNumber: Int) -> some View {
        let isSelected = env.selectedBookIDs.contains(book.id)
        let topCode: String = {
            if !book.isbn.isEmpty { return book.isbn }
            return String(format: "NO.%03d", indexNumber)
        }()

        return HStack(alignment: .center, spacing: 14) {
            BookCoverView(
                title: book.title,
                volume: book.volume,
                coverPath: book.coverPath,
                coverURL: book.coverURL,
                container: env.container,
                cornerRadius: 6
            )
            .frame(width: 52, height: 78)
            .overlay(alignment: .topLeading) {
                if env.isBatchManaging {
                    BatchCheckBadge(isSelected: isSelected)
                        .padding(4)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(topCode)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(YuriTheme.textTertiary)
                        .lineLimit(1)
                    if book.kind.isKnown {
                        Text(book.kind.displayName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(YuriTheme.accent)
                    }
                }

                Text(book.displayTitleWithVolume)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !book.subtitleLine.isEmpty {
                    Text(book.subtitleLine)
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !env.isBatchManaging {
                HStack(spacing: 2) {
                    Menu {
                        Button {
                            onEditBook(book)
                        } label: {
                            Label("編輯", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            onDeleteBook(book)
                        } label: {
                            Label("刪除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(YuriTheme.textTertiary)
                            .frame(width: 26, height: 32)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("更多操作")

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(YuriTheme.textTertiary)
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, env.isBatchManaging && isSelected ? 10 : 2)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(env.isBatchManaging && isSelected ? YuriTheme.accentSoft.opacity(0.65) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(env.isBatchManaging && isSelected ? YuriTheme.accent : Color.clear, lineWidth: 1.2)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onTapBook(book)
        }
    }

    private func groupBatchButton(for group: SeriesGroup) -> some View {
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
    }
}

// MARK: - Subtle Archival Hairline Grid Backdrop

private struct ArchivalGridBackdrop: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 28
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = 0
            while y <= size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(path, with: .color(YuriTheme.border.opacity(0.24)), lineWidth: 0.5)
        }
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .white, location: 0.14),
                    .init(color: .white, location: 0.76),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}
