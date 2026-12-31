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

            tabSwitcher
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

            ZStack {
                if env.selectedTab == .bookshelf {
                    BookshelfView()
                        .transition(.opacity)
                } else {
                    ToBuyView()
                        .transition(.opacity)
                }
            }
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
                    .font(.title3.weight(.bold))
                    .foregroundStyle(YuriTheme.textPrimary)
                Text("\(env.books.count) 本")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(YuriTheme.textSecondary)
            }

            Spacer(minLength: 4)

            // 規格 5.3 / 5.4：「購買檢查」僅置於書架分頁頂部（待買分頁不放）
            if env.selectedTab == .bookshelf {
                Button {
                    showPurchaseCheck = true
                } label: {
                    Text("購買檢查")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(YuriTheme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 0.75))
                }

                Button {
                    showPriceSummary = true
                } label: {
                    Text("價格整理")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(YuriTheme.accentSoft, in: Capsule())
                        .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.75))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var tabSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(AppEnvironment.MainTab.allCases, id: \.self) { tab in
                let isSelected = (env.selectedTab == tab)
                Button {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        env.selectedTab = tab
                    }
                } label: {
                    ZStack {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(YuriTheme.accent.opacity(0.24))
                                .matchedGeometryEffect(id: "activeTabBG", in: tabNamespace)
                        }
                        HStack(spacing: 6) {
                            Text(tab.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                            if tab == .toBuy && !env.missingSeriesItems.isEmpty {
                                Text("\(env.missingSeriesItems.count)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(YuriTheme.background)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(YuriTheme.accent, in: Capsule())
                            }
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(3)
        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75))
    }
}
