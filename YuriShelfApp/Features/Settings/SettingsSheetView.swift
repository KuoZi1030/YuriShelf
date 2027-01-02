import SwiftUI
import YuriShelfCore

/// v1.9.0 分層精簡系統設定主頁：
/// - 主頁僅呈現 3 組清爽分類列（一頁內舒適瀏覽、絕不雜亂），細項收斂至專屬子頁。
/// - 涵蓋：外觀與 8 色 × 3 底色氛圍、四語即時切換與各語言真字體預覽、手勢／掃碼／預設分頁、封面快取補齊、曬書與備份。
struct SettingsSheetView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    @State private var showBackupRestore = false
    @State private var showShowcase = false
    @State private var cacheBytes: Int = 0
    @State private var localCoverCount: Int = 0

    private var appVersionText: String {
        let ver = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.9.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? "v\(ver)" : "v\(ver) (Build \(build))"
    }

    private var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(cacheBytes), countStyle: .file)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 群組一：個人化風格
                    settingsGroup(title: L("個人化風格")) {
                        NavigationLink {
                            AppearanceSettingsSubView()
                                .environmentObject(env)
                        } label: {
                            settingsNavRow(
                                icon: "paintpalette.fill",
                                title: L("外觀與色彩搭配"),
                                detail: "\(env.appearanceMode.displayName)・\(env.accentTheme.displayName)",
                                swatch: env.accentTheme.adaptiveColor
                            )
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(YuriTheme.border.opacity(0.55)).padding(.leading, 42)

                        NavigationLink {
                            LanguageFontSettingsSubView()
                                .environmentObject(env)
                        } label: {
                            settingsNavRow(
                                icon: "character.book.closed.fill",
                                title: L("語言與字體"),
                                detail: "\(env.appLanguage.shortTag)・\(env.activeFont.displayName)"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // 群組二：互動與偏好
                    settingsGroup(title: L("互動與偏好")) {
                        NavigationLink {
                            InteractionSettingsSubView()
                                .environmentObject(env)
                        } label: {
                            settingsNavRow(
                                icon: "hand.tap.fill",
                                title: L("手勢、掃碼與啟動分頁"),
                                detail: env.defaultLaunchTab.localizedTitle
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // 群組三：書庫工具與維護
                    settingsGroup(title: L("書庫工具與維護")) {
                        NavigationLink {
                            CacheEnrichSettingsSubView()
                                .environmentObject(env)
                        } label: {
                            settingsNavRow(
                                icon: "photo.stack.fill",
                                title: L("封面快取與書目補齊"),
                                detail: "\(localCoverCount) ・ \(formattedCacheSize)"
                            )
                        }
                        .buttonStyle(.plain)

                        Divider().overlay(YuriTheme.border.opacity(0.55)).padding(.leading, 42)

                        Button {
                            YuriHaptics.impact(.light)
                            showShowcase = true
                        } label: {
                            settingsNavRow(
                                icon: "photo.on.rectangle.angled",
                                title: L("曬書架分享圖"),
                                subtitle: L("產生高畫質質感書架海報，一鍵存相簿或分享")
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(env.books.isEmpty)
                        .opacity(env.books.isEmpty ? 0.45 : 1)

                        Divider().overlay(YuriTheme.border.opacity(0.55)).padding(.leading, 42)

                        Button {
                            YuriHaptics.impact(.light)
                            showBackupRestore = true
                        } label: {
                            settingsNavRow(
                                icon: "icloud.and.arrow.up.fill",
                                title: L("完整備份與還原"),
                                subtitle: L("匯出書架、待買與封面至檔案／iCloud 雲碟")
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // 版本精簡頁尾
                    HStack {
                        Text(L("百合書架 YuriShelf"))
                            .yuriFont(.caption, weight: .medium)
                            .foregroundStyle(YuriTheme.textTertiary)
                        Spacer()
                        Text(appVersionText)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                }
                .padding(16)
            }
            .background(YuriTheme.background)
            .navigationTitle(L("系統設定"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("完成")) { dismiss() }
                        .yuriFont(.subheadline, weight: .semibold)
                        .foregroundStyle(YuriTheme.accent)
                }
            }
            .onAppear {
                localCoverCount = env.localCoverCount
                cacheBytes = env.totalCoverCacheBytes()
            }
            .sheet(isPresented: $showBackupRestore) {
                BackupRestoreSheetView()
                    .environmentObject(env)
            }
            .sheet(isPresented: $showShowcase) {
                ShelfShowcaseSheetView()
                    .environmentObject(env)
            }
        }
        .yuriAppearance(env)
    }

    private func settingsGroup<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .yuriFont(.caption, weight: .semibold)
                .foregroundStyle(YuriTheme.textSecondary)
                .padding(.horizontal, 6)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .yuriCard(cornerRadius: 15)
        }
    }

    private func settingsNavRow(
        icon: String,
        title: String,
        subtitle: String? = nil,
        detail: String? = nil,
        swatch: Color? = nil
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(YuriTheme.accentSoft)
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(YuriTheme.accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .yuriFont(.subheadline, weight: .medium)
                    .foregroundStyle(YuriTheme.textPrimary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .yuriFont(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            if let swatch {
                Circle()
                    .fill(swatch)
                    .frame(width: 11, height: 11)
            }

            if let detail {
                Text(detail)
                    .yuriFont(.caption)
                    .foregroundStyle(YuriTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(YuriTheme.textTertiary)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

// MARK: - Subpage 1: Appearance, 3 Surface Moods & 8 Accent Colors

private struct AppearanceSettingsSubView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 外觀模式
                subCard(title: L("外觀模式"), icon: "circle.lefthalf.filled") {
                    HStack(spacing: 8) {
                        ForEach(YuriAppearanceMode.allCases) { mode in
                            let isSelected = env.appearanceMode == mode
                            Button {
                                YuriHaptics.selection()
                                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                    env.appearanceMode = mode
                                }
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: appearanceIcon(for: mode))
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                    Text(mode.displayName)
                                        .yuriFont(.caption, weight: .semibold)
                                        .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                    Text(mode.subtitle)
                                        .yuriFont(size: 9.5)
                                        .foregroundStyle(isSelected ? YuriTheme.onAccent.opacity(0.85) : YuriTheme.textTertiary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .padding(.horizontal, 6)
                                .background(
                                    isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(isSelected ? YuriTheme.accent : YuriTheme.border.opacity(0.5), lineWidth: 1)
                                )
                            }
                            .buttonStyle(YuriPressButtonStyle())
                        }
                    }
                }

                // 3 款底色氛圍
                subCard(title: L("底色氛圍"), icon: "square.stack.3d.down.right") {
                    HStack(spacing: 8) {
                        ForEach(YuriSurfaceMood.allCases) { mood in
                            let isSelected = env.surfaceMood == mood
                            Button {
                                YuriHaptics.selection()
                                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                    env.surfaceMood = mood
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    HStack(spacing: 0) {
                                        Color(hex: mood.darkBackgroundHex)
                                        Color(hex: mood.lightBackgroundHex)
                                    }
                                    .frame(width: 36, height: 22)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(isSelected ? YuriTheme.accent : YuriTheme.border, lineWidth: 1.2))

                                    Text(mood.displayName)
                                        .yuriFont(.caption, weight: .semibold)
                                        .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                    Text(mood.subtitle)
                                        .yuriFont(size: 9.5)
                                        .foregroundStyle(YuriTheme.textTertiary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 6)
                                .background(
                                    isSelected ? YuriTheme.accentSoft : YuriTheme.surfaceElevated.opacity(0.7),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(isSelected ? YuriTheme.accentBorder : Color.clear, lineWidth: 1.2)
                                )
                            }
                            .buttonStyle(YuriPressButtonStyle())
                        }
                    }
                }

                // 8 款低飽和強調色（4 × 2 整齊色票）
                subCard(title: L("強調色主題"), icon: "paintpalette") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 9) {
                        ForEach(YuriAccentTheme.allCases) { palette in
                            let isSelected = env.accentTheme == palette
                            Button {
                                YuriHaptics.selection()
                                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                    env.accentTheme = palette
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    ZStack {
                                        Circle()
                                            .fill(palette.adaptiveColor)
                                            .frame(width: 28, height: 28)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(YuriTheme.onAccent)
                                        }
                                    }
                                    .overlay(
                                        Circle()
                                            .strokeBorder(isSelected ? YuriTheme.textPrimary : Color.clear, lineWidth: 2)
                                            .padding(-3)
                                    )

                                    Text(palette.displayName)
                                        .yuriFont(size: 10.5, weight: isSelected ? .semibold : .regular)
                                        .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.78)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 4)
                                .background(
                                    isSelected ? YuriTheme.accentSoft : YuriTheme.surfaceElevated.opacity(0.65),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(isSelected ? YuriTheme.accentBorder : Color.clear, lineWidth: 1)
                                )
                            }
                            .buttonStyle(YuriPressButtonStyle())
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(YuriTheme.background)
        .navigationTitle(L("外觀與色彩搭配"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func appearanceIcon(for mode: YuriAppearanceMode) -> String {
        switch mode {
        case .dark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        case .system: return "sparkles"
        }
    }
}

// MARK: - Subpage 2: 4 Languages & Per-Language Custom Fonts with Live Preview

private struct LanguageFontSettingsSubView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                subCard(title: L("介面語言"), icon: "globe") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(YuriAppLanguage.allCases) { lang in
                            let isSelected = env.appLanguage == lang
                            Button {
                                YuriHaptics.selection()
                                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                    env.appLanguage = lang
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(lang.nativeName)
                                        .yuriFont(.caption, weight: .semibold)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10.5, weight: .bold))
                                    }
                                }
                                .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .padding(.horizontal, 8)
                                .background(
                                    isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(isSelected ? YuriTheme.accent : YuriTheme.border.opacity(0.5), lineWidth: 1)
                                )
                            }
                            .buttonStyle(YuriPressButtonStyle())
                        }
                    }
                }

                subCard(title: L("字體風格（依目前語言獨立記憶）"), icon: "textformat") {
                    VStack(alignment: .leading, spacing: 12) {
                        let fonts = env.appLanguage.availableFonts
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(fonts) { fontOption in
                                let isSelected = env.activeFont == fontOption
                                Button {
                                    YuriHaptics.selection()
                                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                        env.setFont(fontOption, for: env.appLanguage)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 4) {
                                            Text(fontOption.displayName)
                                                .font(fontOption.font(size: 14.5, weight: .semibold))
                                                .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                            Spacer(minLength: 2)
                                            if isSelected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 12.5))
                                                    .foregroundStyle(YuriTheme.onAccent)
                                            }
                                        }
                                        Text(fontOption.styleHint)
                                            .font(fontOption.font(size: 10.5, weight: .regular))
                                            .foregroundStyle(isSelected ? YuriTheme.onAccent.opacity(0.85) : YuriTheme.textTertiary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.78)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 10)
                                    .background(
                                        isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated.opacity(0.85),
                                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(isSelected ? YuriTheme.accent : YuriTheme.border.opacity(0.5), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(YuriPressButtonStyle())
                            }
                        }

                        // 即時字體預覽卡（100% App 自帶離線字體）
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(L("字體即時預覽"))
                                    .yuriFont(size: 10.5, weight: .semibold)
                                    .foregroundStyle(YuriTheme.accent)
                                Spacer()
                                Text("\(env.activeFont.displayName) · \(L("App 內建離線字體"))")
                                    .yuriFont(size: 10, weight: .medium)
                                    .foregroundStyle(YuriTheme.textTertiary)
                                    .lineLimit(1)
                            }
                            Text(env.appLanguage.sampleTitle)
                                .font(env.activeFont.font(size: 18, weight: .bold))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .lineLimit(2)
                            Text(env.appLanguage.sampleSubtitle)
                                .font(env.activeFont.font(size: 13, weight: .regular))
                                .foregroundStyle(YuriTheme.textSecondary)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(YuriTheme.background.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(YuriTheme.accentBorder.opacity(0.65), lineWidth: 0.8)
                        )
                    }
                }
            }
            .padding(16)
        }
        .background(YuriTheme.background)
        .navigationTitle(L("語言與字體"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Subpage 3: Gestures, Haptics, Scan Sound & Default Launch Tab

private struct InteractionSettingsSubView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                subCard(title: L("手勢與互動回饋"), icon: "hand.draw") {
                    VStack(spacing: 12) {
                        toggleRow(
                            title: L("滑動時收合底部導覽列"),
                            subtitle: L("上下滑動書架時，底部膠囊自動向右縮成圓球，點一下即可展開"),
                            isOn: $env.isDockAutoCollapseEnabled
                        )

                        Divider().overlay(YuriTheme.border.opacity(0.6))

                        toggleRow(
                            title: L("書架清單左滑快速移除"),
                            subtitle: L("僅清單模式生效；左滑到底可直接移除，附 4 秒防誤刪復原提示"),
                            isOn: $env.isSwipeDeleteEnabled
                        )

                        Divider().overlay(YuriTheme.border.opacity(0.6))

                        toggleRow(
                            title: L("觸覺震動回饋"),
                            subtitle: L("操作按鈕、翻頁、批量滑選與掃碼成功時給予細微震動"),
                            isOn: $env.isHapticsEnabled
                        )

                        Divider().overlay(YuriTheme.border.opacity(0.6))

                        toggleRow(
                            title: L("掃描條碼提示音"),
                            subtitle: L("關閉時為書店靜音模式（僅震動不發聲），逛實體書店不怕尷尬"),
                            isOn: $env.isScanSoundEnabled
                        )
                    }
                }

                subCard(title: L("啟動預設分頁"), icon: "arrow.up.right.square") {
                    HStack(spacing: 8) {
                        ForEach(AppEnvironment.MainTab.allCases, id: \.self) { tab in
                            let isSelected = env.defaultLaunchTab == tab
                            Button {
                                YuriHaptics.selection()
                                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                    env.defaultLaunchTab = tab
                                }
                            } label: {
                                Text(tab.localizedTitle)
                                    .yuriFont(.caption, weight: .semibold)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                    .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        isSelected ? YuriTheme.accent : YuriTheme.surfaceElevated,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(YuriPressButtonStyle())
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(YuriTheme.background)
        .navigationTitle(L("手勢、掃碼與啟動分頁"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .yuriFont(.subheadline, weight: .medium)
                    .foregroundStyle(YuriTheme.textPrimary)
                Text(subtitle)
                    .yuriFont(.caption2)
                    .foregroundStyle(YuriTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(YuriTheme.accent)
    }
}

// MARK: - Subpage 4: Cover Cache & Metadata Enrichment

private struct CacheEnrichSettingsSubView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var cacheBytes: Int = 0
    @State private var localCoverCount: Int = 0
    @State private var actionFeedback: String?

    private var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(cacheBytes), countStyle: .file)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                subCard(title: L("封面快取與書目補齊"), icon: "photo.stack") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(Lf("本機封面 %d 張", localCoverCount))
                                    .yuriFont(.subheadline, weight: .medium)
                                    .foregroundStyle(YuriTheme.textPrimary)
                                Text(Lf("快取與封面合計佔用：%@", formattedCacheSize))
                                    .yuriFont(.caption2)
                                    .foregroundStyle(YuriTheme.textSecondary)
                            }
                            Spacer()
                            Button(L("清除遠端快取")) {
                                YuriHaptics.impact(.light)
                                env.clearRemoteCoverCache()
                                refreshStats()
                                showFeedback(L("已清除遠端圖片快取（保留本機已存封面）。"))
                            }
                            .yuriFont(.caption, weight: .semibold)
                            .foregroundStyle(YuriTheme.accent)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(YuriTheme.accentSoft, in: Capsule())
                        }

                        Divider().overlay(YuriTheme.border.opacity(0.6))

                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("若書庫中有缺少封面、內容簡介或出版年份的書籍，可一鍵向台灣書店自動補齊。"))
                                .yuriFont(.caption2)
                                .foregroundStyle(YuriTheme.textSecondary)

                            if env.missingPublishedYearCount > 0 {
                                Text(Lf("尚有 %d 本未填出版年份", env.missingPublishedYearCount))
                                    .yuriFont(.caption2, weight: .medium)
                                    .foregroundStyle(YuriTheme.accent)
                            }

                            if let progress = env.enrichProgressText {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .scaleEffect(0.85)
                                        .tint(YuriTheme.accent)
                                    Text(progress)
                                        .yuriFont(.caption2)
                                        .foregroundStyle(YuriTheme.textSecondary)
                                        .lineLimit(1)
                                }
                            }

                            Button {
                                Task {
                                    let result = await env.enrichMissingCoversAndSynopses()
                                    refreshStats()
                                    YuriHaptics.notify(.success)
                                    if result.checked == 0 {
                                        showFeedback(L("書架上所有書籍都已有封面與簡介囉！"))
                                    } else {
                                        showFeedback(Lf("已補齊 %d 本書目資料", result.updated))
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 13.5, weight: .semibold))
                                    Text(env.isEnrichingMissingMetadata ? L("正在補抓書目資料…") : L("一鍵補齊缺失封面、簡介與出版年份"))
                                        .yuriFont(.caption, weight: .semibold)
                                }
                                .foregroundStyle(YuriTheme.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(YuriTheme.accent, in: Capsule())
                            }
                            .buttonStyle(YuriPressButtonStyle())
                            .disabled(env.isEnrichingMissingMetadata || env.books.isEmpty)
                            .opacity(env.books.isEmpty ? 0.45 : 1)
                        }
                    }
                }

                if let actionFeedback {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(YuriTheme.success)
                        Text(actionFeedback)
                            .yuriFont(.caption)
                            .foregroundStyle(YuriTheme.textPrimary)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(YuriTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(YuriTheme.success.opacity(0.45), lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(16)
        }
        .background(YuriTheme.background)
        .navigationTitle(L("封面快取與書目補齊"))
        .navigationBarTitleDisplayMode(.inline)
        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: actionFeedback)
        .onAppear { refreshStats() }
    }

    private func refreshStats() {
        localCoverCount = env.localCoverCount
        cacheBytes = env.totalCoverCacheBytes()
    }

    private func showFeedback(_ text: String) {
        actionFeedback = text
        Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if actionFeedback == text {
                actionFeedback = nil
            }
        }
    }
}

private func subCard<Content: View>(
    title: String,
    icon: String,
    @ViewBuilder content: () -> Content
) -> some View {
    VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(YuriTheme.accent)
            Text(title)
                .yuriFont(.subheadline, weight: .bold)
                .foregroundStyle(YuriTheme.textPrimary)
        }
        content()
    }
    .padding(14)
    .yuriCard(cornerRadius: 15)
}
