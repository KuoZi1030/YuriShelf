import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 5.2 批次掃描：
/// - 相機保持開啟連續掃描，防短時間重複掃描同一條碼
/// - 每掃一本自動查詢並加入待入庫清單（封面縮圖＋書名＋集數，可單筆修正或移除）
/// - 查無資料書籍明確標記，允許補填書名或移除
/// - 自動比對現有書庫與當前批次（ISBN 或 series+volume+kind），重複項預設不入庫
/// - 一鍵「全部入庫（N 本）」
struct BatchScanView: View {
    var destination: BookSaveDestination = .bookshelf

    struct PendingItem: Identifiable {
        let id = UUID()
        var isbn: String
        var isLoading: Bool
        var lookupResult: BookLookupResult?
        var title: String
        var series: String
        var volume: String
        var author: String
        var publisher: String
        var edition: String?
        var kind: BookKind
        var price: Int?
        var priceNote: String?
        var coverURL: String?
        var description: String?
        var descriptionSource: String?
        var duplicateReason: String?

        var isNotFound: Bool {
            !isLoading && (lookupResult?.found == false) && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        var isEligibleForImport: Bool {
            !isLoading && duplicateReason == nil && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        func toBook() -> Book {
            Book(
                title: title,
                series: series.isEmpty ? title : series,
                volume: volume,
                author: author,
                publisher: publisher,
                edition: edition,
                isbn: isbn,
                kind: kind,
                coverPath: nil,
                coverURL: coverURL,
                description: description,
                descriptionSource: descriptionSource,
                price: price,
                priceNote: priceNote
            )
        }
    }

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var cameraAvailability: BarcodeCameraView.CameraAvailability = .ready
    @State private var pendingItems: [PendingItem] = []
    @State private var recentScanTimestamps: [String: Date] = [:]
    @State private var lastScannedBanner: String?
    @State private var manualISBN = ""
    @State private var editingItemID: UUID?
    @State private var isImporting = false

    private var importableCount: Int {
        pendingItems.filter(\.isEligibleForImport).count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 上半部：持續開啟的連續掃描畫面
                ZStack {
                    if cameraAvailability == .ready {
                        BarcodeCameraView(
                            isScanningActive: true,
                            onISBNDetected: { isbn in
                                enqueueScannedISBN(isbn)
                            },
                            onAvailabilityChanged: { state in
                                cameraAvailability = state
                            }
                        )
                        ScannerSpotlightOverlay(
                            cutoutSize: CGSize(width: 248, height: 116),
                            cornerRadius: 12,
                            isSuccess: lastScannedBanner != nil
                        )
                        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: lastScannedBanner != nil)
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "camera.fill")
                                .foregroundStyle(YuriTheme.textTertiary)
                            Text("無相機環境：請改用下方手動輸入連續加入")
                                .font(.caption)
                                .foregroundStyle(YuriTheme.textSecondary)
                        }
                    }

                    if let banner = lastScannedBanner {
                        VStack {
                            Text("已掃到 \(banner)")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(YuriTheme.onAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(YuriTheme.success, in: Capsule())
                                .padding(.top, 10)
                            Spacer()
                        }
                    }
                }
                .frame(height: 205)
                .clipped()

