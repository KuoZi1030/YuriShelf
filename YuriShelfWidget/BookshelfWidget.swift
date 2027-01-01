import ImageIO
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

/// P3 升級版主畫面小工具：
/// - 完整支援深色（經典暖炭灰）與淺色（溫潤奶油書房）外觀自動切換。
/// - 支援小尺寸（總本數＋最新 1 封）、中尺寸（總本數＋近期 3 封）、大尺寸（總本數＋近期 6 封書牆）。
/// - 使用 ImageIO 降採樣解碼封面，確保大尺寸 6 封仍遠低於 WidgetKit 30MB 記憶體限制。
struct BookshelfWidgetEntryView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetFamily) private var family

    let entry: BookshelfWidgetEntry

    private var bgColor: Color {
        colorScheme == .dark
            ? Color(red: 0.078, green: 0.071, blue: 0.067) // #141211
            : Color(red: 0.969, green: 0.949, blue: 0.922) // #F7F2EB
    }

    private var cardColor: Color {
        colorScheme == .dark
            ? Color(red: 0.118, green: 0.106, blue: 0.098) // #1E1B19
            : Color.white
    }

    private var borderColor: Color {
        colorScheme == .dark
            ? Color(red: 0.212, green: 0.188, blue: 0.173) // #36302C
            : Color(red: 0.886, green: 0.847, blue: 0.800) // #E2D8CC
    }

    private var textPrimary: Color {
        colorScheme == .dark
            ? Color(red: 0.961, green: 0.941, blue: 0.910) // #F5F0E8
            : Color(red: 0.141, green: 0.118, blue: 0.106) // #241E1B
    }

    private var textSecondary: Color {
        colorScheme == .dark
            ? Color(red: 0.671, green: 0.631, blue: 0.600) // #ABA199
            : Color(red: 0.416, green: 0.373, blue: 0.345) // #6A5F58
    }

    private var accentRose: Color {
        colorScheme == .dark
            ? Color(red: 0.788, green: 0.549, blue: 0.608) // #C98C9B
            : Color(red: 0.722, green: 0.435, blue: 0.510) // #B86F82
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallLayout
            case .systemLarge:
                largeLayout
            default:
                mediumLayout
            }
        }
        .containerBackground(for: .widget) {
            bgColor
        }
    }

    // MARK: - Small Widget (Total Count + Latest Cover)

    private var smallLayout: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Capsule()
                    .fill(accentRose)
                    .frame(width: 18, height: 2.5)
                Text("我的書架")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(entry.snapshot.totalCount)")
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(textPrimary)
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                    Text("本")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(textSecondary)
                }
                if let latest = entry.snapshot.recentBooks.first {
                    Text(latest.volume.isEmpty ? latest.title : "\(latest.title) \(latest.volume)")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(textSecondary)
                        .lineLimit(2)
                } else {
                    Text("尚未加入書籍")
                        .font(.system(size: 9.5))
                        .foregroundStyle(textSecondary.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            GeometryReader { geo in
                let heightBound = geo.size.height * (2.0 / 3.0)
                let coverWidth = floor(max(36, min(geo.size.width, heightBound)))
                let coverHeight = floor(coverWidth * 1.5)
                slotView(at: 0, width: coverWidth, height: coverHeight, cornerRadius: 7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
            .frame(width: 68)
        }
        .padding(12)
    }

    // MARK: - Medium Widget (Total Count + 3 Recent Covers)

    private var mediumLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            widgetHeader(fontSize: 18)

            GeometryReader { geo in
                let spacing: CGFloat = 10
                let widthBound = (geo.size.width - spacing * 2) / 3.0
                let heightBound = geo.size.height * (2.0 / 3.0)
                let coverWidth = floor(max(12, min(widthBound, heightBound)))
                let coverHeight = floor(coverWidth * 1.5)

                HStack(spacing: spacing) {
                    ForEach(0..<3, id: \.self) { index in
                        slotView(at: index, width: coverWidth, height: coverHeight, cornerRadius: 7)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(14)
    }

    // MARK: - Large Widget (Total Count + 2×3 Recent Cover Wall)

    private var largeLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            widgetHeader(fontSize: 22)

            Rectangle()
                .fill(accentRose.opacity(0.32))
                .frame(height: 1)

            GeometryReader { geo in
                let hSpacing: CGFloat = 10
                let vSpacing: CGFloat = 10
                let captionHeight: CGFloat = 14
                let widthBound = (geo.size.width - hSpacing * 2) / 3.0
                let rowHeight = (geo.size.height - vSpacing) / 2.0
                let heightBound = max(12, (rowHeight - captionHeight - 4) * (2.0 / 3.0))
                let coverWidth = floor(max(24, min(widthBound, heightBound)))
                let coverHeight = floor(coverWidth * 1.5)

                VStack(spacing: vSpacing) {
                    ForEach(0..<2, id: \.self) { row in
                        HStack(spacing: hSpacing) {
                            ForEach(0..<3, id: \.self) { col in
                                let idx = row * 3 + col
                                VStack(spacing: 4) {
                                    slotView(at: idx, width: coverWidth, height: coverHeight, cornerRadius: 7)
                                    Text(captionForSlot(idx))
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(idx < entry.snapshot.recentBooks.count ? textSecondary : Color.clear)
                                        .lineLimit(1)
                                        .frame(width: coverWidth, height: captionHeight, alignment: .center)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(15)
    }

    private func widgetHeader(fontSize: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            HStack(spacing: 5) {
                Capsule()
                    .fill(accentRose)
                    .frame(width: 3, height: 12)
                Text("我的書架")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(textSecondary)
            }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(entry.snapshot.totalCount)")
                    .font(.system(size: fontSize, weight: .bold, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(textPrimary)
                Text("本")
                    .font(.caption2)
                    .foregroundStyle(textSecondary)
            }
        }
    }

    private func captionForSlot(_ index: Int) -> String {
        guard index < entry.snapshot.recentBooks.count else { return " " }
        let book = entry.snapshot.recentBooks[index]
        return book.volume.isEmpty ? book.title : "\(book.title) \(book.volume)"
    }

    @ViewBuilder
    private func slotView(at index: Int, width: CGFloat, height: CGFloat, cornerRadius: CGFloat) -> some View {
        if index < entry.snapshot.recentBooks.count {
            let book = entry.snapshot.recentBooks[index]
            ZStack {
                if let filename = book.coverFilename,
                   let uiImage = loadDownsampledCover(named: filename, maxPixelSize: max(220, height * 2.5)) {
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
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 3, y: 1.5)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(cardColor.opacity(colorScheme == .dark ? 0.55 : 0.75))
                .frame(width: width, height: height)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(borderColor.opacity(0.6), style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                )
        }
    }

    private func loadDownsampledCover(named filename: String, maxPixelSize: CGFloat) -> UIImage? {
        let url = entry.container.coverFileURL(named: filename)
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
            return UIImage(cgImage: cgImage)
        }
        return nil
    }
}

struct BookshelfWidget: Widget {
    let kind: String = "YuriShelfBookshelfWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BookshelfWidgetProvider()) { entry in
            BookshelfWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("我的書架")
        .description("顯示書架總本數與近期加入的書封（支援小／中／大尺寸與深淺色）。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct YuriShelfWidgetBundle: WidgetBundle {
    var body: some Widget {
        BookshelfWidget()
    }
}
