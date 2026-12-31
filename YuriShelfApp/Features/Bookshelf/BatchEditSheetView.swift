import SwiftUI
import UIKit
import YuriShelfCore

/// 批量編輯面板：
/// - 僅套用使用者有選／有填／標記清除的欄位，其餘欄位維持原值不清空。
/// - 每個欄位提供「清除」選項。
/// - 套用成功後清空勾選並留在批量模式，即時更新系列分組與集數排序。
struct BatchEditSheetView: View {
    private enum KindSelection: String, CaseIterable {
        case unchanged = "不變更"
        case manga = "漫畫"
        case novel = "小說"
        case clear = "清除類型"
    }

    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var kindSelection: KindSelection = .unchanged

    @State private var publisherText = ""
    @State private var clearPublisher = false

    @State private var authorText = ""
    @State private var clearAuthor = false

    @State private var seriesText = ""
    @State private var clearSeries = false

    @State private var editionText = ""
    @State private var clearEdition = false

    @State private var priceText = ""
    @State private var clearPrice = false

    private var builtPatch: BatchEditPatch {
        let kindPatch: BatchFieldPatch<BookKind> = switch kindSelection {
        case .unchanged: .unchanged
        case .manga: .set(.manga)
        case .novel: .set(.novel)
        case .clear: .clear
        }

        let publisherTrimmed = publisherText.trimmingCharacters(in: .whitespacesAndNewlines)
        let publisherPatch: BatchFieldPatch<String> = clearPublisher
            ? .clear
            : (publisherTrimmed.isEmpty ? .unchanged : .set(publisherTrimmed))

        let authorTrimmed = authorText.trimmingCharacters(in: .whitespacesAndNewlines)
        let authorPatch: BatchFieldPatch<String> = clearAuthor
            ? .clear
            : (authorTrimmed.isEmpty ? .unchanged : .set(authorTrimmed))

        let seriesTrimmed = seriesText.trimmingCharacters(in: .whitespacesAndNewlines)
        let seriesPatch: BatchFieldPatch<String> = clearSeries
            ? .clear
            : (seriesTrimmed.isEmpty ? .unchanged : .set(seriesTrimmed))

        let editionTrimmed = editionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let editionPatch: BatchFieldPatch<String> = clearEdition
            ? .clear
            : (editionTrimmed.isEmpty ? .unchanged : .set(editionTrimmed))

        let priceDigits = priceText.filter(\.isNumber)
        let pricePatch: BatchFieldPatch<Int> = {
            if clearPrice { return .clear }
            if let value = Int(priceDigits), value > 0 { return .set(value) }
            return .unchanged
        }()

        return BatchEditPatch(
            kind: kindPatch,
            publisher: publisherPatch,
            author: authorPatch,
            series: seriesPatch,
            edition: editionPatch,
            price: pricePatch
        )
    }

    private var canApply: Bool {
        !env.selectedBookIDs.isEmpty && builtPatch.hasAnyChange
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("僅會套用有設定或標記清除的欄位，未變更欄位維持原值。")
                            .font(.caption)
                            .foregroundStyle(YuriTheme.textSecondary)

                        // 類型選擇（不變更 / 漫畫 / 小說 / 清除類型）
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Text("類型")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(YuriTheme.textSecondary)
                                if kindSelection == .clear {
                                    YuriPillTag(text: "將清除", color: YuriTheme.danger, background: YuriTheme.danger.opacity(0.16))
                                } else if kindSelection != .unchanged {
                                    YuriPillTag(text: "將修改")
                                }
                            }

