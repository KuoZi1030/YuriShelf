import SwiftUI
import UIKit
import YuriShelfCore

/// 方案 A：純 SwiftUI 2.5D 立體書盒圓環旋轉書架（高銳利度 Retina 文字＋原生 BookCoverView 快取共用）。
/// - 可隨時從舞台右上角與方案 B（SceneKit 真 3D）一鍵切換比較。
/// - 支援重複填充（墊底無縫輪迴）與邊界停駐、焦點上浮、批量勾選與系統減少動態效果。
struct SwiftUIRotatingShelfView: View {
    let books: [Book]
    @Binding var activeIndex: Int
    let repeatFill: Bool
    let container: AppGroupContainer
    let isBatchMode: Bool
    let selectedBookIDs: Set<UUID>
    let reduceMotion: Bool
    let onTapActiveBook: (Book) -> Void

    @State private var dragStepOffset: Double = 0
    @State private var isHorizontalDragging = false

    private let maxRingSeats = 10

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let slots = RotatingShelfLayoutMath.visibleSlots(
                totalCount: books.count,
                activeIndex: activeIndex,
                maxRingSeats: maxRingSeats,
                repeatFill: repeatFill
            )
            let stepAngle = (2.0 * Double.pi) / Double(maxRingSeats)
            let rx = min(width * 0.43, 170)
            let ry: Double = 22

            // 依目前即時角度計算深度並做畫家演算法排序（遠處先畫、正中央焦點最後畫）
            let renderedSlots = slots.map { slot -> (slot: RotatingShelfSlot, angle: Double, depth: Double) in
                let angle = (Double(slot.slotOffset) - dragStepOffset) * stepAngle
                return (slot, angle, cos(angle))
            }.sorted { $0.depth < $1.depth }

            ZStack {
                ForEach(renderedSlots, id: \.slot.id) { entry in
                    if entry.slot.bookIndex < books.count {
                        let book = books[entry.slot.bookIndex]
                        let depth = entry.depth // -1 (背面) ... +1 (正前焦點)
                        let frontness = max(0.0, depth)
                        let focusLift = pow(frontness, 7.0) * 38.0
                        let xOffset = sin(entry.angle) * Double(rx)
                        let yOffset = -depth * ry - focusLift + 16
                        let scale = 0.72 + 0.30 * ((depth + 1.0) * 0.5)
                        let opacity = 0.36 + 0.64 * ((depth + 1.0) * 0.5)

                        SwiftUIArchivalBookSlab(
                            book: book,
                            displayNumber: entry.slot.displayNumber,
                            archiveCode: entry.slot.archiveCode,
                            container: container,
                            isActive: entry.slot.isActive && abs(dragStepOffset) < 0.35,
                            isBatchMode: isBatchMode,
                            isSelected: selectedBookIDs.contains(book.id)
                        )
                        .scaleEffect(scale)
                        .opacity(opacity)
                        .offset(x: xOffset, y: yOffset)
                        .zIndex(depth * 100 + (entry.slot.isActive ? 20 : 0))
                        .onTapGesture {
                            if entry.slot.isActive {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onTapActiveBook(book)
                            } else {
                                UISelectionFeedbackGenerator().selectionChanged()
                                withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                                    activeIndex = entry.slot.bookIndex
                                }
                            }
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .highPriorityGesture(horizontalDragGesture)
        }
    }

    private var horizontalDragGesture: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .local)
            .onChanged { value in
                // 嚴格判別水平主導位移，避免搶走外層 ScrollView 的垂直捲動
                if !isHorizontalDragging {
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.15 else {
                        return
                    }
                    isHorizontalDragging = true
                }

                let count = books.count
                guard count > 0 else { return }
                var rawSteps = -Double(value.translation.width) / 68.0
                if !repeatFill {
                    let safe = RotatingShelfLayoutMath.clampedIndex(activeIndex, count: count)
                    if safe == 0 && rawSteps < 0 {
                        rawSteps *= 0.22
                    } else if safe == count - 1 && rawSteps > 0 {
                        rawSteps *= 0.22
                    }
                }
                dragStepOffset = max(-2.4, min(2.4, rawSteps))
            }
            .onEnded { value in
                guard isHorizontalDragging else { return }
                isHorizontalDragging = false

                let count = books.count
                guard count > 0 else {
                    dragStepOffset = 0
                    return
                }
                let predictedExtra = -Double(value.predictedEndTranslation.width - value.translation.width) / 140.0
                let projected = dragStepOffset + predictedExtra
                var delta = Int(projected.rounded())
                if delta == 0 && abs(projected) > 0.28 {
                    delta = projected > 0 ? 1 : -1
                }
                delta = max(-3, min(3, delta))

                let current = RotatingShelfLayoutMath.clampedIndex(activeIndex, count: count)
                let next = repeatFill
                    ? RotatingShelfLayoutMath.wrappedIndex(current + delta, count: count)
                    : RotatingShelfLayoutMath.clampedIndex(current + delta, count: count)

                if next != current {
                    // 先無動畫補償位移差並切換索引，維持實體位置連續，再以彈簧動畫滑回正中央
                    UISelectionFeedbackGenerator().selectionChanged()
                    dragStepOffset -= Double(delta)
                    activeIndex = next
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        dragStepOffset = 0
                    }
                } else {
                    withAnimation(YuriTheme.springAnimation(reduceMotion: reduceMotion)) {
                        dragStepOffset = 0
                    }
                }
            }
    }
}

