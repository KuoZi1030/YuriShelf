import SwiftUI
import YuriShelfCore

/// 系統設定頁：
/// - 外觀模式（深色／淺色／自動）與 A4 四款低飽和強調色
/// - 書架清單左滑快速移除開關、A1 觸覺回饋、A2 掃碼靜音／音效、A3 啟動預設分頁
/// - A5 封面快取管理與一鍵補抓缺失封面／簡介
/// - 整合備份與還原入口與版本資訊
struct SettingsSheetView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showBackupRestore = false
    @State private var showShowcase = false
    @State private var cacheBytes: Int = 0
    @State private var localCoverCount: Int = 0
    @State private var actionFeedback: String?

    private var appVersionText: String {
        let ver = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.5.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? "v\(ver)" : "v\(ver) (Build \(build))"
    }

    private var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(cacheBytes), countStyle: .file)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    appearanceSection
                    accentColorSection
                    interactionSection
                    launchTabSection
                    cacheAndEnrichSection
                    dataAndAboutSection

                    if let actionFeedback {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(YuriTheme.success)
                            Text(actionFeedback)
                                .font(.caption)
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
            .navigationTitle("系統設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(YuriTheme.accent)
                }
            }
            .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: actionFeedback)
            .onAppear {
                refreshCacheStats()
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
        .preferredColorScheme(env.appearanceMode.colorScheme)
        .tint(YuriTheme.accent)
    }

    // MARK: - Appearance Mode (Dark / Light / Auto)

    private var appearanceSection: some View {
        settingsCard(title: "外觀模式", icon: "circle.lefthalf.filled") {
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
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                            Text(mode.subtitle)
                                .font(.system(size: 9.5))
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
    }

    private func appearanceIcon(for mode: YuriAppearanceMode) -> String {
        switch mode {
        case .dark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        case .system: return "sparkles"
        }
    }

    // MARK: - A4 Accent Color Theme (4 Low-Saturation Palettes)

    private var accentColorSection: some View {
        settingsCard(title: "強調色主題", icon: "paintpalette") {
            HStack(spacing: 8) {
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
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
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

    // MARK: - Gestures, Haptics (A1) & Scan Sound (A2)

    private var interactionSection: some View {
        settingsCard(title: "手勢與互動回饋", icon: "hand.draw") {
            VStack(spacing: 12) {
                toggleRow(
                    title: "書架清單左滑快速移除",
                    subtitle: "僅清單模式生效；左滑到底可直接移除，附 4 秒防誤刪復原提示",
                    isOn: $env.isSwipeDeleteEnabled
                )

                Divider().overlay(YuriTheme.border.opacity(0.6))

                toggleRow(
                    title: "觸覺震動回饋",
                    subtitle: "操作按鈕、翻頁、批量滑選與掃碼成功時給予細微震動",
                    isOn: $env.isHapticsEnabled
                )

                Divider().overlay(YuriTheme.border.opacity(0.6))

                toggleRow(
                    title: "掃描條碼提示音",
                    subtitle: "關閉時為書店靜音模式（僅震動不發聲），逛實體書店不怕尷尬",
                    isOn: $env.isScanSoundEnabled
                )
            }
        }
    }

    // MARK: - A3 Default Launch Tab

    private var launchTabSection: some View {
        settingsCard(title: "啟動預設分頁", icon: "arrow.up.right.square") {
            HStack(spacing: 8) {
                ForEach(AppEnvironment.MainTab.allCases, id: \.self) { tab in
                    let isSelected = env.defaultLaunchTab == tab
                    Button {
                        YuriHaptics.selection()
                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                            env.defaultLaunchTab = tab
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(.caption.weight(.semibold))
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

    // MARK: - A5 Cover Cache & One-Tap Metadata Enrichment

    private var cacheAndEnrichSection: some View {
        settingsCard(title: "封面快取與書目補齊", icon: "photo.stack") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("本機封面 \(localCoverCount) 張")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(YuriTheme.textPrimary)
                        Text("快取與封面合計佔用：\(formattedCacheSize)")
                            .font(.caption2)
                            .foregroundStyle(YuriTheme.textSecondary)
                    }
                    Spacer()
                    Button("清除遠端快取") {
                        YuriHaptics.impact(.light)
                        env.clearRemoteCoverCache()
                        refreshCacheStats()
                        showFeedback("已清除遠端圖片快取（保留本機已存封面）。")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.accent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(YuriTheme.accentSoft, in: Capsule())
                }

                Divider().overlay(YuriTheme.border.opacity(0.6))

                VStack(alignment: .leading, spacing: 8) {
                    Text("若書庫中有缺少封面或內容簡介的書籍，可一鍵重新向台灣書店補齊。")
                        .font(.caption2)
                        .foregroundStyle(YuriTheme.textSecondary)

                    if let progress = env.enrichProgressText {
                        HStack(spacing: 8) {
                            ProgressView()
                                .scaleEffect(0.85)
                                .tint(YuriTheme.accent)
                            Text(progress)
                                .font(.caption2)
                                .foregroundStyle(YuriTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    Button {
                        Task {
                            let result = await env.enrichMissingCoversAndSynopses()
                            refreshCacheStats()
                            YuriHaptics.notify(.success)
                            if result.checked == 0 {
                                showFeedback("書架上所有書籍都已有封面與簡介囉！")
                            } else {
                                showFeedback("檢查了 \(result.checked) 本缺漏書籍，成功補齊 \(result.updated) 本封面或簡介。")
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text(env.isEnrichingMissingMetadata ? "正在補抓書目資料…" : "一鍵補抓缺失封面與簡介")
                                .font(.caption.weight(.semibold))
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
    }

    // MARK: - Showcase, Data Backup & About

    private var dataAndAboutSection: some View {
        settingsCard(title: "曬書、備份與版本", icon: "externaldrive.badge.icloud") {
            VStack(spacing: 12) {
                Button {
                    YuriHaptics.impact(.light)
                    showShowcase = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(YuriTheme.accent)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("曬書架分享圖")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(YuriTheme.textPrimary)
                            Text("產生高畫質質感書架海報，一鍵存相簿或分享")
                                .font(.caption2)
                                .foregroundStyle(YuriTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(env.books.isEmpty)
                .opacity(env.books.isEmpty ? 0.45 : 1)

                Divider().overlay(YuriTheme.border.opacity(0.6))

                Button {
                    YuriHaptics.impact(.light)
                    showBackupRestore = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "icloud.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(YuriTheme.accent)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("完整備份與還原")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(YuriTheme.textPrimary)
                            Text("匯出書架、待買與封面至檔案／iCloud 雲碟")
                                .font(.caption2)
                                .foregroundStyle(YuriTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(YuriTheme.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().overlay(YuriTheme.border.opacity(0.6))

                HStack {
                    Text("百合書架 YuriShelf")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(YuriTheme.textSecondary)
                    Spacer()
                    Text(appVersionText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(YuriTheme.textTertiary)
                }
            }
        }
    }

    // MARK: - Helpers

    private func settingsCard<Content: View>(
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
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(YuriTheme.textPrimary)
            }
            content()
        }
        .padding(14)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(YuriTheme.border.opacity(0.75), lineWidth: 0.75)
        )
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(YuriTheme.textPrimary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(YuriTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(YuriTheme.accent)
    }

    private func refreshCacheStats() {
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
