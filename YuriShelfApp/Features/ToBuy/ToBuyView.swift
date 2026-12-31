import SwiftUI
import YuriShelfCore

/// 規格 5.5 待買分頁：
/// - 區塊一：缺集優先（小說／漫畫分開、含最新集數、區間合併如「缺第 1-3 集」、依缺集由小到大排序）。
/// - 區塊二：市面百合作品（排除已擁有系列、支援漫畫／小說篩選、標示資料日期、支援擴大搜尋台灣書目）。
/// - 點擊項目僅開啟「蝦皮找書」全站搜尋視窗（書名＋集數 / ISBN 切換，誠實標示庫存與價格以蝦皮頁面為準）。
/// - 嚴禁六家商城站內搜尋連結；嚴禁放置購買檢查入口。
struct ToBuyView: View {
    struct BuySheetTarget: Identifiable {
        let id = UUID()
        let title: String
        let volume: String?
        let isbn: String?
        let author: String
        let publisher: String
        let kind: BookKind
        let price: Int?
        let priceNote: String?
        let coverPath: String?
        let coverURL: String?
        let description: String?
        let descriptionSource: String?
    }

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var discoverKindFilter: BookKind? = nil
    @State private var catalogQuery = ""
    @State private var isSearchingMore = false
    @State private var moreCatalogResults: [BookLookupResult] = []
    @State private var buyTarget: BuySheetTarget?
    @State private var didAttemptCoverRefresh = false

    private var filteredDiscoverItems: [DiscoverItem] {
        env.visibleDiscoverItems.filter { item in
            guard let filter = discoverKindFilter else { return true }
            return item.kind == filter
        }
    }

