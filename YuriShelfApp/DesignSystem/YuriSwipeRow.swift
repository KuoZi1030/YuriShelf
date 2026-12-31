import SwiftUI
import UIKit

/// 卡片友善的水平滑動操作容器（保留 ScrollView 卡片圓角與陰影，不干擾垂直捲動）。
/// - 支援右滑動作（例：待買清單「移入書架」，拉過門檻可直接觸發）
/// - 支援左滑雙動作（例：「編輯」與「刪除」）
/// - 開啟某一列時自動順滑收合先前展開的另一列
struct YuriSwipeAction {
    let title: String
    let systemImage: String
    let tint: Color
    let foreground: Color
    let action: () -> Void

    init(
        title: String,
        systemImage: String,
        tint: Color,
        foreground: Color = YuriTheme.textPrimary,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.foreground = foreground
        self.action = action
    }
}

struct YuriSwipeRow<RowID: Hashable, Content: View>: View {
    let rowID: RowID
    @Binding var activeRowID: RowID?
    let isDisabled: Bool
    let reduceMotion: Bool
    let leadingAction: YuriSwipeAction?
    let trailingActions: [YuriSwipeAction]
    var allowsFullTrailingSwipe: Bool = false
    @ViewBuilder let content: () -> Content

    @State private var settledOffset: CGFloat = 0
    @State private var dragDelta: CGFloat = 0
    @State private var isHorizontalDragging = false
    @State private var didTriggerLeadingHaptic = false
    @State private var didTriggerTrailingHaptic = false

    private let buttonWidth: CGFloat = 68
    private let leadingRevealWidth: CGFloat = 88
    private let leadingFullSwipeThreshold: CGFloat = 136

    private var trailingFullSwipeThreshold: CGFloat {
        max(136, trailingRevealWidth + 56)
    }

    private var trailingRevealWidth: CGFloat {
        CGFloat(trailingActions.count) * buttonWidth + CGFloat(max(trailingActions.count - 1, 0)) * 6 + 8
    }

    private var currentOffset: CGFloat {
        let raw = settledOffset + dragDelta
        let maxLeading: CGFloat = leadingAction != nil ? 156 : 0
        let maxTrailingAllowance: CGFloat = allowsFullTrailingSwipe ? max(trailingRevealWidth + 72, trailingFullSwipeThreshold + 24) : (trailingRevealWidth + 24)
        let maxTrailing: CGFloat = trailingActions.isEmpty ? 0 : -maxTrailingAllowance
        return min(max(raw, maxTrailing), maxLeading)
    }

    var body: some View {
        ZStack {
            // 背景快捷操作區
            HStack(spacing: 0) {
                if let leading = leadingAction, currentOffset > 2 {
                    leadingActionButton(leading)
                }

                Spacer(minLength: 0)

                if !trailingActions.isEmpty, currentOffset < -2 {
                    HStack(spacing: 6) {
                        ForEach(Array(trailingActions.enumerated()), id: \.offset) { _, item in
                            trailingActionButton(item)
                        }
                    }
                    .padding(.leading, 8)
                }
            }

            // 前景書籍卡片
            content()
                .offset(x: currentOffset)
                .simultaneousGesture(
                    swipeGesture,
                    including: isDisabled ? .subviews : .all
                )
        }
        .clipped()
        .onChange(of: activeRowID) { _, newActive in
            if newActive != rowID && settledOffset != 0 {
                closeRow()
            }
        }
        .onChange(of: isDisabled) { _, disabled in
            if disabled && settledOffset != 0 {
                closeRow()
            }
        }
    }

