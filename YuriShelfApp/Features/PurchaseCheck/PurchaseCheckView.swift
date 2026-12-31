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

    var body: some View {
        Group {
            if isEmbeddedTab {
                mainContent
            } else {
                NavigationStack {
                    mainContent
                        .navigationTitle("購買檢查")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("關閉") { dismiss() }
                                    .foregroundStyle(YuriTheme.textPrimary)
                            }
                        }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var mainContent: some View {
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
                            Text(mode.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? YuriTheme.background : YuriTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(selected ? YuriTheme.accent : YuriTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }

                    Button {
                        showPhotoPicker = true
                    } label: {
                        Label("拍照", systemImage: "camera")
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
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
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
                                Text("目前無法啟用相機，請改用文字搜尋或拍照掃描")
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
                TextField("輸入書名或 13 碼 ISBN 檢查", text: $query)
                    .font(.subheadline)
                    .foregroundStyle(YuriTheme.textPrimary)
                    .focused($isQueryFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await runCheck(rawQuery: query) }
                    }
                    .padding(10)
                    .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button("檢查") {
                    isQueryFocused = false
                    Task { await runCheck(rawQuery: query) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(YuriTheme.background)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
            }
            .padding(.horizontal, 16)
            .padding(.top, (isEmbeddedTab && inputMode != .scan) ? 6 : 0)
            .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if isLoading {
                            HStack {
                                Spacer()
                                ProgressView().tint(YuriTheme.accent)
                                Text("查詢書庫與台灣書目中…")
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
                                Text("買書前先查一下，不怕重複買")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(YuriTheme.textPrimary)
                                Text("輸入書名或 ISBN 查詢，或點右下角「＋」切換即時掃描、拍照掃描")
                                    .font(.caption)
                                    .foregroundStyle(YuriTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .lineSpacing(4)
                            }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 32)
                            .frame(maxWidth: .infinity)
                            .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.65), lineWidth: 0.75))
                            .padding(.top, 8)
                        }

                        // 台灣書目擴大搜尋列表（附封面、定價、ISBN、來源，已有標「已有」，依集數由小到大）
                        if !catalogResults.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("台灣書目搜尋結果（\(catalogResults.count)）")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(YuriTheme.textSecondary)

                                ForEach(catalogResults) { item in
                                    catalogRow(item)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, isEmbeddedTab ? 104 : 24)
                    .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: inspectedItem?.id)
                }
            }
            .background(YuriTheme.background)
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
                            noticeMessage = "照片中未偵測到有效 ISBN，請重試或輸入書名。"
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
                Text(isOwned ? "已經有了" : "還沒有這本")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isOwned ? YuriTheme.success : YuriTheme.accent)
                Spacer()
                if item.kind.isKnown {
                    YuriPillTag(text: item.kind.displayName)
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
                        Text("同系列目前無中間缺集")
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
                        Text("已在待買清單中")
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
                        Label("加入待買清單", systemImage: "bag.badge.plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(YuriTheme.background)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isOwned ? YuriTheme.success.opacity(0.5) : YuriTheme.accentBorder, lineWidth: 1)
        )
    }

    private func catalogRow(_ item: BookLookupResult) -> some View {
        let ownedMatch = DuplicateDetector.findDuplicate(
            isbn: item.isbn, series: item.series, volume: item.volume, kind: item.kind, in: env.books
        )?.matchedBook
        let isOwned = ownedMatch != nil || item.isAlreadyOwned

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
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            inspectedItem = item
            matchedOwnedBook = ownedMatch
        }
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
                noticeMessage = "線上查無此 ISBN 書目，書庫中也沒有這本。"
            }
        } else {
            // 書名搜尋：先檢查本機書庫，再擴大串接墊腳石／金石堂台灣書目
            let results = await env.lookupService.searchCatalog(query: trimmed, ownedBooks: env.books)
            catalogResults = results
            if let first = results.first {
                inspectedItem = first
                matchedOwnedBook = DuplicateDetector.findDuplicate(
                    isbn: first.isbn, series: first.series, volume: first.volume, kind: first.kind, in: env.books
                )?.matchedBook
            } else {
                // 若線上無結果，至少檢查本機書庫關鍵字命中
                let localHits = env.books.filter {
                    $0.title.localizedCaseInsensitiveContains(trimmed) || $0.series.localizedCaseInsensitiveContains(trimmed)
                }
                if let local = localHits.first {
                    matchedOwnedBook = local
                    inspectedItem = BookLookupResult(
                        isbn: local.isbn,
                        found: true,
                        title: local.title,
                        series: local.series,
                        volume: local.volume,
                        author: local.author,
                        publisher: local.publisher,
                        edition: local.edition,
                        kind: local.kind,
                        coverURL: local.coverURL,
                        price: local.price,
                        source: "本機書庫",
                        isAlreadyOwned: true
                    )
                } else {
                    noticeMessage = "查無相關台灣書目，書庫中亦無相符書籍。"
                }
            }
        }
    }
}
