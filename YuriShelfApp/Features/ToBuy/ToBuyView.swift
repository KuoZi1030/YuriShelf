import SwiftUI
import UIKit
import YuriShelfCore

/// 純淨版待買清單分頁：
/// - 僅保留使用者「手動加入」或「掃描加入」的個人待買書籍（徹底移除市面清單與搜尋爬蟲區塊）。
/// - 每本書左側提供空心圓點（○）：點一下勾選後以玫瑰粉打勾動畫消除並自動移入「我的書架」，附 4 秒復原提示。
/// - 點擊書籍卡片可檢視內容簡介並一鍵「蝦皮找書」；若書架已有藏書，下方保留「缺集優先」自動偵測。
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

    @State private var buyTarget: BuySheetTarget?
    @State private var showManualAddToBuy = false
    @State private var showScanAddToBuy = false
    @State private var editingToBuyItem: Book?
    @State private var deletingToBuyItem: Book?
    @State private var completingIDs: Set<UUID> = []

    private var estimatedToBuyTotal: Int {
        env.toBuyItems.compactMap(\.price).reduce(0, +)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 頂部快速操作：手動加入 ＋ 掃描加入
                    quickAddActionBar

                    // 核心區塊：我的待買清單（左側空心圓點一鍵勾選移入書架）
                    personalToBuySection

                    // 若書架有藏書，保留自動偵測的缺集優先區塊
                    if !env.books.isEmpty {
                        missingSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 112)
            }
            .background(YuriTheme.background)
            .refreshable {
                env.reloadFromDisk()
                if !env.books.isEmpty {
                    await env.checkLatestVolumesForLibrary()
                }
            }

            // 勾選移入書架後的防誤觸復原提示條（浮在底部毛玻璃膠囊正上方）
            if let moved = env.lastMovedToBookshelf {
                movedToShelfToast(moved)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 86)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.lastMovedToBookshelf?.id)
        .sheet(isPresented: $showManualAddToBuy) {
            BookFormView(mode: .create(prefill: nil), destination: .toBuy)
                .environmentObject(env)
        }
        .sheet(item: $editingToBuyItem) { item in
            BookFormView(mode: .edit(item), destination: .toBuy)
                .environmentObject(env)
        }
        .fullScreenCover(isPresented: $showScanAddToBuy) {
            SingleScanView(destination: .toBuy)
                .environmentObject(env)
        }
        .sheet(item: $buyTarget) { target in
            ShopeeBuySheetView(target: target, container: env.container, lookupService: env.lookupService)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .alert("確定要移除這本待買書籍？", isPresented: Binding(
            get: { deletingToBuyItem != nil },
            set: { if !$0 { deletingToBuyItem = nil } }
        ), presenting: deletingToBuyItem) { item in
            Button("取消", role: .cancel) {
                deletingToBuyItem = nil
            }
            Button("刪除", role: .destructive) {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.deleteToBuyItem(item)
                }
                deletingToBuyItem = nil
            }
        } message: { item in
            Text("將從待買清單移除《\(item.displayTitleWithVolume)》。")
        }
    }

    // MARK: - Top Quick Add Capsules (Manual + Scan)

    private var quickAddActionBar: some View {
        HStack(spacing: 10) {
            Button {
                showManualAddToBuy = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 14, weight: .semibold))
                    Text("手動加入")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(YuriTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(YuriTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle())

            Button {
                showScanAddToBuy = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 14, weight: .semibold))
                    Text("掃描加入")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(YuriTheme.background)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(YuriTheme.accent, in: Capsule())
            }
            .buttonStyle(YuriPressButtonStyle())
        }
    }

    // MARK: - Personal To-Buy List (with Hollow Circle Check-to-Bookshelf)

    private var personalToBuySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("我的待買清單")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(YuriTheme.textPrimary)
                if !env.toBuyItems.isEmpty {
                    Text("\(env.toBuyItems.count) 本")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(YuriTheme.textSecondary)
                }
                Spacer()
                if estimatedToBuyTotal > 0 {
                    Text("預估 \(PriceSummaryCalculator.formatNTD(estimatedToBuyTotal))")
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(YuriTheme.accent)
                }
            }

            if env.toBuyItems.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bag")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(YuriTheme.textTertiary)
                    Text("待買清單還是空的")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                    Text("點上方「手動加入」或「掃描加入」紀錄想買的書，買到後點左側圓點即可一鍵勾選移入書架")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity)
                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(env.toBuyItems) { item in
                        toBuyRow(item)
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .move(edge: .top)),
                                removal: .opacity.combined(with: .scale(scale: 0.94))
                            ))
                    }
                }
            }
        }
    }

    private func toBuyRow(_ item: Book) -> some View {
        let isCompleting = completingIDs.contains(item.id)
        return HStack(alignment: .center, spacing: 10) {
            // 左側空心圓點：點擊打勾並移入「我的書架」
            Button {
                completeAndMoveToBookshelf(item)
            } label: {
                ZStack {
                    if isCompleting {
                        Circle()
                            .fill(YuriTheme.accent)
                            .frame(width: 24, height: 24)
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(YuriTheme.background)
                    } else {
                        Circle()
                            .strokeBorder(YuriTheme.accent.opacity(0.85), lineWidth: 1.8)
                            .frame(width: 24, height: 24)
                    }
                }
                .frame(width: 36, height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.88))
            .disabled(isCompleting)
            .accessibilityLabel("勾選《\(item.displayTitleWithVolume)》並移入書架")

            BookCoverView(
                title: item.title,
                volume: item.volume,
                coverPath: item.coverPath,
                coverURL: item.coverURL,
                container: env.container,
                cornerRadius: 6
            )
            .frame(width: 48, height: 72)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    Text(item.displayTitleWithVolume)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isCompleting ? YuriTheme.textSecondary : YuriTheme.textPrimary)
                        .strikethrough(isCompleting, color: YuriTheme.accent)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Menu {
                        Button {
                            completeAndMoveToBookshelf(item)
                        } label: {
                            Label("已買到，移入書架", systemImage: "checkmark.circle")
                        }
                        Button {
                            editingToBuyItem = item
                        } label: {
                            Label("編輯", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            deletingToBuyItem = item
                        } label: {
                            Label("刪除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YuriTheme.textSecondary)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("更多操作")
                }

                if !item.subtitleLine.isEmpty {
                    Text(item.subtitleLine)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if item.kind.isKnown {
                        YuriPillTag(text: item.kind.displayName)
                    }
                    if let price = item.price {
                        Text(PriceSummaryCalculator.formatNTD(price))
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(YuriTheme.accent)
                    }
                    if !item.isbn.isEmpty {
                        Text(item.isbn)
                            .font(.caption2.monospaced())
                            .foregroundStyle(YuriTheme.textTertiary)
                            .lineLimit(1)
                    }
                }

                if let notes = item.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textTertiary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isCompleting ? YuriTheme.accent : YuriTheme.border.opacity(0.65), lineWidth: isCompleting ? 1.2 : 0.75)
        )
        .opacity(isCompleting ? 0.55 : 1)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isCompleting else { return }
            buyTarget = BuySheetTarget(
                title: item.title,
                volume: item.volume.isEmpty ? nil : item.volume,
                isbn: item.isbn.isEmpty ? nil : item.isbn,
                author: item.author,
                publisher: item.publisher,
                kind: item.kind,
                price: item.price,
                priceNote: item.priceNote,
                coverPath: item.coverPath,
                coverURL: item.coverURL,
                description: item.description,
                descriptionSource: item.descriptionSource
            )
        }
    }

    private func completeAndMoveToBookshelf(_ item: Book) {
        guard !completingIDs.contains(item.id) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            completingIDs.insert(item.id)
        }

        let delayNs: UInt64 = reduceMotion ? 0 : 360_000_000
        Task {
            if delayNs > 0 {
                try? await Task.sleep(nanoseconds: delayNs)
            }
            await MainActor.run {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    _ = env.moveToBuyItemToBookshelf(item)
                    completingIDs.remove(item.id)
                }
            }
        }
    }

    private func movedToShelfToast(_ moved: Book) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(YuriTheme.success)
            Text("已將《\(moved.displayTitleWithVolume)》移入書架")
                .font(.caption.weight(.semibold))
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("復原") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.undoLastMoveToBookshelf()
                }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(YuriTheme.accent)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(YuriTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.45), radius: 12, y: 4)
    }

    // MARK: - Secondary Section: Missing Volumes from Owned Bookshelf

    private var missingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("缺集優先")
                    .font(.subheadline.weight(.bold))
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
                Text("目前書架中的系列皆無已知缺集")
                    .font(.caption)
                    .foregroundStyle(YuriTheme.textSecondary)
                    .padding(12)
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