    private func leadingActionButton(_ item: YuriSwipeAction) -> some View {
        let width = max(leadingRevealWidth, min(currentOffset - 6, 148))
        return Button {
            closeRow()
            item.action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                Text(item.title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(item.foreground)
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(item.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.trailing, 6)
    }

    private func trailingActionButton(_ item: YuriSwipeAction) -> some View {
        let stretchedWidth: CGFloat = (allowsFullTrailingSwipe && trailingActions.count == 1)
            ? max(buttonWidth, min(-currentOffset - 8, 168))
            : buttonWidth
        return Button {
            closeRow()
            item.action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 15, weight: .semibold))
                Text(item.title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(item.foreground)
            .frame(width: stretchedWidth)
            .frame(maxHeight: .infinity)
            .background(item.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .local)
            .onChanged { value in
                guard !isDisabled else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if !isHorizontalDragging {
                    // 僅當明顯為水平滑動時才鎖定，避免干擾 ScrollView 垂直捲動
                    guard abs(dx) > abs(dy) * 1.35 else { return }
                    if settledOffset == 0 {
                        if dx > 0 && leadingAction == nil { return }
                        if dx < 0 && trailingActions.isEmpty { return }
                    }
                    isHorizontalDragging = true
                    if activeRowID != rowID {
                        activeRowID = rowID
                    }
                }

                dragDelta = dx
                if leadingAction != nil {
                    let total = settledOffset + dx
                    if total >= leadingFullSwipeThreshold && !didTriggerLeadingHaptic {
                        didTriggerLeadingHaptic = true
                        YuriHaptics.impact(.medium)
                    } else if total < leadingFullSwipeThreshold - 16 {
                        didTriggerLeadingHaptic = false
                    }
                }
                if allowsFullTrailingSwipe, !trailingActions.isEmpty {
                    let total = settledOffset + dx
                    if total <= -trailingFullSwipeThreshold && !didTriggerTrailingHaptic {
                        didTriggerTrailingHaptic = true
                        YuriHaptics.impact(.medium)
                    } else if total > -(trailingFullSwipeThreshold - 16) {
                        didTriggerTrailingHaptic = false
                    }
                }
            }
            .onEnded { value in
                defer {
                    isHorizontalDragging = false
                    didTriggerLeadingHaptic = false
                    didTriggerTrailingHaptic = false
                }
                guard !isDisabled, isHorizontalDragging else { return }

                let projected = settledOffset + value.predictedEndTranslation.width * 0.45
                let actual = settledOffset + value.translation.width

                // 檢查右滑「完整滑動直接觸發」（如待買移入書架、購買檢查加入待買）
                if let leading = leadingAction, actual >= leadingFullSwipeThreshold {
                    closeRow()
                    leading.action()
                    return
                }

                // 檢查左滑「完整滑動直接觸發最後一個按鈕」（如書架清單快速移除）
                if allowsFullTrailingSwipe, let destructive = trailingActions.last, actual <= -trailingFullSwipeThreshold {
                    closeRow()
                    destructive.action()
                    return
                }

                withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                    dragDelta = 0
                    if leadingAction != nil, (actual > leadingRevealWidth * 0.55 || projected > leadingRevealWidth * 0.75) {
                        settledOffset = leadingRevealWidth
                        activeRowID = rowID
                    } else if !trailingActions.isEmpty, (actual < -trailingRevealWidth * 0.42 || projected < -trailingRevealWidth * 0.6) {
                        settledOffset = -trailingRevealWidth
                        activeRowID = rowID
                    } else {
                        settledOffset = 0
                        if activeRowID == rowID {
                            activeRowID = nil
                        }
                    }
                }
            }
    }

    private func closeRow() {
        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
            settledOffset = 0
            dragDelta = 0
        }
        if activeRowID == rowID {
            activeRowID = nil
        }
    }
}

/// 版本角標文字解析器（#4：特裝／首刷限定角標）
enum EditionBadgeFormatter {
    static func shortLabel(for edition: String?, compact: Bool = false) -> String? {
        guard let raw = edition?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let ignored = ["普通版", "一般版", "平裝", "平裝版", "再版", "普版"]
        if ignored.contains(raw) {
            return nil
        }
        if raw.contains("特裝") { return "特裝" }
        if raw.contains("豪華") { return "豪華" }
        if raw.contains("首刷限定") || raw.contains("首刷特") { return compact ? "首限" : "首刷限定" }
        if raw.contains("限定") { return "限定" }
        if raw.contains("首刷") { return "首刷" }
        if raw.contains("簽名") { return "簽名" }
        if raw.contains("特典") { return "特典" }
        if raw.contains("典藏") { return "典藏" }
        if raw.contains("愛藏") { return "愛藏" }
        if raw.contains("完全") { return "完全版" }
        return String(raw.prefix(compact ? 2 : 4))
    }
}

/// 封面右上角低調玫瑰金限定角標（不遮擋書名，也不與左上角批量勾選圈衝突）
struct EditionCornerBadge: View {
    let text: String
    var compact: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: compact ? 8.5 : 9.5, weight: .bold))
            .foregroundStyle(Color(hex: 0x1A1512))
            .padding(.horizontal, compact ? 4.5 : 5.5)
            .padding(.vertical, compact ? 1.5 : 2)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0xF2D3B8), Color(hex: 0xD9A88F)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.45), radius: 2.5, y: 1)
    }
}