// MARK: - Archival Isometric Book Slab (Left Spine + Angled Right Cover)

private struct SwiftUIArchivalBookSlab: View {
    let book: Book
    let displayNumber: String
    let archiveCode: String
    let container: AppGroupContainer
    let isActive: Bool
    let isBatchMode: Bool
    let isSelected: Bool

    private var highlightBorder: Color {
        (isSelected || isActive) ? YuriTheme.accent : YuriTheme.border
    }

    var body: some View {
        HStack(spacing: 0) {
            // 左側直排書脊
            VStack(spacing: 6) {
                Text(displayNumber)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isActive ? YuriTheme.accent : YuriTheme.textSecondary)
                    .padding(.top, 8)

                Spacer(minLength: 4)

                verticalSpineTitle(book.displayTitleWithVolume)

                Spacer(minLength: 4)

                Circle()
                    .fill(isSelected ? YuriTheme.accent : Color.clear)
                    .overlay(
                        Circle().strokeBorder(
                            (isActive || isSelected) ? YuriTheme.accent : YuriTheme.textTertiary,
                            lineWidth: 1.2
                        )
                    )
                    .frame(width: 7, height: 7)
                    .padding(.bottom, 8)
            }
            .frame(width: 26, height: 196)
            .background(Color(hex: 0x181513))
            .overlay(
                Rectangle()
                    .strokeBorder(highlightBorder.opacity(isActive ? 0.9 : 0.65), lineWidth: 0.9)
            )
            .rotation3DEffect(.degrees(16), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.45)

            // 右側檔案館封面框（微傾斜 3D 透視）
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(archiveCode)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isActive ? YuriTheme.textPrimary : YuriTheme.textSecondary)
                    Spacer(minLength: 2)
                    if book.kind.isKnown {
                        Text(book.kind.displayName)
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(YuriTheme.accent)
                    }
                }

                BookCoverView(
                    title: book.title,
                    volume: book.volume,
                    coverPath: book.coverPath,
                    coverURL: book.coverURL,
                    container: container,
                    cornerRadius: 4
                )
                .frame(width: 98, height: 147)
                .overlay(alignment: .topLeading) {
                    if isBatchMode {
                        ZStack {
                            Circle()
                                .fill(isSelected ? YuriTheme.accent : Color.black.opacity(0.55))
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Circle()
                                    .strokeBorder(YuriTheme.textPrimary.opacity(0.9), lineWidth: 1.2)
                            }
                        }
                        .frame(width: 18, height: 18)
                        .padding(4)
                    }
                }

                Text(footerLabel)
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(YuriTheme.textTertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(width: 114, height: 196)
            .background(YuriTheme.surface)
            .overlay(
                Rectangle()
                    .strokeBorder(highlightBorder.opacity(isActive ? 0.95 : 0.7), lineWidth: isActive ? 1.2 : 0.9)
            )
            .rotation3DEffect(.degrees(-28), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
        }
        .shadow(
            color: Color.black.opacity(isActive ? 0.62 : 0.35),
            radius: isActive ? 14 : 6,
            x: 0,
            y: isActive ? 10 : 4
        )
    }

    private var footerLabel: String {
        if !book.isbn.isEmpty { return book.isbn }
        if !book.volume.isEmpty { return "VOL. \(book.volume)" }
        return "YURI ARCHIVE"
    }

    private func verticalSpineTitle(_ text: String) -> some View {
        let maxChars = 11
        var chars = Array(text)
        if chars.count > maxChars {
            chars = Array(chars.prefix(maxChars - 1)) + ["⋮"]
        }
        return VStack(spacing: 1) {
            ForEach(Array(chars.enumerated()), id: \.offset) { _, ch in
                Text(String(ch))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isActive ? YuriTheme.textPrimary : YuriTheme.textPrimary.opacity(0.82))
                    .lineLimit(1)
            }
        }
    }
}
