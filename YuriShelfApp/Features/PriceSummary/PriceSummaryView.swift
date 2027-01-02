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

    @State private var priceBasis: PriceSummary.PriceBasis = .actualPaid
    @State private var editingBook: Book?
    @State private var expandSeriesSection = true
    @State private var showAllSeries = false
    @State private var expandPublisherSection = true
    @State private var showAllPublishers = false
    @State private var expandTopBooksSection = true
    @State private var showAllTopBooks = false
    @State private var expandUnpricedSection = true
    @State private var showAllUnpriced = false
    @State private var animateBars = false

    var body: some View {
        let summary = PriceSummaryCalculator.calculate(from: env.books, basis: priceBasis)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 定價 vs 實付花費雙軌切換
                    Picker("", selection: $priceBasis) {
                        Text(L("依實付花費")).tag(PriceSummary.PriceBasis.actualPaid)
                        Text(L("依定價")).tag(PriceSummary.PriceBasis.listPrice)
                    }
                    .pickerStyle(.segmented)

                    summaryCard(summary)

                    collapsibleSection(
                        title: L("各系列小計"),
                        countText: Lf("%d 系列", summary.seriesSubtotals.count),
                        isExpanded: $expandSeriesSection
                    ) {
                        let maxSeriesPrice = max(summary.seriesSubtotals.first?.totalPrice ?? 1, 1)
                        let visible = showAllSeries ? summary.seriesSubtotals : Array(summary.seriesSubtotals.prefix(5))
                        ForEach(visible) { item in
                            subtotalRow(
                                name: item.name,
                                subtitle: Lf("%d 本", item.bookCount),
                                amount: item.totalPrice,
                                barRatio: Double(item.totalPrice) / Double(maxSeriesPrice)
                            )
                        }
                        if summary.seriesSubtotals.count > 5 {
                            expandToggleButton(isShowingAll: $showAllSeries, totalCount: summary.seriesSubtotals.count)
                        }
                    }

                    collapsibleSection(
                        title: L("各出版社小計"),
                        countText: Lf("%d 家", summary.publisherSubtotals.count),
                        isExpanded: $expandPublisherSection
                    ) {
                        let maxPubPrice = max(summary.publisherSubtotals.first?.totalPrice ?? 1, 1)
                        let visible = showAllPublishers ? summary.publisherSubtotals : Array(summary.publisherSubtotals.prefix(5))
                        ForEach(visible) { item in
                            subtotalRow(
                                name: item.name,
                                subtitle: Lf("%d 本", item.bookCount),
                                amount: item.totalPrice,
                                barRatio: Double(item.totalPrice) / Double(maxPubPrice)
                            )
                        }
                        if summary.publisherSubtotals.count > 5 {
                            expandToggleButton(isShowingAll: $showAllPublishers, totalCount: summary.publisherSubtotals.count)
                        }
                    }

                    collapsibleSection(
                        title: L("定價最高書籍"),
                        countText: Lf("%d 本", summary.topPricedBooks.count),
                        isExpanded: $expandTopBooksSection
                    ) {
                        let visible = showAllTopBooks ? summary.topPricedBooks : Array(summary.topPricedBooks.prefix(5))
                        ForEach(visible) { book in
                            let displayAmt = (priceBasis == .actualPaid) ? (book.effectivePaidPrice ?? 0) : (book.price ?? 0)
                            subtotalRow(
                                name: book.displayTitleWithVolume,
                                subtitle: book.subtitleLine,
                                amount: displayAmt
                            )
                        }
                        if summary.topPricedBooks.count > 5 {
                            expandToggleButton(isShowingAll: $showAllTopBooks, totalCount: summary.topPricedBooks.count)
                        }
                    }

                    collapsibleSection(
                        title: L("無定價清單"),
                        countText: Lf("%d 本", summary.unpricedBooks.count),
                        isExpanded: $expandUnpricedSection
                    ) {
                        if summary.unpricedBooks.isEmpty {
                            Text(L("所有書籍皆已填寫定價"))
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
                                        Text(L("補填定價"))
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
            .navigationTitle(L("價格整理"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("關閉")) { dismiss() }
                        .foregroundStyle(YuriTheme.textPrimary)
                }
            }
            .sheet(item: $editingBook) { book in
                BookFormView(mode: .edit(book))
                    .environmentObject(env)
            }
            .onAppear {
                guard !animateBars else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.86)) {
                    animateBars = true
                }
            }
        }
        .yuriAppearance(env)
    }

    private func summaryCard(_ summary: PriceSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(priceBasis == .actualPaid ? L("書庫實際花費") : L("書庫總定價"))
                        .yuriFont(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                    Text(PriceSummaryCalculator.formatNTD(summary.totalPrice))
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(YuriTheme.textPrimary)
                        .contentTransition(.numericText())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(L("平均每本"))
                        .yuriFont(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                    Text(PriceSummaryCalculator.formatNTD(summary.averagePrice))
                        .font(.headline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(YuriTheme.accent)
                        .contentTransition(.numericText())
                }
            }

            if summary.paidRecordedCount > 0 && summary.totalSavingsVsList != 0 {
                let saved = summary.totalSavingsVsList > 0
                let diffText = saved
                    ? Lf("相較定價共省下 %@", PriceSummaryCalculator.formatNTD(summary.totalSavingsVsList))
                    : Lf("相較定價溢價 %@", PriceSummaryCalculator.formatNTD(abs(summary.totalSavingsVsList)))
                HStack(spacing: 6) {
                    Image(systemName: saved ? "tag.fill" : "sparkles")
                        .font(.caption2)
                        .foregroundStyle(saved ? YuriTheme.success : YuriTheme.warning)
                    Text(diffText)
                        .yuriFont(.caption2, weight: .semibold)
                        .foregroundStyle(saved ? YuriTheme.success : YuriTheme.warning)
                    Spacer(minLength: 4)
                    Text(Lf("已紀錄實付價 %d 本", summary.paidRecordedCount))
                        .yuriFont(.caption2)
                        .foregroundStyle(YuriTheme.textTertiary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    (saved ? YuriTheme.success : YuriTheme.warning).opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
            }

            // 小說／漫畫占比視覺條（進場平滑展開動畫）
            VStack(spacing: 8) {
                GeometryReader { geo in
                    HStack(spacing: 3) {
                        if summary.mangaRatio > 0 {
                            Capsule()
                                .fill(YuriTheme.accent)
                                .frame(width: animateBars ? max(6, geo.size.width * summary.mangaRatio) : 0)
                        }
                        if summary.novelRatio > 0 {
                            Capsule()
                                .fill(YuriTheme.textPrimary.opacity(0.62))
                                .frame(maxWidth: animateBars ? .infinity : 0)
                        }
                        if summary.mangaRatio == 0 && summary.novelRatio == 0 {
                            Capsule()
                                .fill(YuriTheme.surfaceElevated)
                        }
                    }
                }
                .frame(height: 8.5)
                .background(YuriTheme.surfaceElevated, in: Capsule())

                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(YuriTheme.accent).frame(width: 7, height: 7)
                        Text("\(L("漫畫")) \(PriceSummaryCalculator.formatNTD(summary.mangaTotalPrice)) (\(summary.mangaCount))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(YuriTheme.textPrimary.opacity(0.62)).frame(width: 7, height: 7)
                        Text("\(L("小說")) \(PriceSummaryCalculator.formatNTD(summary.novelTotalPrice)) (\(summary.novelCount))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }

            Text(Lf("已計價 %d / %d 本", summary.pricedBooksCount, summary.totalBooks))
                .font(.caption2)
                .foregroundStyle(YuriTheme.textTertiary)
        }
        .padding(16)
        .yuriCard(cornerRadius: 16)
    }

    private func collapsibleSection<Content: View>(
        title: String,
        countText: String,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                YuriHaptics.impact(.light)
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    isExpanded.wrappedValue.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    Capsule()
                        .fill(YuriTheme.accent.opacity(isExpanded.wrappedValue ? 0.85 : 0.45))
                        .frame(width: 3, height: 13)
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(YuriTheme.textPrimary)
                    Text(countText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(YuriTheme.textTertiary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textSecondary)
                        .rotationEffect(.degrees(isExpanded.wrappedValue ? 0 : -90))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded.wrappedValue {
                VStack(spacing: 8) {
                    content()
                }
                .padding(.top, 12)
                .compositingGroup()
                .transition(.opacity)
            }
        }
        .padding(15)
        .clipped()
        .yuriCard(cornerRadius: 15)
    }

    private func subtotalRow(name: String, subtitle: String, amount: Int, barRatio: Double? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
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

            if let barRatio, barRatio > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(YuriTheme.surfaceElevated)
                        Capsule()
                            .fill(YuriTheme.accent.opacity(0.65))
                            .frame(width: animateBars ? max(6, geo.size.width * min(max(barRatio, 0), 1)) : 0)
                    }
                }
                .frame(height: 3.5)
            }
        }
        .padding(.vertical, 3)
    }

    private func expandToggleButton(isShowingAll: Binding<Bool>, totalCount: Int) -> some View {
        Button {
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                isShowingAll.wrappedValue.toggle()
            }
        } label: {
            Text(isShowingAll.wrappedValue ? L("收合顯示") : Lf("展開全部（共 %d 項）", totalCount))
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.accent)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        }
    }
}
