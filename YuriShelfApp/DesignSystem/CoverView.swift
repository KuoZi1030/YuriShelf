import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 4.5 / 5.1：完整封面顯示元件（優先本地快取 → 遠端 URL → 乾淨書名文字佔位封面）。
/// 嚴格固定 2:3 比例，絕不拉伸變形、不造成版面跳動。
struct BookCoverView: View {
    let title: String
    let volume: String
    let coverPath: String?
    let coverURL: String?
    let container: AppGroupContainer
    var cornerRadius: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let localData = loadLocalCover(), let uiImage = UIImage(data: localData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else if let urlStr = coverURL, let url = URL(string: urlStr) {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.18))) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height)
                                .clipped()
                        case .empty, .failure:
                            PlaceholderCoverView(title: title, volume: volume)
                        @unknown default:
                            PlaceholderCoverView(title: title, volume: volume)
                        }
                    }
                } else {
                    PlaceholderCoverView(title: title, volume: volume)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(YuriTheme.border.opacity(0.7), lineWidth: 0.75)
            )
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
    }

    private func loadLocalCover() -> Data? {
        guard let coverPath, !coverPath.isEmpty else { return nil }
        return try? Data(contentsOf: container.coverFileURL(named: coverPath))
    }
}

/// 查無封面時的乾淨「書名文字佔位封面」（無破圖、深暖灰＋細緻玫瑰粉點綴）。
struct PlaceholderCoverView: View {
    let title: String
    let volume: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [YuriTheme.surfaceElevated, YuriTheme.surface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 4) {
                Rectangle()
                    .fill(YuriTheme.accent.opacity(0.55))
                    .frame(width: 18, height: 2)
                    .clipShape(Capsule())
                Text(title.isEmpty ? "未命名" : title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(YuriTheme.textPrimary.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .minimumScaleFactor(0.75)
                if !volume.isEmpty {
                    Text(volume)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(YuriTheme.accent)
                        .lineLimit(1)
                }
            }
            .padding(6)
        }
    }
}
