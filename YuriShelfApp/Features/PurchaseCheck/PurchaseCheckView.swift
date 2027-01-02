import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 5.3 購買檢查（僅置於書架分頁頂部）：
/// - 支援即時掃描、拍照掃描、文字搜尋（書名或 ISBN）。
/// - 明確顯示「已經有了」或「還沒有這本」，並列出同系列已擁有與缺少集數（小說／漫畫分開判斷）。
/// - 檢查過程不自動入庫；未擁有時提供「加入書庫」按鈕。
/// - 擴大書目搜尋串接墊腳石／金石堂（附封面、定價、ISBN、來源），已有項標記「已有」，依集數由小到大排序。
enum PurchaseCheckQuickAction: Equatable {
    case liveScan
    case photoScan
    case manualSearch
}

struct PurchaseCheckView: View {
    var isEmbeddedTab: Bool = false
    var quickActionToken: UUID = UUID()
    var quickAction: PurchaseCheckQuickAction? = nil

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isQueryFocused: Bool

    enum InputMode: String, CaseIterable {
        case search = "搜尋"
        case scan = "即時掃描"
    }

    @State private var inputMode: InputMode = .search
    @State private var query = ""
    @State private var isLoading = false
    @State private var catalogResults: [BookLookupResult] = []
    @State private var inspectedItem: BookLookupResult?
    @State private var matchedOwnedBook: Book?
    @State private var showPhotoPicker = false
    @State private var cameraAvailability: BarcodeCameraView.CameraAvailability = .ready
    @State private var addFormPrefill: BookLookupResult?
    @State private var noticeMessage: String?
    @State private var activeSwipeRowID: String?
    @State private var quickAddedBook: Book?
    @State private var quickAddedToastToken: UUID?

    var body: some View {
        Group {
            if isEmbeddedTab {
                mainContent
            } else {
                NavigationStack {
                    mainContent
                        .navigationTitle(L("購買檢查"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button(L("關閉")) { dismiss() }
                                    .foregroundStyle(YuriTheme.textPrimary)
                            }
                        }
                }
            }
        }
        .yuriAppearance(env)
    }

