import SwiftUI
import YuriShelfCore

/// U4：長按書籍卡片時顯示的高質感原生 Context Menu 預覽卡（支援深淺色與特裝角標）。
struct BookContextMenuPreview: View {
    let book: Book
    let container: AppGroupContainer
    var showPrice: Bool = false

    var body: some View {
        VStack(spacing: 12) {
            BookCoverView(
                title: book.title,
                volume: book.volume,
                coverPath: book.coverPath,
                coverURL: book.coverURL,
                container: container,
                cornerRadius: 10,
                maxThumbnailPixelSize: 640
            )
            .frame(width: 146, height: 219)
            .shadow(color: .black.opacity(0.32), radius: 10, y: 5)
            .overlay(alignment: .topTrailing) {
                if let badge = EditionBadgeFormatter.shortLabel(for: book.edition, compact: false) {
                    EditionCornerBadge(text: badge, compact: false)
                        .padding(6)
                }
            }

            VStack(spacing: 5) {
                Text(book.displayTitleWithVolume)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if !book.subtitleLine.isEmpty {
                    Text(book.subtitleLine)
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    if book.kind.isKnown {
                        YuriPillTag(text: book.kind.displayName)
                    }
                    if showPrice, let price = book.price {
                        Text(PriceSummaryCalculator.formatNTD(price))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(YuriTheme.accent)
                    }
                    if !book.isbn.isEmpty {
                        Text(book.isbn)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(width: 248)
        .background(YuriTheme.surface)
    }
}

extension View {
    /// 僅在啟用時掛載原生長按 Context Menu，避免批量管理模式下干擾長按或滑動手勢。
    @ViewBuilder
    func yuriContextMenu<MenuItems: View, Preview: View>(
        enabled: Bool,
        @ViewBuilder menuItems: () -> MenuItems,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        if enabled {
            self.contextMenu(menuItems: menuItems, preview: preview)
        } else {
            self
        }
    }
}
