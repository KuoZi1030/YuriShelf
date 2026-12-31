import SwiftUI
import YuriShelfCore

/// 主畫面根容器：
/// - 緊湊頂部區：「我的書架」+ 總本數；書架分頁右側提供「購買檢查」「價格整理」（待買分頁不放購買檢查）。
/// - 下方「書架／待買」分頁切換（帶 220ms 順滑微動畫，尊重減少動態效果）。
struct RootView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace

    @State private var showPurchaseCheck = false
    @State private var showPriceSummary = false

    var body: some View {
        VStack(spacing: 0) {
            compactHeader

            tabOrBatchBar
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)

            ZStack {
                if env.selectedTab == .bookshelf {
                    BookshelfView()
                        .transition(.opacity)
                } else {
                    ToBuyView()
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.selectedTab)
        }
        .background(YuriTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showPurchaseCheck) {
            PurchaseCheckView()
                .environmentObject(env)
        }
        .sheet(isPresented: $showPriceSummary) {
            PriceSummaryView()
                .environmentObject(env)
        }
    }

    private var compactHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("我的書架")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(YuriTheme.textSecondary)
                Text("\(env.books.count)")
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(YuriTheme.textPrimary)
                    .contentTransition(.numericText())
                Text("本")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(YuriTheme.textSecondary)
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 4)

            // 規格 4.1 / 6：「購買檢查」僅置於書架分頁頂部（待買分頁不放）；批量模式淡出以鎖定頂部高度不跳動
            if env.selectedTab == .bookshelf {
                HStack(spacing: 8) {
                    Button {
                        showPurchaseCheck = true
                    } label: {
                        Text("購買檢查")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YuriTheme.background)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 9)
                            .background(YuriTheme.accent, in: Capsule())
                    }
                    .buttonStyle(YuriPressButtonStyle())
                    .fixedSize()

                    Button {
                        showPriceSummary = true
                    } label: {
                        Text("價格整理")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(YuriTheme.textPrimary)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 9)
                            .background(YuriTheme.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(YuriPressButtonStyle())
                    .fixedSize()
                }
                .opacity(env.isBatchManaging ? 0 : 1)
                .allowsHitTesting(!env.isBatchManaging)
                .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var tabOrBatchBar: some View {
        if env.isBatchManaging && env.selectedTab == .bookshelf {
            batchTopBar
                .transition(.opacity)
        } else {
            tabSwitcher
                .transition(.opacity)
        }
    }

    private var tabSwitcher: some View {
        HStack(spacing: 10) {
            ForEach(AppEnvironment.MainTab.allCases, id: \.self) { tab in
                let isSelected = (env.selectedTab == tab)
                Button {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(tab.rawValue)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? YuriTheme.background : YuriTheme.textSecondary)
                        if tab == .toBuy && !env.missingSeriesItems.isEmpty {
                            Text("\(env.missingSeriesItems.count)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.background)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(isSelected ? YuriTheme.background : YuriTheme.accent, in: Capsule())
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(YuriTheme.textPrimary)
                                .matchedGeometryEffect(id: "activeTabBG", in: tabNamespace)
                        } else {
                            Capsule()
                                .fill(YuriTheme.surface)
                                .overlay(Capsule().strokeBorder(YuriTheme.border.opacity(0.6), lineWidth: 0.75))
                        }
                    }
                }
                .buttonStyle(YuriPressButtonStyle(scale: 0.97))
            }

            Spacer(minLength: 4)

            // 批量管理入口：置於書架／待買分頁切換右側，樣式與現有工具列一致
            if env.selectedTab == .bookshelf {
                Button {
                    withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                        env.enterBatchMode()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checklist")
                            .font(.system(size: 13, weight: .medium))
                        Text("批量管理")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(env.books.isEmpty ? YuriTheme.textTertiary : YuriTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(YuriTheme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
                }
                .buttonStyle(YuriPressButtonStyle(scale: 0.97))
                .disabled(env.books.isEmpty)
                .opacity(env.books.isEmpty ? 0.48 : 1)
                .fixedSize()
                .accessibilityLabel("批量管理書籍")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 批量管理頂部控制列：取消、已選本數、全選／取消全選、完成（與分頁列同高不跳動）
    private var batchTopBar: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.exitBatchMode()
                }
            } label: {
                Text("取消")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(YuriTheme.textSecondary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.96))
            .fixedSize()

            Text("已選 \(env.selectedBookIDs.count) 本")
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(env.selectedBookIDs.isEmpty ? YuriTheme.textSecondary : YuriTheme.accent)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 4)

            Button {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    env.toggleSelectAllVisible()
                }
            } label: {
                Text(env.areAllVisibleSelected ? "取消全選" : "全選")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(env.filteredBooks.isEmpty ? YuriTheme.textTertiary : YuriTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(YuriTheme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.97))
            .disabled(env.filteredBooks.isEmpty)
            .opacity(env.filteredBooks.isEmpty ? 0.45 : 1)
            .fixedSize()

            Button {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.exitBatchMode()
                }
            } label: {
                Text("完成")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(YuriTheme.background)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(YuriTheme.textPrimary, in: Capsule())
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.97))
            .fixedSize()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
