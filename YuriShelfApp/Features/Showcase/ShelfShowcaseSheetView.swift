import Photos
import SwiftUI
import UIKit
import YuriShelfCore

/// #12：「曬書架」質感收藏圖產生器（一鍵輸出高解析 PNG 分享圖，支援存進相簿或分享至 Threads / IG）。
struct ShelfShowcaseSheetView: View {
    enum Scope: Hashable {
        case all
        case mangaOnly
        case novelOnly
        case series(String)

        var label: String {
            switch self {
            case .all: return "全部書架"
            case .mangaOnly: return "僅漫畫"
            case .novelOnly: return "僅小說"
            case .series(let name): return name
            }
        }
    }

    enum PosterTheme: String, CaseIterable, Identifiable {
        case warmDark = "深暖炭黑"
        case roseTwilight = "玫瑰暮光"
        case creamStudio = "奶白書房"

        var id: String { rawValue }

        var backgroundTop: Color {
            switch self {
            case .warmDark: return Color(hex: 0x161312)
            case .roseTwilight: return Color(hex: 0x22171B)
            case .creamStudio: return Color(hex: 0xF5EFE6)
            }
        }

        var backgroundBottom: Color {
            switch self {
            case .warmDark: return Color(hex: 0x110F0E)
            case .roseTwilight: return Color(hex: 0x141114)
            case .creamStudio: return Color(hex: 0xECE3D7)
            }
        }

        var cardSurface: Color {
            switch self {
            case .warmDark: return Color(hex: 0x211D1B)
            case .roseTwilight: return Color(hex: 0x2A1D22)
            case .creamStudio: return Color(hex: 0xFFFFFF).opacity(0.78)
            }
        }

        var primaryText: Color {
            switch self {
            case .creamStudio: return Color(hex: 0x261F1C)
            default: return Color(hex: 0xF5F0E8)
            }
        }

        var secondaryText: Color {
            switch self {
            case .creamStudio: return Color(hex: 0x7A6D65)
            default: return Color(hex: 0xABA199)
            }
        }

        var accent: Color {
            switch self {
            case .creamStudio: return Color(hex: 0xB86F82)
            default: return Color(hex: 0xC98C9B)
            }
        }

        var border: Color {
            switch self {
            case .creamStudio: return Color(hex: 0xD8CCC0)
            default: return Color.white.opacity(0.10)
            }
        }
    }

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedScope: Scope = .all
    @State private var selectedTheme: PosterTheme = .warmDark
    @State private var columnCount: Int = 4
    @State private var posterTitle: String = "我的百合書架"
    @State private var showTitles = true
    @State private var showEditionBadges = true
    @State private var showStats = true

    @State private var preloadedCovers: [UUID: UIImage] = [:]
    @State private var isLoadingCovers = false
    @State private var loadedCoverCount = 0
    @State private var renderedImage: UIImage?
    @State private var showShareSheet = false
    @State private var saveToast: String?
    @State private var isSaveError = false

    private var seriesGroups: [SeriesGroup] {
        VolumeSorter.groupBySeries(env.books)
    }

    private var scopedBooks: [Book] {
        switch selectedScope {
        case .all:
            return VolumeSorter.sort(env.books)
        case .mangaOnly:
            return VolumeSorter.sort(env.books.filter { $0.kind == .manga })
        case .novelOnly:
            return VolumeSorter.sort(env.books.filter { $0.kind == .novel })
        case .series(let id):
            return seriesGroups.first(where: { $0.id == id })?.books ?? []
        }
    }