    private var discoverDataDate: String? {
        env.visibleDiscoverItems.first(where: { !$0.dataDate.isEmpty })?.dataDate
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // 區塊一：缺集優先
                missingSection

                // 區塊二：搜尋更多台灣書目（置於市面百合作品上方，方便直接搜尋）
                moreTaiwanCatalogSection

                // 區塊三：市面百合作品
                discoverSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 104)
        }
        .background(YuriTheme.background)
        .refreshable {
            await env.checkLatestVolumesForLibrary()
            await env.refreshDiscoverItems(force: true)
        }
        .task {
            let cacheVersionKey = "yurishelf.discoverCacheVersion"
            let targetCacheVersion = 3
            let isStaleCacheVersion = UserDefaults.standard.integer(forKey: cacheVersionKey) < targetCacheVersion
            let missingCoverCount = env.discoverItems.filter { $0.coverURL == nil }.count
            let hasMissingCovers = !env.discoverItems.isEmpty && missingCoverCount >= 3
            let missingNovels = !env.discoverItems.isEmpty && !env.discoverItems.contains { $0.kind == .novel }
            let hasDirtyItems = env.discoverItems.contains {
                NonBookFilter.isNonBook(title: $0.title)
                    || $0.title.hasSuffix("首刷")
                    || $0.title.hasSuffix("完")
                    || $0.title.hasSuffix("-全")
            }
            let needsAutoRepair = !didAttemptCoverRefresh && (isStaleCacheVersion || hasMissingCovers || missingNovels || hasDirtyItems)
            if env.discoverItems.isEmpty || needsAutoRepair {
                if needsAutoRepair { didAttemptCoverRefresh = true }
                await env.refreshDiscoverItems(force: needsAutoRepair)
                if !env.discoverItems.isEmpty {
                    UserDefaults.standard.set(targetCacheVersion, forKey: cacheVersionKey)
                }
            }
        }
        .sheet(item: $buyTarget) { target in
            ShopeeBuySheetView(target: target, container: env.container, lookupService: env.lookupService)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Section 1: Missing Volumes First

    private var missingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("缺集優先")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(YuriTheme.textPrimary)
                Spacer()
                Button {
                    Task { await env.checkLatestVolumesForLibrary() }
                } label: {
                    HStack(spacing: 4) {
                        if env.isCheckingLatestVolumes {
                            ProgressView().scaleEffect(0.7).tint(YuriTheme.accent)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption2.weight(.semibold))
                        }
                        Text("檢查最新集數")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(YuriTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(YuriTheme.accentSoft, in: Capsule())
                }
                .disabled(env.isCheckingLatestVolumes || env.books.isEmpty)
            }

            let items = env.missingSeriesItems
            if items.isEmpty {
                Text(env.books.isEmpty ? "書架尚無藏書，加入書籍後將自動偵測缺集" : "目前書架中的系列皆無已知缺集")
                    .font(.caption)
                    .foregroundStyle(YuriTheme.textSecondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(items) { item in
                        missingRow(item)
                    }
                }
            }
        }
    }

    private func missingRow(_ item: MissingSeriesItem) -> some View {
        let detail = item.primaryMissingDetail
        return HStack(spacing: 12) {
            BookCoverView(
                title: item.seriesKey.series,
                volume: String(item.lowestMissingVolume),
                coverPath: detail?.coverURL == nil ? item.referenceCoverPath : nil,
                coverURL: detail?.coverURL ?? item.referenceCoverURL,
                container: env.container,
                cornerRadius: 6
            )
            .frame(width: 48, height: 72)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.displaySeriesTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    YuriPillTag(text: item.missingSummaryLabel)
                }

                let pub = detail?.publisher.isEmpty == false ? detail!.publisher : item.referencePublisher
                let author = detail?.author.isEmpty == false ? detail!.author : item.referenceAuthor
                let meta = [author, pub].filter { !$0.isEmpty }.joined(separator: "・")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if let isbn = detail?.isbn, !isbn.isEmpty {
                        Text(isbn)
                            .font(.caption2.monospaced())
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                    if let price = detail?.price {
                        Text(PriceSummaryCalculator.formatNTD(price))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                    }
                    if let latest = item.latestPublishedVolume {
                        Text("台版最新第 \(latest) 集")
                            .font(.caption2)
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                }
            }
        }
        .padding(10)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.accentBorder.opacity(0.6), lineWidth: 0.75))
        .contentShape(Rectangle())
        .onTapGesture {
            buyTarget = BuySheetTarget(
                title: item.seriesKey.series,
                volume: String(item.lowestMissingVolume),
                isbn: detail?.isbn,
                author: detail?.author ?? item.referenceAuthor,
                publisher: detail?.publisher ?? item.referencePublisher,
                kind: item.seriesKey.kind,
                price: detail?.price,
                priceNote: detail?.priceNote,
                coverPath: detail?.coverURL == nil ? item.referenceCoverPath : nil,
                coverURL: detail?.coverURL ?? item.referenceCoverURL,
                description: detail?.description,
                descriptionSource: detail?.descriptionSource
            )
        }
    }

    // MARK: - Section 2: Discover Yuri Works in Taiwan

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("市面百合作品")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(YuriTheme.textPrimary)
                    if let date = discoverDataDate {
                        Text("資料日期：\(date)")
                            .font(.caption2)
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                }
                Spacer()
                Button {
                    Task { await env.refreshDiscoverItems(force: true) }
                } label: {
                    HStack(spacing: 4) {
                        if env.isRefreshingDiscover {
                            ProgressView().scaleEffect(0.7).tint(YuriTheme.accent)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption2.weight(.semibold))
                        }
                        Text("更新清單")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(YuriTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(YuriTheme.surface, in: Capsule())
                }
                .disabled(env.isRefreshingDiscover)
            }

            // 漫畫／小說篩選膠囊
            HStack(spacing: 8) {
                discoverFilterPill(title: "全部", kind: nil)
                discoverFilterPill(title: "漫畫", kind: .manga)
                discoverFilterPill(title: "小說", kind: .novel)
                Spacer()
            }

            if filteredDiscoverItems.isEmpty {
                Text(env.isRefreshingDiscover ? "正在更新台灣市面百合作品…" : "尚無未擁有的市面百合作品資料，點右上角更新清單")
                    .font(.caption)
                    .foregroundStyle(YuriTheme.textSecondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredDiscoverItems) { item in
                        discoverRow(item)
                    }
                }
            }
        }
    }

    private func discoverFilterPill(title: String, kind: BookKind?) -> some View {
        let selected = discoverKindFilter == kind
        return Button {
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                discoverKindFilter = kind
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? YuriTheme.background : YuriTheme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(selected ? YuriTheme.textPrimary : YuriTheme.surface, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(selected ? Color.clear : YuriTheme.border.opacity(0.65), lineWidth: 0.75)
                )
        }
        .buttonStyle(YuriPressButtonStyle(scale: 0.97))
    }

    private func discoverDisplayTitle(_ item: DiscoverItem) -> String {
        if let vol = item.latestVolume, vol > 0 {
            return "\(item.title) \(vol)"
        }
        return item.title
    }

    private func discoverRow(_ item: DiscoverItem) -> some View {
        HStack(spacing: 12) {
            BookCoverView(
                title: item.title,
                volume: item.latestVolume.map(String.init) ?? "",
                coverPath: nil,
                coverURL: item.coverURL,
                container: env.container,
                cornerRadius: 6
            )
            .frame(width: 48, height: 72)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(discoverDisplayTitle(item))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if item.kind.isKnown {
                        YuriPillTag(text: item.kind.displayName)
                    }
                }

                let meta = [item.author, item.publisher, item.volumeLabel ?? ""].filter { !$0.isEmpty }.joined(separator: "・")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if let price = item.price {
                        Text(PriceSummaryCalculator.formatNTD(price))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                    }
                    if !item.source.isEmpty {
                        Text(item.source)
                            .font(.caption2)
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                }
            }
        }
        .padding(10)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
        .contentShape(Rectangle())
        .onTapGesture {
            buyTarget = BuySheetTarget(
                title: item.title,
                volume: item.latestVolume.map(String.init),
                isbn: item.isbn,
                author: item.author,
                publisher: item.publisher,
                kind: item.kind,
                price: item.price,
                priceNote: nil,
                coverPath: nil,
                coverURL: item.coverURL,
                description: item.description,
                descriptionSource: item.source.isEmpty ? nil : item.source
            )
        }
    }

    // MARK: - Search More Taiwan Catalog

    private var moreTaiwanCatalogSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("搜尋更多台灣書目")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(YuriTheme.textPrimary)

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    TextField("輸入百合書名或作者搜尋墊腳石／金石堂", text: $catalogQuery)
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textPrimary)
                        .submitLabel(.search)
                        .onSubmit { Task { await searchMoreCatalog() } }

                    if !catalogQuery.isEmpty {
                        Button {
                            catalogQuery = ""
                            moreCatalogResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(YuriTheme.textTertiary)
                        }
                        .accessibilityLabel("清除搜尋")
                    }
                }
                .padding(10)
                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.65), lineWidth: 0.75))

                Button("搜尋") {
                    Task { await searchMoreCatalog() }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.background)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(catalogQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearchingMore)
            }

            if isSearchingMore {
                HStack(spacing: 8) {
                    ProgressView().tint(YuriTheme.accent)
                    Text("搜尋台灣書目中…")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                }
            }

            ForEach(moreCatalogResults) { item in
                HStack(spacing: 10) {
                    BookCoverView(
                        title: item.title,
                        volume: item.volume,
                        coverPath: nil,
                        coverURL: item.coverURL,
                        container: env.container,
                        cornerRadius: 6
                    )
                    .frame(width: 44, height: 66)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(item.displayTitleWithVolume)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            if item.isAlreadyOwned {
                                YuriPillTag(text: "已有", color: YuriTheme.success, background: YuriTheme.success.opacity(0.16))
                            }
                        }
                        let meta = [item.author, item.publisher, item.source].filter { !$0.isEmpty }.joined(separator: "・")
                        if !meta.isEmpty {
                            Text(meta)
                                .font(.caption2)
                                .foregroundStyle(YuriTheme.textSecondary)
                                .lineLimit(1)
                        }
                        if let price = item.price {
                            let label = item.priceNote != nil
                                ? "\(PriceSummaryCalculator.formatNTD(price))（\(item.priceNote!)）"
                                : PriceSummaryCalculator.formatNTD(price)
                            Text(label)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(YuriTheme.textTertiary)
                        }
                    }
                }
                .padding(10)
                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture {
                    buyTarget = BuySheetTarget(
                        title: item.title,
                        volume: item.volume.isEmpty ? nil : item.volume,
                        isbn: item.isbn.isEmpty ? nil : item.isbn,
                        author: item.author,
                        publisher: item.publisher,
                        kind: item.kind,
                        price: item.price,
                        priceNote: item.priceNote,
                        coverPath: nil,
                        coverURL: item.coverURL,
                        description: item.description,
                        descriptionSource: item.descriptionSource
                    )
                }
            }
        }
    }

    private func searchMoreCatalog() async {
        let q = catalogQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearchingMore = true
        defer { isSearchingMore = false }
        moreCatalogResults = await env.lookupService.searchCatalog(query: q, ownedBooks: env.books)
    }
}

