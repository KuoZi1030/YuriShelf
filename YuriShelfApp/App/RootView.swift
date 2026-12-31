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
    @State private var showAddOptionsSheet = false
    @State private var addDestination: BookSaveDestination = .bookshelf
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
                            .transition(.opacity)
                    case .toBuy:
                        ToBuyView()
                            .transition(.opacity)
                    case .purchaseCheck:
                        PurchaseCheckView(isEmbeddedTab: true)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.selectedTab)
            }
            .animation(YuriTheme.standardAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)

            // 底部浮動毛玻璃膠囊切換列（書架｜待買清單｜購買檢查）＋ 獨立圓形「＋」按鈕（批量模式時淡出讓位）
            if !(env.isBatchManaging && env.selectedTab == .bookshelf) {
                floatingBottomDock
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(YuriTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showPriceSummary) {
            PriceSummaryView()
                .environmentObject(env)
        }
        .sheet(isPresented: $showAddOptionsSheet) {
            AddBookOptionsSheet(
                destination: addDestination,
                onSelectBatchScan: {
                    showAddOptionsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showBatchScanner = true
                    }
                },
                onSelectSingleScan: {
                    showAddOptionsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showSingleScanner = true
                    }
                },
                onSelectManualAdd: {
                    showAddOptionsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                        showManualAdd = true
                    }
                }
            )
            .presentationDetents([.height(332)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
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

            // 頂部右側提供「價格整理」入口（「購買檢查」已整合進底部浮動膠囊）
            if env.selectedTab == .bookshelf {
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
                .opacity(env.isBatchManaging ? 0 : 1)
                .allowsHitTesting(!env.isBatchManaging)
                .animation(YuriTheme.fastAnimation(reduceMotion: reduceMotion), value: env.isBatchManaging)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    // MARK: - Floating Frosted Capsule Dock + Standalone "+" Button

    private var floatingBottomDock: some View {
        HStack(spacing: 10) {
            // 左側毛玻璃切換膠囊：書架｜待買清單｜購買檢查
            HStack(spacing: 2) {
                dockTabButton(
                    tab: .bookshelf,
                    title: "書架",
                    icon: "books.vertical",
                    badgeCount: 0
                )
                dockTabButton(
                    tab: .toBuy,
                    title: "待買清單",
                    icon: "bag",
                    badgeCount: env.toBuyItems.count
                )
                dockTabButton(
                    tab: .purchaseCheck,
                    title: "購買檢查",
                    icon: "checkmark.shield",
                    badgeCount: 0
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background {
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().fill(Color(hex: 0x1A1715).opacity(0.68)))
            }
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.9)
            )
            .shadow(color: Color.black.opacity(0.48), radius: 18, x: 0, y: 8)

            // 右側獨立圓形「＋」按鈕：依目前所在分頁決定歸屬（書架 → 加入書架；待買清單 → 加入待買）
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                addDestination = (env.selectedTab == .toBuy) ? .toBuy : .bookshelf
                showAddOptionsSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(YuriTheme.background)
                    .frame(width: 54, height: 54)
                    .background(YuriTheme.accent, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    )
                    .shadow(color: YuriTheme.accent.opacity(0.32), radius: 14, x: 0, y: 6)
                    .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 6)
            }
            .buttonStyle(YuriPressButtonStyle(scale: 0.92))
            .accessibilityLabel(env.selectedTab == .toBuy ? "加入待買清單" : "新增書籍到書架")
        }
    }

    private func dockTabButton(tab: AppEnvironment.MainTab, title: String, icon: String, badgeCount: Int) -> some View {
        let isSelected = (env.selectedTab == tab)
        return Button {
            guard env.selectedTab != tab else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                env.selectedTab = tab
            }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "\(icon).fill" : icon)
                        .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                        .frame(height: 22)

                    if badgeCount > 0 {
                        Text("\(badgeCount)")
                            .font(.system(size: 9, weight: .bold).monospacedDigit())
                            .foregroundStyle(YuriTheme.background)
                            .padding(.horizontal, 4.5)
                            .frame(minWidth: 15, minHeight: 15)
                            .background(YuriTheme.accent, in: Capsule())
                            .offset(x: 11, y: -4)
                    }
                }

                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                    .lineLimit(1)

                // 選中白色短橫線指示器（貼合毛玻璃膠囊風格）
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
            .padding(.vertical, 2)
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

// MARK: - Standalone "+" Add Options Sheet (3 Big Cards: Batch Scan / Single Scan / Manual Add)

private struct AddBookOptionsSheet: View {
    let destination: BookSaveDestination
    let onSelectBatchScan: () -> Void
    let onSelectSingleScan: () -> Void
    let onSelectManualAdd: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var isToBuy: Bool { destination == .toBuy }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(isToBuy ? "加入待買清單" : "新增書籍到書架")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(YuriTheme.textPrimary)
                Spacer()
                Button("取消") { dismiss() }
                    .font(.subheadline)
                    .foregroundStyle(YuriTheme.textSecondary)
            }
            .padding(.top, 6)

            VStack(spacing: 11) {
                bigActionCard(
                    title: "批次掃描",
                    subtitle: isToBuy ? "連續掃描多本 ISBN 條碼，一次加入待買清單" : "連續掃描多本 ISBN 條碼，一次確認全部入庫",
                    icon: "square.2.layers.3d",
                    style: .primaryAccent,
                    action: onSelectBatchScan
                )

                bigActionCard(
                    title: "單獨掃描",
                    subtitle: isToBuy ? "掃描單本書籍條碼，自動查詢封面與定價並加入待買" : "掃描單本書籍條碼，自動查詢封面、定價與簡介",
                    icon: "barcode.viewfinder",
                    style: .accentOutline,
                    action: onSelectSingleScan
                )

                bigActionCard(
                    title: "手動添加",
                    subtitle: isToBuy ? "手動輸入想買的書名、集數、定價與備註" : "自由輸入書名、集數、版本、出版社與自訂封面",
                    icon: "square.and.pencil",
                    style: .subtleSurface,
                    action: onSelectManualAdd
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(YuriTheme.background)
        .preferredColorScheme(.dark)
    }

    private enum CardStyle {
        case primaryAccent
        case accentOutline
        case subtleSurface
    }

    private func bigActionCard(
        title: String,
        subtitle: String,
        icon: String,
        style: CardStyle,
        action: @escaping () -> Void
    ) -> some View {
        let bg: Color = switch style {
        case .primaryAccent: YuriTheme.accent
        case .accentOutline, .subtleSurface: YuriTheme.surface
        }
        let border: Color = switch style {
        case .primaryAccent: Color.clear
        case .accentOutline: YuriTheme.accent
        case .subtleSurface: YuriTheme.border
        }
        let titleColor: Color = (style == .primaryAccent) ? YuriTheme.background : YuriTheme.textPrimary
        let subtitleColor: Color = (style == .primaryAccent) ? YuriTheme.background.opacity(0.78) : YuriTheme.textSecondary
        let iconBg: Color = (style == .primaryAccent) ? YuriTheme.background.opacity(0.16) : YuriTheme.surfaceElevated
        let iconColor: Color = switch style {
        case .primaryAccent: YuriTheme.background
        case .accentOutline: YuriTheme.accent
        case .subtleSurface: YuriTheme.textPrimary
        }

        return Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 44, height: 44)
                    .background(iconBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(titleColor)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(subtitleColor)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(subtitleColor)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(border, lineWidth: style == .accentOutline ? 1.5 : 1)
            )
        }
        .buttonStyle(YuriPressButtonStyle(scale: 0.98))
    }
}