                            HStack(spacing: 6) {
                                ForEach(KindSelection.allCases, id: \.self) { option in
                                    let isSelected = (kindSelection == option)
                                    Button {
                                        withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                                            kindSelection = option
                                        }
                                    } label: {
                                        Text(option.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                            .foregroundStyle(kindForeground(option: option, isSelected: isSelected))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .padding(.horizontal, 4)
                                            .background(kindBackground(option: option, isSelected: isSelected), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .strokeBorder(kindBorder(option: option, isSelected: isSelected), lineWidth: 0.75)
                                            )
                                    }
                                    .buttonStyle(YuriPressButtonStyle(scale: 0.97))
                                }
                            }
                        }

                        batchTextField(
                            label: "出版社",
                            placeholder: "保持原值（例：東立、台灣角川）",
                            text: $publisherText,
                            isClearing: $clearPublisher
                        )

                        batchTextField(
                            label: "作者",
                            placeholder: "保持原值（例：塀）",
                            text: $authorText,
                            isClearing: $clearAuthor
                        )

                        batchTextField(
                            label: "系列",
                            placeholder: "保持原值（修改後會即時重新分組）",
                            text: $seriesText,
                            isClearing: $clearSeries
                        )

                        batchTextField(
                            label: "版本",
                            placeholder: "保持原值（例：首刷限定版）",
                            text: $editionText,
                            isClearing: $clearEdition
                        )

                        batchTextField(
                            label: "定價 (NT$)",
                            placeholder: "保持原值（例：150）",
                            text: $priceText,
                            isClearing: $clearPrice,
                            keyboard: .numberPad
                        )
                    }
                    .padding(16)
                }

                // 底部固定套用按鈕
                VStack(spacing: 0) {
                    Rectangle().fill(YuriTheme.border.opacity(0.7)).frame(height: 0.5)
                    Button {
                        applyChanges()
                    } label: {
                        Text("套用至已選的 \(env.selectedBookIDs.count) 本書")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(canApply ? YuriTheme.background : YuriTheme.textTertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(canApply ? YuriTheme.accent : YuriTheme.surfaceElevated, in: Capsule())
                    }
                    .buttonStyle(YuriPressButtonStyle())
                    .disabled(!canApply)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background(YuriTheme.background)
            }
            .background(YuriTheme.background)
            .navigationTitle("批量編輯（已選 \(env.selectedBookIDs.count) 本）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(YuriTheme.textSecondary)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func kindForeground(option: KindSelection, isSelected: Bool) -> Color {
        guard isSelected else { return YuriTheme.textSecondary }
        switch option {
        case .unchanged: return YuriTheme.background
        case .manga, .novel: return YuriTheme.background
        case .clear: return YuriTheme.danger
        }
    }

    private func kindBackground(option: KindSelection, isSelected: Bool) -> Color {
        guard isSelected else { return YuriTheme.surface }
        switch option {
        case .unchanged: return YuriTheme.textPrimary
        case .manga, .novel: return YuriTheme.accent
        case .clear: return YuriTheme.danger.opacity(0.18)
        }
    }

    private func kindBorder(option: KindSelection, isSelected: Bool) -> Color {
        guard isSelected else { return YuriTheme.border }
        switch option {
        case .unchanged: return YuriTheme.textPrimary
        case .manga, .novel: return YuriTheme.accent
        case .clear: return YuriTheme.danger.opacity(0.6)
        }
    }

    private func batchTextField(
        label: String,
        placeholder: String,
        text: Binding<String>,
        isClearing: Binding<Bool>,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        let hasTyped = !text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(YuriTheme.textSecondary)

                if isClearing.wrappedValue {
                    YuriPillTag(text: "將清除", color: YuriTheme.danger, background: YuriTheme.danger.opacity(0.16))
                } else if hasTyped {
                    YuriPillTag(text: "將修改")
                }

                Spacer()
            }

            HStack(spacing: 8) {
                if isClearing.wrappedValue {
                    Text("將清除此欄位")
                        .font(.subheadline)
                        .foregroundStyle(YuriTheme.danger.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(11)
                        .background(YuriTheme.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(YuriTheme.danger.opacity(0.4), lineWidth: 0.75)
                        )
                } else {
                    TextField(placeholder, text: text)
                        .keyboardType(keyboard)
                        .font(.subheadline)
                        .foregroundStyle(YuriTheme.textPrimary)
                        .padding(11)
                        .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(hasTyped ? YuriTheme.accentBorder : YuriTheme.border.opacity(0.7), lineWidth: 0.75)
                        )
                }

                Button {
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        isClearing.wrappedValue.toggle()
                        if isClearing.wrappedValue {
                            text.wrappedValue = ""
                        }
                    }
                } label: {
                    Text(isClearing.wrappedValue ? "還原" : "清除")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isClearing.wrappedValue ? YuriTheme.textPrimary : YuriTheme.danger)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(
                            isClearing.wrappedValue ? YuriTheme.surfaceElevated : YuriTheme.danger.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isClearing.wrappedValue ? YuriTheme.border : YuriTheme.danger.opacity(0.35), lineWidth: 0.75)
                        )
                }
                .buttonStyle(YuriPressButtonStyle(scale: 0.96))
                .fixedSize()
            }
        }
    }

    private func applyChanges() {
        let patch = builtPatch
        guard patch.hasAnyChange else { return }
        let result = env.applyBatchEdit(patch)
        if result.isFullSuccess {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        dismiss()
    }
}