// MARK: - Shopee Single-Channel Buy Sheet (NO 6-bookstore links!)

private struct ShopeeBuySheetView: View {
    let target: ToBuyView.BuySheetTarget
    let container: AppGroupContainer
    let lookupService: TaiwanBookLookupService
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var searchMode: ShopeeSearchURLBuilder.SearchMode = .titleAndVolume
    @State private var enriched: BookLookupResult?
    @State private var isLoadingDetail = false

    private var resolvedISBN: String? {
        if let raw = target.isbn, !ISBNUtility.digitsOnly(raw).isEmpty { return raw }
        if let extra = enriched?.isbn, !ISBNUtility.digitsOnly(extra).isEmpty { return extra }
        return nil
    }

    private var resolvedAuthor: String {
        !target.author.isEmpty ? target.author : (enriched?.author ?? "")
    }

    private var resolvedPublisher: String {
        !target.publisher.isEmpty ? target.publisher : (enriched?.publisher ?? "")
    }

    private var resolvedPrice: Int? {
        if target.price != nil && target.priceNote == nil { return target.price }
        if let ep = enriched?.price, enriched?.priceNote == nil { return ep }
        return target.price ?? enriched?.price
    }

    private var resolvedPriceNote: String? {
        if target.price != nil && target.priceNote == nil { return nil }
        if enriched?.price != nil && enriched?.priceNote == nil { return nil }
        return target.price != nil ? target.priceNote : enriched?.priceNote
    }

