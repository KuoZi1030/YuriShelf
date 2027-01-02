import SwiftUI
import UIKit
import YuriShelfCore

/// 主畫面根容器：
/// - 緊湊頂部區：「我的書架」+ 總本數；書架分頁右側提供「購買檢查」「價格整理」（待買分頁不放購買檢查）。
/// - 底部浮動毛玻璃膠囊導覽列（左「書架」、右「待買」＋獨立圓形「＋」按鈕，點擊彈出批次掃描／單獨掃描／手動添加三大選項）。
/// - 批量管理模式下頂部顯示批量控制列，底部自動隱藏導覽膠囊讓位給批量操作列。
struct RootView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var dockIndicatorNamespace

    @State private var showPriceSummary = false
    @State private var showSettingsSheet = false
    @State private var showAddOptionsSheet = false
    @State private var addDestination: BookSaveDestination = .bookshelf
    @State private var purchaseCheckTriggerID = UUID()
    @State private var purchaseCheckAction: PurchaseCheckQuickAction?
    @State private var showManualAdd = false
    @State private var showSingleScanner = false
    @State private var showBatchScanner = false

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                compactHeader

                if env.isBatchManaging && env.selectedTab == .bookshelf {
                    batchTopBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                ZStack {
                    switch env.selectedTab {
                    case .bookshelf:
                        BookshelfView()
                            .transition(.opacity.combined(with: .scale(scale: 0.992)))
                    case .toBuy:
                        ToBuyView()
                            .transition(.opacity.combined(with: .scale(scale: 0.992)))
                    case .purchaseCheck:
                        PurchaseCheckView(
                            isEmbeddedTab: true,
                            quickActionToken: purchaseCheckTriggerID,
                            quickAction: purchaseCheckAction
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.992)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.selectedTab)
            }
            .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)

            // 底部柔和漸層遮罩：讓滑到毛玻璃膠囊後方的書封與文字自然過渡，不刺眼
            if !(env.isBatchManaging && env.selectedTab == .bookshelf) {
                LinearGradient(
                    stops: [
                        .init(color: YuriTheme.background.opacity(0), location: 0.0),
                        .init(color: YuriTheme.background.opacity(0.65), location: 0.55),
                        .init(color: YuriTheme.background.opacity(0.94), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 112)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }

            // 點擊小彈窗外部透明遮罩即順滑收起
            if showAddOptionsSheet && !(env.isBatchManaging && env.selectedTab == .bookshelf) {
                Color.black.opacity(0.32)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                            showAddOptionsSheet = false
                        }
                    }
                    .transition(.opacity)
            }

            // 底部浮動毛玻璃膠囊切換列（書架｜待買清單｜購買檢查）＋ 獨立圓形「＋」按鈕（上方彈出精緻小選單）
            if !(env.isBatchManaging && env.selectedTab == .bookshelf) {
                VStack(alignment: .trailing, spacing: 10) {
                    if showAddOptionsSheet {
                        compactAddPopupMenu
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .scale(scale: 0.86, anchor: .bottomTrailing).combined(with: .opacity),
                                        removal: .scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity)
                                    )
                            )
                    }

                    floatingBottomDock
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(YuriTheme.background.ignoresSafeArea())
        .overlay(alignment: .top) {
            if let toast = env.statusToast {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.accent)
                    Text(toast)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(YuriTheme.textPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(YuriTheme.surfaceElevated, in: Capsule())
                .overlay(Capsule().strokeBorder(YuriTheme.accentBorder, lineWidth: 0.9))
                .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                .padding(.top, 56)
                .padding(.horizontal, 20)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .allowsHitTesting(false)
            }
        }
        .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: env.statusToast)
        .yuriAppearance(env)
        .onChange(of: env.selectedTab) { _, _ in
            if showAddOptionsSheet {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    showAddOptionsSheet = false
                }
            }
        }
        .sheet(isPresented: $showPriceSummary) {
            PriceSummaryView()
                .environmentObject(env)
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsSheetView()
                .environmentObject(env)
        }
        .sheet(isPresented: $showManualAdd) {
            BookFormView(mode: .create(prefill: nil), destination: addDestination)
                .environmentObject(env)
        }
        .fullScreenCover(isPresented: $showSingleScanner) {
            SingleScanView(destination: addDestination)
                .environmentObject(env)
        }
        .fullScreenCover(isPresented: $showBatchScanner) {
            BatchScanView(destination: addDestination)
                .environmentObject(env)
        }
    }

    // MARK: - Top Header

    private var compactHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            // B3：點擊頂部「我的書架 N 本」一鍵順滑回到頂端
            Button {
                YuriHaptics.impact(.light)
                env.requestScrollToTop()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(L("我的書架"))
                        .font(YuriTheme.font(size: 15, weight: .medium))
                        .foregroundStyle(YuriTheme.textSecondary)
                    Text("\(env.books.count)")
                        .font(.system(size: 28, weight: .bold, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(YuriTheme.textPrimary)
                        .contentTransition(.numericText())
                    Text(L("本"))
                        .font(YuriTheme.font(size: 14, weight: .regular))
                        .foregroundStyle(YuriTheme.textSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(Lf("我的書架共 %d 本，點一下回到頂部", env.books.count))

            Spacer(minLength: 4)

            // 頂部右側提供「價格整理」（書架分頁）＋「系統設定」圓形入口（三頁皆可一鍵進入）
            HStack(spacing: 8) {
                if env.selectedTab == .bookshelf {
                    Button {
                        showPriceSummary = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chart.pie")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(YuriTheme.accent)
                            Text(L("價格整理"))
                                .font(YuriTheme.font(size: 13.5, weight: .medium))
                                .foregroundStyle(YuriTheme.textPrimary)
                        }
                        .padding(.horizontal, 13)
                        .frame(height: 34)
                        .background(YuriTheme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.06), radius: 4, y: 1.5)
                    }
                    .buttonStyle(YuriPressButtonStyle())
                    .fixedSize()
                }

                Button {
                    YuriHaptics.impact(.light)
                    showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(YuriTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(YuriTheme.surface, in: Circle())
                        .overlay(Circle().strokeBorder(YuriTheme.border, lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.06), radius: 4, y: 1.5)
                }
                .buttonStyle(YuriPressButtonStyle())
                .accessibilityLabel(L("系統設定"))
            }
            .opacity(env.isBatchManaging && env.selectedTab == .bookshelf ? 0 : 1)
            .allowsHitTesting(!(env.isBatchManaging && env.selectedTab == .bookshelf))
            .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    // MARK: - Floating Frosted Capsule Dock (Scrolls into Right Orb) + Standalone "+" Button

    private var activeTabOrbIcon: String {
        switch env.selectedTab {
        case .bookshelf: return "books.vertical.fill"
        case .toBuy: return "bag.fill"
        case .purchaseCheck: return "checkmark.shield.fill"
        }
    }

    private var floatingBottomDock: some View {
        HStack(spacing: 10) {
            if env.isDockCollapsed {
                Spacer(minLength: 0)
            }

            // 左側毛玻璃切換膠囊：展開為三格膠囊，上下滑動時向右平滑收縮成一顆 54×54 毛玻璃圓球，點一下再次展開
            Group {
                if env.isDockCollapsed {
                    Button {
                        YuriHaptics.impact(.light)
                        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
                            env.expandDock()
                        }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: activeTabOrbIcon)
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .frame(width: 54, height: 54)

                            if env.toBuyItems.count > 0 {
                                Text("\(env.toBuyItems.count)")
                                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                                    .foregroundStyle(YuriTheme.onAccent)
                                    .padding(.horizontal, 4.5)
                                    .frame(minWidth: 15, minHeight: 15)
                                    .background(YuriTheme.accent, in: Capsule())
                                    .offset(x: -5, y: 7)
                            }
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(YuriPressButtonStyle(scale: 0.92))
                    .accessibilityLabel(L("展開導覽列"))
                    .transition(.scale(scale: 0.78, anchor: .trailing).combined(with: .opacity))
                } else {
                    HStack(spacing: 2) {
                        dockTabButton(
                            tab: .bookshelf,
                            title: L("書架"),
                            icon: "books.vertical",
                            badgeCount: 0
                        )
                        dockTabButton(
                            tab: .toBuy,
                            title: L("待買清單"),
                            icon: "bag",
                            badgeCount: env.toBuyItems.count
                        )
                        dockTabButton(
                            tab: .purchaseCheck,
                            title: L("購買檢查"),
                            icon: "checkmark.shield",
                            badgeCount: 0
                        )
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .transition(.scale(scale: 0.86, anchor: .trailing).combined(with: .opacity))
                }
            }
            .background {
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().fill(YuriTheme.dockGlassTint))
            }
            .overlay(
                Capsule()
                    .strokeBorder(YuriTheme.glassBorder, lineWidth: 0.9)
            )
            .clipShape(Capsule())
            .shadow(color: Color.black.opacity(0.28), radius: 18, x: 0, y: 8)

            // 右側獨立圓形「＋」按鈕：依目前所在分頁決定歸屬（書架 → 加入書架；待買清單 → 加入待買），點開彈出上方精緻小選單
            Button {
                YuriHaptics.impact(.medium)
                addDestination = (env.selectedTab == .toBuy) ? .toBuy : .bookshelf
                withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                    showAddOptionsSheet.toggle()
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(YuriTheme.onAccent)
                    .rotationEffect(.degrees(showAddOptionsSheet ? 45 : 0))
                    .frame(width: 54, height: 54)
                    .background(YuriTheme.accent, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    )
                    .shadow(color: YuriTheme.accent.opacity(0.32), radius: 14, x: 0, y: 6)
                    .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 6)
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.92))
            .accessibilityLabel(showAddOptionsSheet ? L("關閉新增選單") : (env.selectedTab == .toBuy ? L("加入待買清單") : L("新增書籍到書架")))
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: env.isDockCollapsed)
    }

    /// 緊貼右下角「＋」正上方彈出的毛玻璃小選單：
    /// - 書架：加入我的書架（批次掃描／單獨掃描／手動添加）
    /// - 待買清單：加入待買清單（批次掃描／單獨掃描／手動添加）
    /// - 購買檢查：購買檢查方式（即時掃描／拍照掃描／手動搜尋）
    private var compactAddPopupMenu: some View {
        let isPurchaseCheck = (env.selectedTab == .purchaseCheck)
        let isToBuy = (addDestination == .toBuy)
        return VStack(alignment: .leading, spacing: 2) {
            Text(isPurchaseCheck ? L("購買檢查方式") : (isToBuy ? L("加入待買清單") : L("加入我的書架")))
                .font(YuriTheme.font(size: 11, weight: .semibold))
                .foregroundStyle(YuriTheme.textTertiary)
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 4)

            if isPurchaseCheck {
                popupOptionRow(
                    title: L("即時掃描"),
                    icon: "barcode.viewfinder",
                    iconColor: YuriTheme.accent
                ) {
                    showAddOptionsSheet = false
                    purchaseCheckAction = .liveScan
                    purchaseCheckTriggerID = UUID()
                }

                Divider()
                    .overlay(YuriTheme.border.opacity(0.65))
                    .padding(.horizontal, 12)

                popupOptionRow(
                    title: L("拍照掃描"),
                    icon: "camera",
                    iconColor: YuriTheme.accent
                ) {
                    showAddOptionsSheet = false
                    purchaseCheckAction = .photoScan
                    purchaseCheckTriggerID = UUID()
                }

                Divider()
                    .overlay(YuriTheme.border.opacity(0.65))
                    .padding(.horizontal, 12)

                popupOptionRow(
                    title: L("手動搜尋"),
                    icon: "magnifyingglass",
                    iconColor: YuriTheme.textPrimary
                ) {
                    showAddOptionsSheet = false
                    purchaseCheckAction = .manualSearch
                    purchaseCheckTriggerID = UUID()
                }
            } else {
                popupOptionRow(
                    title: L("批次掃描"),
                    icon: "square.2.layers.3d",
                    iconColor: YuriTheme.accent
                ) {
                    showAddOptionsSheet = false
                    showBatchScanner = true
                }

                Divider()
                    .overlay(YuriTheme.border.opacity(0.65))
                    .padding(.horizontal, 12)

                popupOptionRow(
                    title: L("單獨掃描"),
                    icon: "barcode.viewfinder",
                    iconColor: YuriTheme.accent
                ) {
                    showAddOptionsSheet = false
                    showSingleScanner = true
                }

                Divider()
                    .overlay(YuriTheme.border.opacity(0.65))
                    .padding(.horizontal, 12)

                popupOptionRow(
                    title: L("手動添加"),
                    icon: "square.and.pencil",
                    iconColor: YuriTheme.textPrimary
                ) {
                    showAddOptionsSheet = false
                    showManualAdd = true
                }
            }
        }
        .padding(.bottom, 6)
        .frame(width: 176)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(YuriTheme.popupGlassTint)
                )
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(YuriTheme.glassBorder, lineWidth: 0.9)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 18, x: 0, y: 8)
    }

    private func popupOptionRow(
        title: String,
        icon: String,
        iconColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            YuriHaptics.impact(.light)
            action()
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 22)
                Text(title)
                    .font(YuriTheme.font(size: 14, weight: .semibold))
                    .foregroundStyle(YuriTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(YuriPressButtonStyle(scale: 0.97))
    }

    private func dockTabButton(tab: AppEnvironment.MainTab, title: String, icon: String, badgeCount: Int) -> some View {
        let isSelected = (env.selectedTab == tab)
        return Button {
            guard env.selectedTab != tab else { return }
            YuriHaptics.selection()
            withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                env.selectedTab = tab
            }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "\(icon).fill" : icon)
                        .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                        .symbolEffect(.bounce.up.byLayer, value: isSelected && !reduceMotion)
                        .frame(height: 22)

                    if badgeCount > 0 {
                        Text("\(badgeCount)")
                            .font(.system(size: 9, weight: .bold).monospacedDigit())
                            .foregroundStyle(YuriTheme.onAccent)
                            .contentTransition(.numericText())
                            .padding(.horizontal, 4.5)
                            .frame(minWidth: 15, minHeight: 15)
                            .background(YuriTheme.accent, in: Capsule())
                            .offset(x: 11, y: -4)
                            .transition(.scale.combined(with: .opacity))
                    }
                }

                Text(title)
                    .font(YuriTheme.font(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                // 選中短橫線指示器（貼合毛玻璃膠囊風格）
                Capsule()
                    .fill(isSelected ? YuriTheme.textPrimary : Color.clear)
                    .frame(width: 16, height: 2.5)
                    .padding(.top, 1)
                    .matchedGeometryEffect(
                        id: isSelected ? "dockActiveLine" : "dockIdle_\(tab.rawValue)",
                        in: dockIndicatorNamespace,
                        isSource: isSelected
                    )
            }
            .frame(minWidth: 66)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background {
                if isSelected {
                    Capsule()
                        .fill(YuriTheme.textPrimary.opacity(0.08))
                        .matchedGeometryEffect(id: "dockActivePill", in: dockIndicatorNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(YuriPressButtonStyle(scale: 0.96))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Batch Top Control Bar

    /// 批量管理頂部控制列：取消、已選本數、全選／取消全選、完成
    private var batchTopBar: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                    env.exitBatchMode()
                }
            } label: {
                Text(L("取消"))
                    .font(YuriTheme.font(size: 14, weight: .medium))
                    .foregroundStyle(YuriTheme.textSecondary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.96))
            .fixedSize()

            VStack(alignment: .leading, spacing: 1) {
                Text(Lf("已選 %d 本", env.selectedBookIDs.count))
                    .font(YuriTheme.font(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundStyle(env.selectedBookIDs.isEmpty ? YuriTheme.textSecondary : YuriTheme.accent)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(L("滑動左側可連選"))
                    .font(YuriTheme.font(size: 10, weight: .regular))
                    .foregroundStyle(YuriTheme.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    env.toggleSelectAllVisible()
                }
            } label: {
                Text(env.areAllVisibleSelected ? L("取消全選") : L("全選"))
                    .font(YuriTheme.font(size: 13, weight: .medium))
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
                Text(L("完成"))
                    .font(YuriTheme.font(size: 13, weight: .semibold))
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
