import SwiftUI
import UIKit
import WidgetKit
import YuriShelfCore

struct BookshelfWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetShelfSnapshot
    let container: AppGroupContainer
}

struct BookshelfWidgetProvider: TimelineProvider {
    private let container = AppGroupContainer()

    func placeholder(in context: Context) -> BookshelfWidgetEntry {
        BookshelfWidgetEntry(date: Date(), snapshot: .empty, container: container)
    }

    func getSnapshot(in context: Context, completion: @escaping (BookshelfWidgetEntry) -> Void) {
        let snapshot = BookRepository.loadWidgetSnapshot(container: container)
        completion(BookshelfWidgetEntry(date: Date(), snapshot: snapshot, container: container))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BookshelfWidgetEntry>) -> Void) {
        let snapshot = BookRepository.loadWidgetSnapshot(container: container)
        let entry = BookshelfWidgetEntry(date: Date(), snapshot: snapshot, container: container)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

/// 規格 5.6 主畫面小工具：
/// - 僅顯示「我的書架」、總本數、最近 3 張封面。
/// - 固定 3 個 2:3 比例封面位置，依容器寬高較緊者計算尺寸；載入／空狀態／新增後版面不跳動、封面不拉伸變形。
/// - 無按鈕、無搜尋列、無工具列；點擊直接開啟書庫。
struct BookshelfWidgetEntryView: View {
    let entry: BookshelfWidgetEntry

    private let bgColor = Color(red: 0.102, green: 0.090, blue: 0.094)       // #1A1718
    private let cardColor = Color(red: 0.145, green: 0.129, blue: 0.133)     // #252122
    private let borderColor = Color(red: 0.239, green: 0.208, blue: 0.216)   // #3D3537
    private let textPrimary = Color(red: 0.965, green: 0.937, blue: 0.918)   // #F6EFEA
    private let textSecondary = Color(red: 0.710, green: 0.667, blue: 0.643) // #B5AAA4
    private let accentRose = Color(red: 0.847, green: 0.549, blue: 0.604)    // #D88C9A

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("我的書架")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(textPrimary)
                Spacer()
                Text("\(entry.snapshot.totalCount) 本")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(accentRose)
            }

            // 固定 3 個 2:3 封面位置，依容器寬高較緊者精確計算尺寸，絕不拉伸或跳動
            GeometryReader { geo in
                let spacing: CGFloat = 10
                let widthBound = (geo.size.width - spacing * 2) / 3.0
                let heightBound = geo.size.height * (2.0 / 3.0)
                let coverWidth = floor(max(12, min(widthBound, heightBound)))
                let coverHeight = floor(coverWidth * 1.5)

                HStack(spacing: spacing) {
                    ForEach(0..<3, id: \.self) { index in
                        slotView(at: index, width: coverWidth, height: coverHeight)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(14)
        .containerBackground(for: .widget) {
            bgColor
        }
    }

    @ViewBuilder
    private func slotView(at index: Int, width: CGFloat, height: CGFloat) -> some View {
        if index < entry.snapshot.recentBooks.count {
            let book = entry.snapshot.recentBooks[index]
            ZStack {
                if let filename = book.coverFilename,
                   let data = try? Data(contentsOf: entry.container.coverFileURL(named: filename)),
                   let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: height)
                        .clipped()
                } else {
                    VStack(spacing: 3) {
                        Capsule()
                            .fill(accentRose.opacity(0.6))
                            .frame(width: 14, height: 2)
                        Text(book.title)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(textPrimary)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                        if !book.volume.isEmpty {
                            Text(book.volume)
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(accentRose)
                                .lineLimit(1)
                        }
                    }
                    .padding(4)
                    .frame(width: width, height: height)
                    .background(cardColor)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.75)
            )
        } else {
            // 空槽位同樣維持精確 2:3 佔位框，確保載入／空狀態／新增後版面不跳動
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(cardColor.opacity(0.55))
                .frame(width: width, height: height)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(borderColor.opacity(0.5), style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                )
        }
    }
}

struct BookshelfWidget: Widget {
    let kind: String = "YuriShelfBookshelfWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BookshelfWidgetProvider()) { entry in
            BookshelfWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("我的書架")
        .description("顯示書架總本數與最近加入的 3 本書封面。")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct YuriShelfWidgetBundle: WidgetBundle {
    var body: some Widget {
        BookshelfWidget()
    }
}