    private var resolvedDescription: String? {
        if let d = target.description, !d.isEmpty { return d }
        if let d = enriched?.description, !d.isEmpty { return d }
        return nil
    }

    private var resolvedDescriptionSource: String? {
        if let d = target.description, !d.isEmpty { return target.descriptionSource }
        return enriched?.descriptionSource
    }

    private var resolvedCoverURL: String? {
        if let targetCover = target.coverURL, !targetCover.isEmpty {
            if CoverImageCache.shared.image(forKey: targetCover) != nil {
                return targetCover
            }
            if let enrichedCover = enriched?.coverURL, !enrichedCover.isEmpty {
                return enrichedCover
            }
            return targetCover
        }
        return enriched?.coverURL
    }

    private var hasValidISBN: Bool {
        !ISBNUtility.digitsOnly(resolvedISBN ?? "").isEmpty
    }

    private var currentKeyword: String {
        ShopeeSearchURLBuilder.keyword(
            title: target.title,
            volume: target.volume,
            isbn: resolvedISBN,
            mode: searchMode
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 14) {
                        BookCoverView(
                            title: target.title,
                            volume: target.volume ?? "",
                            coverPath: target.coverPath,
                            coverURL: resolvedCoverURL,
                            container: container,
                            cornerRadius: 8
                        )
                        .frame(width: 78, height: 117)

                        VStack(alignment: .leading, spacing: 6) {
                            Text([target.title, target.volume ?? ""].filter { !$0.isEmpty }.joined(separator: " "))
                                .font(.headline.weight(.bold))
                                .foregroundStyle(YuriTheme.textPrimary)

                            let meta = [resolvedAuthor, resolvedPublisher].filter { !$0.isEmpty }.joined(separator: "・")
                            if !meta.isEmpty {
                                Text(meta)
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textSecondary)
                            }
                            if let isbn = resolvedISBN, !isbn.isEmpty {
                                Text(isbn)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(YuriTheme.textTertiary)
                            }
                            if let price = resolvedPrice {
                                let label = resolvedPriceNote != nil
                                    ? "\(PriceSummaryCalculator.formatNTD(price))（\(resolvedPriceNote!)）"
                                    : "定價 \(PriceSummaryCalculator.formatNTD(price))"
                                Text(label)
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(YuriTheme.accent)
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    if let desc = resolvedDescription, !desc.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("內容簡介")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(YuriTheme.textPrimary)
                                Spacer()
                                if let src = resolvedDescriptionSource, !src.isEmpty {
                                    Text("簡介來源：\(src)")
                                        .font(.caption2)
                                        .foregroundStyle(YuriTheme.textTertiary)
                                }
                            }
                            Text(desc)
                                .font(.caption)
                                .foregroundStyle(YuriTheme.textSecondary)
                                .lineSpacing(4)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else if isLoadingDetail {
                        HStack(spacing: 8) {
                            ProgressView().scaleEffect(0.8).tint(YuriTheme.accent)
                            Text("載入內容簡介中…")
                                .font(.caption)
                                .foregroundStyle(YuriTheme.textSecondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        Text("台灣書店暫無此書內容簡介")
                            .font(.caption)
                            .foregroundStyle(YuriTheme.textTertiary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    // 關鍵字模式切換（書名＋集數 / ISBN）
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("搜尋方式", selection: $searchMode) {
                            Text(ShopeeSearchURLBuilder.SearchMode.titleAndVolume.rawValue)
                                .tag(ShopeeSearchURLBuilder.SearchMode.titleAndVolume)
                            if hasValidISBN {
                                Text(ShopeeSearchURLBuilder.SearchMode.isbn.rawValue)
                                    .tag(ShopeeSearchURLBuilder.SearchMode.isbn)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text("搜尋關鍵字：\(currentKeyword)")
                            .font(.caption2)
                            .foregroundStyle(YuriTheme.textTertiary)
                            .lineLimit(2)

                        // 單一「蝦皮找書」全站搜尋按鈕
                        Button {
                            if let url = ShopeeSearchURLBuilder.searchURL(
                                title: target.title,
                                volume: target.volume,
                                isbn: resolvedISBN,
                                mode: searchMode
                            ) {
                                openURL(url)
                            }
                        } label: {
                            Label("蝦皮找書", systemImage: "safari")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(YuriTheme.background)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        // 規格 5.5 誠實標示限制
                        Text(ShopeeSearchURLBuilder.disclaimer)
                            .font(.caption2)
                            .foregroundStyle(YuriTheme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(16)
            }
            .background(YuriTheme.background)
            .navigationTitle("購買管道")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(YuriTheme.textSecondary)
                }
            }
            .task {
                let needsDesc = (target.description?.isEmpty != false)
                let needsISBN = ISBNUtility.digitsOnly(target.isbn ?? "").isEmpty
                let needsCover: Bool = {
                    guard target.coverPath == nil else { return false }
                    guard let url = target.coverURL, !url.isEmpty else { return true }
                    return CoverImageCache.shared.image(forKey: url) == nil
                }()
                guard needsDesc || needsISBN || needsCover else { return }
                isLoadingDetail = true
                defer { isLoadingDetail = false }
                enriched = await lookupService.fetchBookDetail(
                    title: target.title,
                    volume: target.volume,
                    isbn: target.isbn,
                    kind: target.kind
                )
            }
        }
        .preferredColorScheme(.dark)
    }
}
