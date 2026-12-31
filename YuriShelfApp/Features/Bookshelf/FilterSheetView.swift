import SwiftUI
import YuriShelfCore

/// 規格 5.1 多選篩選面板：作者（截斷合併）、出版社、系列、類型（小說／漫畫），附動態本數與「清除全部」。
struct FilterSheetView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let options = env.filterOptions
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !options.kinds.isEmpty {
                        filterSection(title: "類型") {
                            chipGrid(options: options.kinds, selection: env.filterCriteria.selectedKinds) { kind in
                                toggle(kind, in: &env.filterCriteria.selectedKinds)
                            }
                        }
                    }

                    if !options.series.isEmpty {
                        filterSection(title: "系列") {
                            chipGrid(options: options.series, selection: env.filterCriteria.selectedSeriesKeys) { key in
                                toggle(key, in: &env.filterCriteria.selectedSeriesKeys)
                            }
                        }
                    }

                    if !options.authors.isEmpty {
                        filterSection(title: "作者") {
                            chipGrid(options: options.authors, selection: env.filterCriteria.selectedAuthors) { author in
                                toggle(author, in: &env.filterCriteria.selectedAuthors)
                            }
                        }
                    }

                    if !options.publishers.isEmpty {
                        filterSection(title: "出版社") {
                            chipGrid(options: options.publishers, selection: env.filterCriteria.selectedPublishers) { pub in
                                toggle(pub, in: &env.filterCriteria.selectedPublishers)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(YuriTheme.background)
            .navigationTitle("篩選（符合 \(env.filteredBooks.count) 本）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if env.filterCriteria.hasActiveFilters {
                        Button("清除全部") {
                            withAnimation(YuriTheme.standardAnimation(reduceMotion: reduceMotion)) {
                                env.filterCriteria.clearFilters()
                            }
                        }
                        .foregroundStyle(YuriTheme.accent)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(YuriTheme.accent)
                }
            }
        }
        .preferredColorScheme(env.appearanceMode.colorScheme)
        .tint(YuriTheme.accent)
    }

    private func filterSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(YuriTheme.textSecondary)
            content()
        }
    }

    private func chipGrid<T: Hashable & Sendable>(
        options: [FilterOption<T>],
        selection: Set<T>,
        onToggle: @escaping (T) -> Void
    ) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(options) { option in
                let isSelected = selection.contains(option.value)
                Button {
                    withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                        onToggle(option.value)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(option.label)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text("\(option.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(isSelected ? YuriTheme.onAccent.opacity(0.85) : YuriTheme.textTertiary)
                    }
                    .foregroundStyle(isSelected ? YuriTheme.onAccent : YuriTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        isSelected ? YuriTheme.accent : YuriTheme.surface,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(isSelected ? YuriTheme.accent : YuriTheme.border, lineWidth: 0.75)
                    )
                }
            }
        }
    }

    private func toggle<T: Hashable>(_ value: T, in set: inout Set<T>) {
        if set.contains(value) {
            set.remove(value)
        } else {
            set.insert(value)
        }
    }
}