    private var mainContent: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
            // 嵌入底部膠囊分頁時改由右下角「＋」小彈窗切換檢查方式；獨立 sheet 模式才顯示頂部切換列
            if !isEmbeddedTab {
                HStack(spacing: 8) {
                    ForEach(InputMode.allCases, id: \.self) { mode in
                        let selected = inputMode == mode
                        Button {
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                inputMode = mode
                            }
                        } label: {
                            Text(L(mode.rawValue))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(selected ? YuriTheme.accent : YuriTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }

                    Button {
                        showPhotoPicker = true
                    } label: {
                        Label(L("拍照"), systemImage: "camera")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YuriTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(YuriTheme.accentSoft, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
            }

            if inputMode == .scan {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        if cameraAvailability == .ready {
                            BarcodeCameraView(
                                isScanningActive: !isLoading,
                                onISBNDetected: { isbn in
                                    YuriHaptics.scanSuccess()
                                    query = isbn
                                    inputMode = .search
                                    Task { await runCheck(rawQuery: isbn) }
                                },
                                onAvailabilityChanged: { state in
                                    cameraAvailability = state
                                }
                            )
                            ScannerSpotlightOverlay(
                                cutoutSize: CGSize(width: 260, height: 126),
                                cornerRadius: 14,
                                isSuccess: false
                            )
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "camera.fill").foregroundStyle(YuriTheme.textTertiary)
                                Text(L("目前無法啟用相機，請改用文字搜尋或拍照掃描"))
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textSecondary)
                            }
                        }
                    }

                    if isEmbeddedTab {
                        Button {
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                inputMode = .search
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .frame(width: 28, height: 28)
                                .background(Color.black.opacity(0.6), in: Circle())
                        }
                        .padding(10)
                        .accessibilityLabel("關閉即時掃描")
                    }
                }
                .frame(height: 210)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, isEmbeddedTab ? 6 : 0)
                .padding(.bottom, 10)
            }

            // 書名或 ISBN 搜尋欄
            HStack(spacing: 8) {
                TextField(L("輸入書名或 13 碼 ISBN 檢查"), text: $query)
                    .font(.subheadline)
                    .foregroundStyle(YuriTheme.textPrimary)
                    .focused($isQueryFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await runCheck(rawQuery: query) }
                    }
                    .padding(10)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button(L("檢查")) {
                    isQueryFocused = false
                    Task { await runCheck(rawQuery: query) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(YuriTheme.onAccent)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
            }
            .padding(.horizontal, 16)
            .padding(.top, (isEmbeddedTab && inputMode != .scan) ? 6 : 0)
            .padding(.bottom, env.recentPurchaseQueries.isEmpty ? 10 : 6)

            // B5：最近搜尋紀錄膠囊（點一下即查，支援單筆移除與一鍵清除）
            if !env.recentPurchaseQueries.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(env.recentPurchaseQueries, id: \.self) { recent in
                            HStack(spacing: 5) {
                                Button {
                                    YuriHaptics.impact(.light)
                                    query = recent
                                    isQueryFocused = false
                                    Task { await runCheck(rawQuery: recent) }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.system(size: 10))
                                            .foregroundStyle(YuriTheme.textTertiary)
                                        Text(recent)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(YuriTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)

                                Button {
                                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                        env.removePurchaseQuery(recent)
                                    }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(YuriTheme.textTertiary)
                                        .padding(2)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("移除搜尋紀錄 \(recent)")
                            }
                            .padding(.leading, 9)
                            .padding(.trailing, 7)
                            .padding(.vertical, 5)
                            .background(YuriTheme.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(YuriTheme.border.opacity(0.65), lineWidth: 0.75))
                        }

                        if env.recentPurchaseQueries.count >= 2 {
                            Button(L("清除")) {
                                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                    env.clearPurchaseQueries()
                                }
                            }
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(YuriTheme.textTertiary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        YuriScrollDockProbe(
                            coordinateSpaceName: "purchaseCheckScrollSpace",
                            isDisabled: !isEmbeddedTab
                        ) {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
                                env.collapseDockIfAllowed()
                            }
                        }
                        if isLoading {
                            HStack {
                                Spacer()
                                ProgressView().tint(YuriTheme.accent)
                                Text(L("查詢書庫與台灣書目中…"))
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textSecondary)
                                Spacer()
                            }
                            .padding(.vertical, 24)
                        }

                        if let noticeMessage {
                            Text(noticeMessage)
                                .font(.caption)
                                .foregroundStyle(YuriTheme.warning)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                        }

                        // 單本精準判定卡片
                        if let inspectedItem {
                            verdictCard(for: inspectedItem, ownedBook: matchedOwnedBook)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        } else if !isLoading && catalogResults.isEmpty && noticeMessage == nil && inputMode != .scan {
                            VStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(YuriTheme.accentSoft)
                                        .frame(width: 58, height: 58)
                                    Image(systemName: "checkmark.shield")
                                        .font(.system(size: 26, weight: .light))
                                        .foregroundStyle(YuriTheme.accent)
                                }
                                Text(L("買書前先查一下，不怕重複買"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(YuriTheme.textPrimary)
                                Text(L("輸入書名或 ISBN 查詢，或點右下角「＋」切換即時掃描、拍照掃描"))
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .lineSpacing(4)
                            }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 32)
                            .frame(maxWidth: .infinity)
                            .yuriCard(cornerRadius: 16)
                            .padding(.top, 8)
                        }

                        // 台灣書目擴大搜尋列表（附封面、定價、ISBN、來源；右滑快速加入待買清單）
                        if !catalogResults.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(Lf("台灣書目搜尋結果（%d）", catalogResults.count))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(YuriTheme.textSecondary)
                                    Spacer()
                                    Text(L("右滑快速加入待買"))
                                        .font(.caption2)
                                        .foregroundStyle(YuriTheme.textTertiary)
                                }

                                ForEach(catalogResults) { item in
                                    swipeableCatalogRow(item)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, isEmbeddedTab ? 104 : 24)
                    .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: inspectedItem?.id)
                }
                .coordinateSpace(name: "purchaseCheckScrollSpace")
            }
            .background(YuriTheme.background)

            // 右滑快速加入待買後的輕提示條（附復原按鈕）
            if let added = quickAddedBook {
                quickAddedToast(added)
                    .padding(.horizontal, 16)
                    .padding(.bottom, isEmbeddedTab ? 86 : 16)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: quickAddedBook?.id)
            .sheet(isPresented: $showPhotoPicker) {
                NativeCameraPhotoPicker { img in
                    Task {
                        isLoading = true
                        let found = await PhotoISBNRecognizer.recognizeISBN(from: img)
                        isLoading = false
                        if let found {
                            query = found
                            await runCheck(rawQuery: found)
                        } else {
                            noticeMessage = L("照片中未偵測到有效 ISBN，請重試或輸入書名。")
                        }
                    }
                }
            }
            .sheet(item: $addFormPrefill) { prefill in
                BookFormView(mode: .create(prefill: prefill), destination: .toBuy)
                    .environmentObject(env)
            }
            .onChange(of: quickActionToken) { _, _ in
                guard let action = quickAction else { return }
                switch action {
                case .liveScan:
                    isQueryFocused = false
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        inputMode = .scan
                    }
                case .photoScan:
                    isQueryFocused = false
                    inputMode = .search
                    showPhotoPicker = true
                case .manualSearch:
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        inputMode = .search
                    }
                    isQueryFocused = true
                }
            }
    }

    // MARK: - Verdict Card (已經有了 / 還沒有這本 + 同系列已擁有與缺集)

    private func verdictCard(for item: BookLookupResult, ownedBook: Book?) -> some View {
        let liveOwnedBook = ownedBook ?? DuplicateDetector.findDuplicate(
            isbn: item.isbn,
            series: item.series,
            volume: item.volume,
            kind: item.kind,
            in: env.books
        )?.matchedBook
        let isOwned = (liveOwnedBook != nil) || item.isAlreadyOwned
        let seriesBooks = matchingSeriesBooks(series: item.series, kind: item.kind)
        let ownedVolumes = Set(seriesBooks.compactMap(\.numericVolume)).sorted()
        let latestKnown = env.seriesLatest.first(where: {
            DuplicateDetector.normalizeForMatch($0.seriesKey.series) == DuplicateDetector.normalizeForMatch(item.seriesKey.series)
                && (!item.kind.isKnown || $0.kind == item.kind)
        })?.latestVolume
        let upper = max(ownedVolumes.max() ?? 0, latestKnown ?? 0)
        let missingVolumes = upper > 1 ? (1...upper).filter { !ownedVolumes.contains($0) } : []

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: isOwned ? "checkmark.seal.fill" : "sparkles")
                    .font(.headline)
                    .foregroundStyle(isOwned ? YuriTheme.success : YuriTheme.accent)
                Text(isOwned ? L("已經有了") : L("還沒有這本"))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isOwned ? YuriTheme.success : YuriTheme.accent)
                Spacer()
                if item.kind.isKnown {
                    YuriPillTag(text: item.kind.localizedDisplayName)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                BookCoverView(
                    title: liveOwnedBook?.title ?? item.title,
                    volume: liveOwnedBook?.volume ?? item.volume,
                    coverPath: liveOwnedBook?.coverPath,
                    coverURL: liveOwnedBook?.coverURL ?? item.coverURL,
                    container: env.container,
                    cornerRadius: 8
                )
                .frame(width: 64, height: 96)

                VStack(alignment: .leading, spacing: 4) {
                    Text(liveOwnedBook?.displayTitleWithVolume ?? item.displayTitleWithVolume)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(YuriTheme.textPrimary)

                    let subtitle = [
                        liveOwnedBook?.author ?? item.author,
                        liveOwnedBook?.publisher ?? item.publisher,
                        liveOwnedBook?.edition ?? item.edition ?? ""
                    ].filter { !$0.isEmpty }.joined(separator: "・")

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(YuriTheme.textSecondary)
                    }

                    if !item.isbn.isEmpty {
                        Text(item.isbn)
                            .font(.caption2.monospaced())
                            .foregroundStyle(YuriTheme.textTertiary)
                    }

                    if let price = liveOwnedBook?.price ?? item.price {
                        Text(PriceSummaryCalculator.formatNTD(price))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(YuriTheme.textPrimary)
                    }
                }
                Spacer(minLength: 0)
            }

            // 同系列已擁有集數與缺少集數（小說／漫畫分開判斷）
            if !ownedVolumes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    let kindNote = item.kind.isKnown ? "（\(item.kind.displayName)）" : ""
                    Text("同系列\(kindNote)已擁有：第 \(ownedVolumes.map(String.init).joined(separator: "、")) 集")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)

                    if !missingVolumes.isEmpty {
                        let ranges = MissingVolumeCalculator.compressRanges(missingVolumes).map(\.label).joined(separator: "、")
                        Text("同系列缺少：\(ranges)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YuriTheme.accent)
                    } else {
                        Text(L("同系列目前無中間缺集"))
                            .font(.caption)
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(YuriTheme.background, in: RoundedRectangle(cornerRadius: 8))
            }

            // 檢查過程不自動入庫；未擁有時提供「加入待買清單」按鈕（若已在待買清單則提示）
            if !isOwned {
                let alreadyInToBuy = DuplicateDetector.findDuplicate(
                    isbn: item.isbn,
                    series: item.series,
                    volume: item.volume,
                    kind: item.kind,
                    in: env.toBuyItems
                ) != nil

                if alreadyInToBuy {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(YuriTheme.accent)
                        Text(L("已在待買清單中"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(YuriTheme.accent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(YuriTheme.accentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Button {
                        addFormPrefill = item
                    } label: {
                        Label(L("加入待買清單"), systemImage: "bag.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(YuriTheme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .yuriCard(
            cornerRadius: 15,
            highlighted: true,
            highlightColor: isOwned ? YuriTheme.success.opacity(0.55) : YuriTheme.accentBorder
        )
    }

    private func swipeableCatalogRow(_ item: BookLookupResult) -> some View {
        let ownedMatch = DuplicateDetector.findDuplicate(
            isbn: item.isbn, series: item.series, volume: item.volume, kind: item.kind, in: env.books
        )?.matchedBook
        let isOwned = ownedMatch != nil || item.isAlreadyOwned
        let isInToBuy = DuplicateDetector.findDuplicate(
            isbn: item.isbn, series: item.series, volume: item.volume, kind: item.kind, in: env.toBuyItems
        ) != nil
        let canQuickAdd = !isOwned && !isInToBuy

        return YuriSwipeRow(
            rowID: item.id,
            activeRowID: $activeSwipeRowID,
            isDisabled: !canQuickAdd,
            reduceMotion: reduceMotion,
            leadingAction: canQuickAdd
                ? YuriSwipeAction(
                    title: L("加入待買"),
                    systemImage: "bag.badge.plus",
                    tint: YuriTheme.accent,
                    foreground: YuriTheme.background
                ) {
                    quickAddToBuy(item)
                }
                : nil,
            trailingActions: []
        ) {
            catalogRow(item, ownedMatch: ownedMatch, isOwned: isOwned, isInToBuy: isInToBuy)
        }
    }

    private func catalogRow(_ item: BookLookupResult, ownedMatch: Book?, isOwned: Bool, isInToBuy: Bool) -> some View {
        let isCurrentInspected = (inspectedItem?.id == item.id)
        return HStack(spacing: 10) {
            BookCoverView(
                title: item.title,
                volume: item.volume,
                coverPath: ownedMatch?.coverPath,
                coverURL: item.coverURL,
                container: env.container,
                cornerRadius: 6
            )
            .frame(width: 46, height: 69)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.displayTitleWithVolume)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if isOwned {
                        YuriPillTag(text: L("已有"), color: YuriTheme.success, background: YuriTheme.success.opacity(0.16))
                    } else if isInToBuy {
                        YuriPillTag(text: L("待買中"), color: YuriTheme.accent, background: YuriTheme.accentSoft)
                    }
                }

                let meta = [item.author, item.publisher, item.source].filter { !$0.isEmpty }.joined(separator: "・")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if !item.isbn.isEmpty {
                        Text(item.isbn)
                            .font(.caption2.monospaced())
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                    if let price = item.price {
                        let label = item.priceNote != nil
                            ? "\(PriceSummaryCalculator.formatNTD(price))（\(item.priceNote!)）"
                            : PriceSummaryCalculator.formatNTD(price)
                        Text(label)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(YuriTheme.textSecondary)
                    }
                }
            }
        }
        .padding(10)
        .yuriCard(
            cornerRadius: 12,
            highlighted: isCurrentInspected,
            highlightColor: YuriTheme.accentBorder
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if activeSwipeRowID != nil {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    activeSwipeRowID = nil
                }
                return
            }
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                inspectedItem = item
                matchedOwnedBook = ownedMatch
            }
        }
    }

    private func quickAddToBuy(_ item: BookLookupResult) {
        let alreadyOwned = DuplicateDetector.findDuplicate(
            isbn: item.isbn, series: item.series, volume: item.volume, kind: item.kind, in: env.books
        ) != nil
        let alreadyInToBuy = DuplicateDetector.findDuplicate(
            isbn: item.isbn, series: item.series, volume: item.volume, kind: item.kind, in: env.toBuyItems
        ) != nil
        guard !alreadyOwned && !alreadyInToBuy else { return }

        YuriHaptics.notify(.success)
        let bookToAdd = item.toBook()
        Task {
            let saved = await env.addToBuyItem(bookToAdd)
            await MainActor.run {
                let token = UUID()
                quickAddedToastToken = token
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    quickAddedBook = saved
                }
                Task {
                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                    if quickAddedToastToken == token {
                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                            quickAddedBook = nil
                        }
                    }
                }
            }
        }
    }

    private func quickAddedToast(_ book: Book) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "bag.fill.badge.plus")
                .font(.subheadline)
                .foregroundStyle(YuriTheme.accent)
            Text(Lf("已加入待買：《%@》", book.displayTitleWithVolume))
                .font(.caption.weight(.medium))
                .foregroundStyle(YuriTheme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Button(L("復原")) {
                YuriHaptics.impact(.light)
                quickAddedToastToken = nil
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    env.deleteToBuyItem(book)
                    quickAddedBook = nil
                }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(YuriTheme.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(YuriTheme.surfaceElevated, in: Capsule())
        .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.9))
        .shadow(color: .black.opacity(0.42), radius: 12, y: 5)
    }

    private func matchingSeriesBooks(series: String, kind: BookKind) -> [Book] {
        let norm = DuplicateDetector.normalizeForMatch(TitleNormalizer.canonicalSeriesForGrouping(series))
        guard !norm.isEmpty else { return [] }
        return env.books.filter { book in
            let sameSeries = DuplicateDetector.normalizeForMatch(book.seriesKey.series) == norm
            if !sameSeries { return false }
            if kind.isKnown && book.kind.isKnown {
                return book.kind == kind
            }
            return true
        }
    }

    private func runCheck(rawQuery: String) async {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isLoading = true
        noticeMessage = nil
        inspectedItem = nil
        matchedOwnedBook = nil
        catalogResults = []
        defer { isLoading = false }

        let digits = ISBNUtility.digitsOnly(trimmed)
        if ISBNUtility.isValidISBN13(digits) {
            let localOwned = env.books.first { $0.isbn == digits }
            let remote = await env.lookupService.lookupIsbn(digits)
            if let localOwned {
                matchedOwnedBook = localOwned
                var item = remote.found ? remote : BookLookupResult(
                    isbn: localOwned.isbn,
                    found: true,
                    title: localOwned.title,
                    series: localOwned.series,
                    volume: localOwned.volume,
                    author: localOwned.author,
                    publisher: localOwned.publisher,
                    edition: localOwned.edition,
                    kind: localOwned.kind,
                    coverURL: localOwned.coverURL,
                    price: localOwned.price,
                    source: "本機書庫"
                )
                item.isAlreadyOwned = true
                inspectedItem = item
            } else if remote.found {
                let dup = DuplicateDetector.findDuplicate(
                    isbn: remote.isbn, series: remote.series, volume: remote.volume, kind: remote.kind, in: env.books
                )?.matchedBook
                matchedOwnedBook = dup
                var item = remote
                item.isAlreadyOwned = (dup != nil)
                inspectedItem = item
            } else {
                inspectedItem = BookLookupResult.notFound(isbn: digits)
                noticeMessage = L("線上查無此 ISBN 書目，書庫中也沒有這本。")
            }
        } else {
            // 書名搜尋：記錄最近搜尋（B5），並以 PurchaseCheckMatcher 精準比對集數與相關度
            env.recordPurchaseQuery(trimmed)
            let results = await env.lookupService.searchCatalog(query: trimmed, ownedBooks: env.books)
            let selection = PurchaseCheckMatcher.selectBestMatch(
                for: trimmed,
                from: results,
                ownedBooks: env.books
            )
            catalogResults = selection.orderedCatalogResults
            inspectedItem = selection.inspectedItem
            matchedOwnedBook = selection.matchedOwnedBook
            if selection.inspectedItem == nil && selection.orderedCatalogResults.isEmpty {
                noticeMessage = L("查無相關台灣書目，書庫中亦無相符書籍。")
            }
        }
    }
}