                // 手動快速加入 ISBN 列
                HStack(spacing: 8) {
                    TextField("輸入 ISBN 加入批次清單", text: $manualISBN)
                        .keyboardType(.numberPad)
                        .font(.caption.monospaced())
                        .foregroundStyle(YuriTheme.textPrimary)
                        .padding(9)
                        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Button("加入") {
                        let digits = ISBNUtility.digitsOnly(manualISBN)
                        guard !digits.isEmpty else { return }
                        manualISBN = ""
                        enqueueScannedISBN(digits)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(YuriTheme.accent, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                // 下半部：待入庫清單
                if pendingItems.isEmpty {
                    VStack(spacing: 8) {
                        Spacer()
                        Text("連續對準條碼即可自動加入待入庫清單")
                            .font(.caption)
                            .foregroundStyle(YuriTheme.textSecondary)
                        Spacer()
                    }
                } else {
                    List {
                        ForEach($pendingItems) { $item in
                            batchRow(item: $item)
                                .listRowBackground(YuriTheme.background)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }

                // 底部一鍵全部入庫
                VStack(spacing: 0) {
                    Rectangle().fill(YuriTheme.border.opacity(0.6)).frame(height: 0.5)
                    Button {
                        Task { await importAll() }
                    } label: {
                        let ctaText = destination == .toBuy
                            ? (isImporting ? "加入中…" : "全部加入待買（\(importableCount) 本）")
                            : (isImporting ? "入庫中…" : "全部入庫（\(importableCount) 本）")
                        Text(ctaText)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(importableCount > 0 ? YuriTheme.onAccent : YuriTheme.textTertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                importableCount > 0 ? YuriTheme.accent : YuriTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .disabled(importableCount == 0 || isImporting)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(YuriTheme.background)
            }
            .background(YuriTheme.background)
            .navigationTitle(destination == .toBuy ? "批次掃描加入待買" : "批次掃描")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(YuriTheme.textPrimary)
                }
            }
        }
        .preferredColorScheme(env.appearanceMode.colorScheme)
        .tint(YuriTheme.accent)
    }

    private func batchRow(item: Binding<PendingItem>) -> some View {
        let current = item.wrappedValue
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                BookCoverView(
                    title: current.title.isEmpty ? current.isbn : current.title,
                    volume: current.volume,
                    coverPath: nil,
                    coverURL: current.coverURL,
                    container: env.container,
                    cornerRadius: 6
                )
                .frame(width: 40, height: 60)

                VStack(alignment: .leading, spacing: 4) {
                    if current.isLoading {
                        HStack(spacing: 6) {
                            ProgressView().scaleEffect(0.8).tint(YuriTheme.accent)
                            Text("查詢 \(current.isbn)…")
                                .font(.caption.monospaced())
                                .foregroundStyle(YuriTheme.textSecondary)
                        }
                    } else {
                        Text(current.title.isEmpty ? "查無書目資料" : "\(current.title) \(current.volume)".trimmingCharacters(in: .whitespaces))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(current.title.isEmpty ? YuriTheme.warning : YuriTheme.textPrimary)
                            .lineLimit(1)

                        Text(current.isbn)
                            .font(.caption2.monospaced())
                            .foregroundStyle(YuriTheme.textTertiary)

                        HStack(spacing: 6) {
                            if let dup = current.duplicateReason {
                                YuriPillTag(text: "已重複（\(dup)）", color: YuriTheme.warning, background: YuriTheme.warning.opacity(0.16))
                            } else if current.isNotFound {
                                YuriPillTag(text: "查無資料・點右側補填", color: YuriTheme.warning, background: YuriTheme.warning.opacity(0.16))
                            } else if current.kind.isKnown {
                                YuriPillTag(text: current.kind.displayName)
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                Button {
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        editingItemID = (editingItemID == current.id) ? nil : current.id
                    }
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(YuriTheme.surfaceElevated, in: Circle())
                }

                Button {
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        pendingItems.removeAll { $0.id == current.id }
                        recomputeBatchDuplicates()
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.danger)
                        .frame(width: 30, height: 30)
                        .background(YuriTheme.danger.opacity(0.14), in: Circle())
                }
            }

            if editingItemID == current.id {
                VStack(spacing: 8) {
                    TextField("書名（必填）", text: item.title)
                        .font(.caption)
                        .padding(8)
                        .background(YuriTheme.background, in: RoundedRectangle(cornerRadius: 8))
                    HStack(spacing: 8) {
                        TextField("集數", text: item.volume)
                            .font(.caption)
                            .padding(8)
                            .background(YuriTheme.background, in: RoundedRectangle(cornerRadius: 8))
                        TextField("作者", text: item.author)
                            .font(.caption)
                            .padding(8)
                            .background(YuriTheme.background, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .onChange(of: item.wrappedValue.title) { _, _ in
                    item.wrappedValue.series = item.wrappedValue.title
                    recomputeBatchDuplicates()
                }
                .onChange(of: item.wrappedValue.volume) { _, _ in
                    recomputeBatchDuplicates()
                }
            }
        }
        .padding(10)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
    }

    private func enqueueScannedISBN(_ rawISBN: String) {
        let isbn = ISBNUtility.digitsOnly(rawISBN)
        guard !isbn.isEmpty else { return }

        // 防 2.5 秒內重複掃到同一條碼
        let now = Date()
        if let last = recentScanTimestamps[isbn], now.timeIntervalSince(last) < 2.5 {
            return
        }
        recentScanTimestamps[isbn] = now

        YuriHaptics.scanSuccess()
        lastScannedBanner = isbn
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if lastScannedBanner == isbn { lastScannedBanner = nil }
        }

        let placeholder = PendingItem(
            isbn: isbn,
            isLoading: true,
            lookupResult: nil,
            title: "",
            series: "",
            volume: "",
            author: "",
            publisher: "",
            edition: nil,
            kind: .unknown,
            price: nil,
            priceNote: nil,
            coverURL: nil,
            description: nil,
            descriptionSource: nil,
            duplicateReason: nil
        )
        let itemID = placeholder.id
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            pendingItems.insert(placeholder, at: 0)
        }

        Task {
            let result = await env.lookupService.lookupIsbn(isbn)
            if let idx = pendingItems.firstIndex(where: { $0.id == itemID }) {
                pendingItems[idx].isLoading = false
                pendingItems[idx].lookupResult = result
                if result.found {
                    pendingItems[idx].title = result.title
                    pendingItems[idx].series = result.series
                    pendingItems[idx].volume = result.volume
                    pendingItems[idx].author = result.author
                    pendingItems[idx].publisher = result.publisher
                    pendingItems[idx].edition = result.edition
                    pendingItems[idx].kind = result.kind
                    pendingItems[idx].price = result.price
                    pendingItems[idx].priceNote = result.priceNote
                    pendingItems[idx].coverURL = result.coverURL
                    pendingItems[idx].description = result.description
                    pendingItems[idx].descriptionSource = result.descriptionSource
                }
                recomputeBatchDuplicates()
            }
        }
    }

    /// 同時比對現有書庫（若為待買模式亦比對待買清單）與當前批次（依 ISBN 或 series + volume + kind，小說漫畫分離）。
    private func recomputeBatchDuplicates() {
        var accumulated = destination == .toBuy ? (env.books + env.toBuyItems) : env.books
        // 從較早掃入的項目（陣列尾端）開始累積，較後重複掃到的會被標記重複
        for idx in pendingItems.indices.reversed() {
            let item = pendingItems[idx]
            guard !item.isLoading else { continue }
            if let match = DuplicateDetector.findDuplicate(
                isbn: item.isbn,
                series: item.series.isEmpty ? item.title : item.series,
                volume: item.volume,
                kind: item.kind,
                in: accumulated
            ) {
                pendingItems[idx].duplicateReason = match.reason.rawValue
            } else {
                pendingItems[idx].duplicateReason = nil
                if !item.title.isEmpty {
                    accumulated.append(item.toBook())
                }
            }
        }
    }

    private func importAll() async {
        let booksToImport = pendingItems.filter(\.isEligibleForImport).map { $0.toBook() }
        guard !booksToImport.isEmpty else { return }
        isImporting = true
        if destination == .toBuy {
            await env.addToBuyItemsBatch(booksToImport)
        } else {
            await env.addBooksBatch(booksToImport)
        }
        isImporting = false
        dismiss()
    }
}
