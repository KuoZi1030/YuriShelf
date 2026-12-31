import SwiftUI
import YuriShelfCore

/// 規格 5.4 價格整理：
/// - 上方摘要卡：總定價（NT$ 千分位）、平均每本定價、小說／漫畫小計與視覺占比條。
/// - 可收合明細區塊：各系列小計、各出版社小計、定價最高前幾本、無定價清單（預設前 5 名＋展開全部）。
/// - 無定價清單顯示本數，點擊直接進入編輯表單補填定價。
struct PriceSummaryView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editingBook: Book?
    @State private var expandSeriesSection = true
    @State private var showAllSeries = false
    @State private var expandPublisherSection = true
    @State private var showAllPublishers = false
    @State private var expandTopBooksSection = true
    @State private var showAllTopBooks = false
    @State private var expandUnpricedSection = true
    @State private var showAllUnpriced = false

    var body: some View {
        let summary = env.priceSummary

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCard(summary)

                    collapsibleSection(
                        title: "各系列小計",
                        countText: "\(summary.seriesSubtotals.count) 系列",
                        isExpanded: $expandSeriesSection
                    ) {
                        let visible = showAllSeries ? summary.seriesSubtotals : Array(summary.seriesSubtotals.prefix(5))
                        ForEach(visible) { item in
                            subtotalRow(name: item.name, subtitle: "\(item.bookCount) 本", amount: item.totalPrice)
                        }
                        if summary.seriesSubtotals.count > 5 {
                            expandToggleButton(isShowingAll: $showAllSeries, totalCount: summary.seriesSubtotals.count)
                        }
                    }

                    collapsibleSection(
                        title: "各出版社小計",
                        countText: "\(summary.publisherSubtotals.count) 家",
                        isExpanded: $expandPublisherSection
                    ) {
                        let visible = showAllPublishers ? summary.publisherSubtotals : Array(summary.publisherSubtotals.prefix(5))
                        ForEach(visible) { item in
                            subtotalRow(name: item.name, subtitle: "\(item.bookCount) 本", amount: item.totalPrice)
                        }
                        if summary.publisherSubtotals.count > 5 {
                            expandToggleButton(isShowingAll: $showAllPublishers, totalCount: summary.publisherSubtotals.count)
                        }
                    }

                    collapsibleSection(
                        title: "定價最高書籍",
                        countText: "\(summary.topPricedBooks.count) 本",
                        isExpanded: $expandTopBooksSection
                    ) {
                        let visible = showAllTopBooks ? summary.topPricedBooks : Array(summary.topPricedBooks.prefix(5))
                        ForEach(visible) { book in
                            subtotalRow(
                                name: book.displayTitleWithVolume,
                                subtitle: book.subtitleLine,
                                amount: book.price ?? 0
                            )
                        }
                        if summary.topPricedBooks.count > 5 {
                            expandToggleButton(isShowingAll: $showAllTopBooks, totalCount: summary.topPricedBooks.count)
                        }
                    }

                    collapsibleSection(
                        title: "無定價清單",
                        countText: "\(summary.unpricedBooks.count) 本",
                        isExpanded: $expandUnpricedSection
                    ) {
                        if summary.unpricedBooks.isEmpty {
                            Text("所有書籍皆已填寫定價")
                                .font(.caption)
                                .foregroundStyle(YuriTheme.textTertiary)
                                .padding(.vertical, 6)
                        } else {
                            let visible = showAllUnpriced ? summary.unpricedBooks : Array(summary.unpricedBooks.prefix(5))
                            ForEach(visible) { book in
                                Button {
                                    editingBook = book
                                } label: {
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(book.displayTitleWithVolume)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(YuriTheme.textPrimary)
                                                .lineLimit(1)
                                            if !book.subtitleLine.isEmpty {
                                                Text(book.subtitleLine)
                                                    .font(.caption2)
                                                    .foregroundStyle(YuriTheme.textTertiary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Text("補填定價")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(YuriTheme.accent)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2)
                                            .foregroundStyle(YuriTheme.textTertiary)
                                    }
                                    .padding(.vertical, 6)
                                }
                            }
                            if summary.unpricedBooks.count > 5 {
                                expandToggleButton(isShowingAll: $showAllUnpriced, totalCount: summary.unpricedBooks.count)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(YuriTheme.background)
            .navigationTitle("價格整理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(YuriTheme.textPrimary)
                }
            }
            .sheet(item: $editingBook) { book in
                BookFormView(mode: .edit(book))
                    .environmentObject(env)
            }
        }
        .preferredColorScheme(env.appearanceMode.colorScheme)
        .tint(YuriTheme.accent)
    }

    private func summaryCard(_ summary: PriceSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("書庫總定價")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                    Text(PriceSummaryCalculator.formatNTD(summary.totalPrice))
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(YuriTheme.textPrimary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("平均每本")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                    Text(PriceSummaryCalculator.formatNTD(summary.averagePrice))
                        .font(.headline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(YuriTheme.accent)
                }
            }

            // 小說／漫畫占比視覺條
            VStack(spacing: 8) {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        if summary.mangaRatio > 0 {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(YuriTheme.accent)
                                .frame(width: max(4, geo.size.width * summary.mangaRatio))
                        }
                        if summary.novelRatio > 0 {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(YuriTheme.textPrimary.opacity(0.65))
                                .frame(maxWidth: .infinity)
                        }
                        if summary.mangaRatio == 0 && summary.novelRatio == 0 {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(YuriTheme.surfaceElevated)
                        }
                    }
                }
                .frame(height: 8)

                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(YuriTheme.accent).frame(width: 7, height: 7)
                        Text("漫畫 \(PriceSummaryCalculator.formatNTD(summary.mangaTotalPrice))（\(summary.mangaCount) 本）")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(YuriTheme.textPrimary.opacity(0.65)).frame(width: 7, height: 7)
                        Text("小說 \(PriceSummaryCalculator.formatNTD(summary.novelTotalPrice))（\(summary.novelCount) 本）")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                    }
                }
            }

            Text("已計價 \(summary.pricedBooksCount) / \(summary.totalBooks) 本")
                .font(.caption2)
                .foregroundStyle(YuriTheme.textTertiary)
        }
        .padding(16)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75))
    }

    private func collapsibleSection<Content: View>(
        title: String,
        countText: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    isExpanded.wrappedValue.toggle()
                }
            } label: {
                HStack {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(YuriTheme.textPrimary)
                    Text(countText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(YuriTheme.textTertiary)
                    Spacer()
                    Image(systemName: isExpanded.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textSecondary)
                }
            }

            if isExpanded.wrappedValue {
                VStack(spacing: 6) {
                    content()
                }
            }
        }
        .padding(14)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
    }

    private func subtotalRow(name: String, subtitle: String, amount: Int) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(PriceSummaryCalculator.formatNTD(amount))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(YuriTheme.textPrimary)
        }
        .padding(.vertical, 4)
    }

    private func expandToggleButton(isShowingAll: Binding<Bool>, totalCount: Int) -> some View {
        Button {
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                isShowingAll.wrappedValue.toggle()
            }
        } label: {
            Text(isShowingAll.wrappedValue ? "收合顯示" : "展開全部（共 \(totalCount) 項）")
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.accent)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        }
    }
}