    private var scopedSeriesCount: Int {
        VolumeSorter.groupBySeries(scopedBooks).count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 即時預覽海報
                        posterPreviewContainer

                        // 自訂選項區
                        controlsCard
                    }
                    .padding(16)
                }

                // 底部匯出動作列
                bottomActionBar
            }
            .background(YuriTheme.background)
            .navigationTitle(L("曬書架分享圖"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("完成")) { dismiss() }
                        .foregroundStyle(YuriTheme.accent)
                }
            }
            .onAppear {
                if posterTitle == "我的百合書架" {
                    posterTitle = L("我的百合書架")
                }
            }
            .task(id: selectedScope) {
                await preloadCoversForCurrentScope()
            }
            .sheet(isPresented: $showShareSheet) {
                if let img = renderedImage {
                    ShowcaseActivityView(activityItems: [img])
                        .ignoresSafeArea()
                }
            }
        }
        .yuriAppearance(env)
    }

    // MARK: - Live Poster Preview

    private var posterPreviewContainer: some View {
        VStack(spacing: 8) {
            if isLoadingCovers {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.85)
                        .tint(YuriTheme.accent)
                    Text("正在載入封面（\(loadedCoverCount)/\(scopedBooks.count)）…")
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textSecondary)
                }
                .padding(.vertical, 4)
            }

            ShowcasePosterView(
                title: posterTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "我的百合書架" : posterTitle,
                subtitle: posterSubtitle,
                books: scopedBooks,
                covers: preloadedCovers,
                theme: selectedTheme,
                columnCount: columnCount,
                showTitles: showTitles,
                showEditionBadges: showEditionBadges,
                showStats: showStats,
                seriesCount: scopedSeriesCount
            )
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(YuriTheme.border.opacity(0.8), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.42), radius: 14, y: 6)
        }
    }

    private var posterSubtitle: String {
        switch selectedScope {
        case .all:
            return "YURI COLLECTION"
        case .mangaOnly:
            return "YURI MANGA COLLECTION"
        case .novelOnly:
            return "YURI LIGHT NOVEL COLLECTION"
        case .series(let id):
            return seriesGroups.first(where: { $0.id == id })?.displayTitle ?? "SERIES COLLECTION"
        }
    }

    // MARK: - Controls

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 標題輸入
            VStack(alignment: .leading, spacing: 6) {
                Text(L("分享圖標題"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textSecondary)
                TextField(L("我的百合書架"), text: $posterTitle)
                    .font(.subheadline)
                    .foregroundStyle(YuriTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // 範圍挑選
            VStack(alignment: .leading, spacing: 6) {
                Text(Lf("展示範圍（%d 本）", scopedBooks.count))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        scopeChip(label: L("全部書架"), scope: .all)
                        scopeChip(label: L("僅漫畫"), scope: .mangaOnly)
                        scopeChip(label: L("僅小說"), scope: .novelOnly)
                        ForEach(seriesGroups) { group in
                            scopeChip(label: "\(group.displayTitle) (\(group.count))", scope: .series(group.id))
                        }
                    }
                }
            }

            // 主題風格
            VStack(alignment: .leading, spacing: 6) {
                Text(L("海報配色風格"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textSecondary)
                HStack(spacing: 8) {
                    ForEach(PosterTheme.allCases) { theme in
                        let isSelected = selectedTheme == theme
                        Button {
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                selectedTheme = theme
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(theme.backgroundTop)
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().strokeBorder(theme.accent, lineWidth: 1.5))
                                Text(L(theme.rawValue))
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated, in: Capsule())
                        }
                        .buttonStyle(YuriPressButtonStyle())
                    }
                }
            }

            // 欄數切換
            VStack(alignment: .leading, spacing: 6) {
                Text(L("每列封面數"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textSecondary)
                HStack(spacing: 8) {
                    ForEach([3, 4, 5], id: \.self) { cols in
                        let isSelected = columnCount == cols
                        Button {
                            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                columnCount = cols
                            }
                        } label: {
                            Text(Lf("%d 欄", cols))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated, in: Capsule())
                        }
                        .buttonStyle(YuriPressButtonStyle())
                    }
                }
            }

            // 顯示細節開關
            VStack(spacing: 10) {
                Toggle(L("顯示書名與集數"), isOn: $showTitles)
                Toggle(L("顯示特裝／首刷角標"), isOn: $showEditionBadges)
                Toggle(L("顯示總本數與系列統計"), isOn: $showStats)
            }
            .font(.subheadline)
            .foregroundStyle(YuriTheme.textPrimary)
            .tint(YuriTheme.accent)
        }
        .padding(14)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75)
        )
    }

    private func scopeChip(label: String, scope: Scope) -> some View {
        let isSelected = selectedScope == scope
        return Button {
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                selectedScope = scope
                if case .series(let id) = scope,
                   let found = seriesGroups.first(where: { $0.id == id }) {
                    posterTitle = found.displayTitle
                    columnCount = found.count <= 6 ? 3 : 4
                } else if scope == .all {
                    posterTitle = "我的百合書架"
                    columnCount = scopedBooks.count >= 25 ? 5 : 4
                }
            }
        } label: {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated, in: Capsule())
        }
        .buttonStyle(YuriPressButtonStyle())
    }

    private var bottomActionBar: some View {
        VStack(spacing: 8) {
            if let saveToast {
                HStack(spacing: 6) {
                    Image(systemName: isSaveError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(isSaveError ? YuriTheme.danger : YuriTheme.success)
                    Text(saveToast)
                        .font(.caption)
                        .foregroundStyle(YuriTheme.textPrimary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(YuriTheme.surfaceElevated, in: Capsule())
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: 10) {
                Button {
                    savePosterToPhotos()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                        Text(L("儲存到相簿"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(YuriTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(YuriTheme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 1.2))
                }
                .buttonStyle(YuriPressButtonStyle())
                .disabled(scopedBooks.isEmpty || isLoadingCovers)

                Button {
                    if let img = renderPosterUIImage() {
                        renderedImage = img
                        showShareSheet = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                        Text(L("分享圖片"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(YuriTheme.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(YuriTheme.accent, in: Capsule())
                }
                .buttonStyle(YuriPressButtonStyle())
                .disabled(scopedBooks.isEmpty || isLoadingCovers)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(
            YuriTheme.background
                .overlay(alignment: .top) {
                    Rectangle().fill(YuriTheme.border.opacity(0.6)).frame(height: 0.5)
                }
        )
    }

    // MARK: - Cover Preloading & High-Res Rendering

    private func preloadCoversForCurrentScope() async {
        let targets = scopedBooks
        guard !targets.isEmpty else { return }
        isLoadingCovers = true
        loadedCoverCount = 0

        var resolved: [UUID: UIImage] = [:]
        for book in targets {
            if let local = loadLocalImage(for: book) {
                resolved[book.id] = local
            } else if let urlStr = book.coverURL, let url = URL(string: urlStr) {
                if let cached = CoverImageCache.shared.image(forKey: urlStr) {
                    resolved[book.id] = cached
                } else if let fetched = await CoverImageCache.shared.fetchImage(from: url) {
                    resolved[book.id] = fetched
                }
            }
            loadedCoverCount += 1
        }

        preloadedCovers = resolved
        isLoadingCovers = false
    }

    private func loadLocalImage(for book: Book) -> UIImage? {
        guard let coverPath = book.coverPath, !coverPath.isEmpty else { return nil }
        if let cached = CoverImageCache.shared.image(forKey: "local:\(coverPath)") {
            return cached
        }
        guard let data = try? Data(contentsOf: env.container.coverFileURL(named: coverPath)),
              let img = UIImage(data: data) else {
            return nil
        }
        CoverImageCache.shared.setImage(img, forKey: "local:\(coverPath)")
        return img
    }

    @MainActor
    private func renderPosterUIImage() -> UIImage? {
        let view = ShowcasePosterView(
            title: posterTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "我的百合書架" : posterTitle,
            subtitle: posterSubtitle,
            books: scopedBooks,
            covers: preloadedCovers,
            theme: selectedTheme,
            columnCount: columnCount,
            showTitles: showTitles,
            showEditionBadges: showEditionBadges,
            showStats: showStats,
            seriesCount: scopedSeriesCount
        )
        .frame(width: 420)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 3.0
        return renderer.uiImage
    }

    private func savePosterToPhotos() {
        guard let image = renderPosterUIImage() else {
            showSaveResult("產生圖片失敗，請稍後再試。", isError: true)
            return
        }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    showSaveResult("未授權相簿權限，可改按「分享圖片」存檔，或至系統設定開啟相簿權限。", isError: true)
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                Task { @MainActor in
                    if success {
                        YuriHaptics.notify(.success)
                        showSaveResult("已將高畫質曬書架圖片儲存至相簿！", isError: false)
                    } else {
                        showSaveResult("儲存失敗：\(error?.localizedDescription ?? "請改用分享圖片")", isError: true)
                    }
                }
            }
        }
    }

    private func showSaveResult(_ text: String, isError: Bool) {
        isSaveError = isError
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            saveToast = text
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if saveToast == text {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    saveToast = nil
                }
            }
        }
    }
}

/// 靜態海報視圖（同時用於即時預覽與 `ImageRenderer` 高解析輸出）。
private struct ShowcasePosterView: View {
    let title: String
    let subtitle: String
    let books: [Book]
    let covers: [UUID: UIImage]
    let theme: ShelfShowcaseSheetView.PosterTheme
    let columnCount: Int
    let showTitles: Bool
    let showEditionBadges: Bool
    let showStats: Bool
    let seriesCount: Int

    private var rowSpacing: CGFloat {
        columnCount >= 5 ? 8 : 11
    }

    private var itemSpacing: CGFloat {
        columnCount >= 5 ? 6 : 9
    }

    private var chunkedRows: [[Book?]] {
        let safeCols = max(columnCount, 1)
        var rows: [[Book?]] = []
        var idx = 0
        while idx < books.count {
            var row: [Book?] = []
            for offset in 0..<safeCols {
                let pos = idx + offset
                row.append(pos < books.count ? books[pos] : nil)
            }
            rows.append(row)
            idx += safeCols
        }
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 頂部標題與統計
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(subtitle)
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(theme.accent)
                        .lineLimit(1)

                    Text(title)
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(theme.primaryText)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if showStats {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(books.count)")
                                .font(.system(size: 24, weight: .bold, design: .serif).monospacedDigit())
                                .foregroundStyle(theme.primaryText)
                            Text(L("本"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.secondaryText)
                        }
                        Text(Lf("%d 套系列", seriesCount))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(theme.accent)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.cardSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 0.75)
                    )
                }
            }

            // 玫瑰粉細分割線
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [theme.accent.opacity(0.75), theme.accent.opacity(0.08)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1)

            // 封面牆主體（非 Lazy 排版，確保 ImageRenderer 完整輸出每一列封面不遺漏）
            VStack(spacing: rowSpacing) {
                ForEach(Array(chunkedRows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: itemSpacing) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, maybeBook in
                            if let book = maybeBook {
                                VStack(alignment: .leading, spacing: 4) {
                                    posterCover(for: book)
                                        .overlay(alignment: .topTrailing) {
                                            if showEditionBadges,
                                               let badge = EditionBadgeFormatter.shortLabel(for: book.edition, compact: true) {
                                                EditionCornerBadge(text: badge, compact: true)
                                                    .padding(3)
                                            }
                                        }

                                    if showTitles {
                                        Text(book.displayTitleWithVolume)
                                            .font(.system(size: columnCount >= 5 ? 8.5 : 9.5, weight: .semibold))
                                            .foregroundStyle(theme.primaryText.opacity(0.92))
                                            .lineLimit(2)
                                            .frame(maxWidth: .infinity, alignment: .topLeading)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }

            // 頁尾低調浮水印與日期
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "books.vertical.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(theme.accent)
                    Text("百合書架 YuriShelf")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
                Text(Date().formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.secondaryText.opacity(0.8))
            }
            .padding(.top, 4)
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [theme.backgroundTop, theme.backgroundBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    @ViewBuilder
    private func posterCover(for book: Book) -> some View {
        let radius: CGFloat = columnCount >= 5 ? 5 : 7
        Color.clear
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay {
                if let uiImage = covers[book.id] {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    PlaceholderCoverView(title: book.title, volume: book.volume)
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(theme.border, lineWidth: 0.6)
            )
            .shadow(color: .black.opacity(0.32), radius: 4, y: 2)
    }
}

private struct ShowcaseActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
