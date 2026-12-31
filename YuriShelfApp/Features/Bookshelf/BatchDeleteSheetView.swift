import SwiftUI
import UIKit
import YuriShelfCore

/// 批量刪除確認面板：
/// - 依系列＋集數由小到大列出待刪除書名清單（如「上伊那牡丹，醉姿如百合 1、2、3、4」）。
/// - 取消不刪除且保留勾選狀態；確認刪除後自動離開批量模式並即時更新總本數與分組。
struct BatchDeleteSheetView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    private var targets: [Book] {
        env.selectedBooks
    }

    private var summaryLines: [BatchDeleteSummaryLine] {
        BatchDeleteSummaryFormatter.summarize(targets)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.body)
                                .foregroundStyle(YuriTheme.danger)
                                .padding(.top, 1)

                            Text("確定要從書架刪除以下 \(targets.count) 本書？此操作無法復原。")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(YuriTheme.danger.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(YuriTheme.danger.opacity(0.35), lineWidth: 0.75)
                        )

                        VStack(spacing: 8) {
                            ForEach(summaryLines) { line in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(line.displayLine)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(YuriTheme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .fixedSize(horizontal: false, vertical: true)

                                    Text("\(line.bookCount) 本")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(YuriTheme.textSecondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(YuriTheme.surfaceElevated, in: Capsule())
                                        .fixedSize()
                                }
                                .padding(12)
                                .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75)
                                )
                            }
                        }
                    }
                    .padding(16)
                }

                VStack(spacing: 0) {
                    Rectangle().fill(YuriTheme.border.opacity(0.7)).frame(height: 0.5)
                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Text("取消")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(YuriTheme.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(YuriTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(YuriPressButtonStyle())

                        Button(role: .destructive) {
                            let result = env.applyBatchDelete()
                            if result.isFullSuccess {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } else {
                                UINotificationFeedbackGenerator().notificationOccurred(.error)
                            }
                            dismiss()
                        } label: {
                            Text("確認刪除（\(targets.count) 本）")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(YuriTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .padding(.horizontal, 8)
                                .background(YuriTheme.danger, in: Capsule())
                        }
                        .buttonStyle(YuriPressButtonStyle())
                        .disabled(targets.isEmpty)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background(YuriTheme.background)
            }
            .background(YuriTheme.background)
            .navigationTitle("批量刪除確認")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}
