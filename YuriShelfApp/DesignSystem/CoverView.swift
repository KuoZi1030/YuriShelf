import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 4.5 / 5.1：完整封面顯示元件（優先本地快取 → 記憶體快取＋遠端載入 → 乾淨書名文字佔位封面）。
/// 嚴格固定 2:3 比例，絕不拉伸變形、不造成版面跳動。
struct BookCoverView: View {
    let title: String
    let volume: String
    let coverPath: String?
    let coverURL: String?
    let container: AppGroupContainer
    var cornerRadius: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loadedImage: UIImage?
    @State private var loadedURLString: String?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let localImage = loadLocalCoverImage() {
                    Image(uiImage: localImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else if let remoteImage = cachedOrLoadedImage() {
                    Image(uiImage: remoteImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .transition(.opacity)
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
        .task(id: coverURL) {
            await loadRemoteCoverIfNeeded()
        }
    }

    private func loadLocalCoverImage() -> UIImage? {
        guard let coverPath, !coverPath.isEmpty else { return nil }
        if let cached = CoverImageCache.shared.image(forKey: "local:\(coverPath)") {
            return cached
        }
        guard let data = try? Data(contentsOf: container.coverFileURL(named: coverPath)),
              let img = UIImage(data: data) else {
            return nil
        }
        CoverImageCache.shared.setImage(img, forKey: "local:\(coverPath)")
        return img
    }

    private func cachedOrLoadedImage() -> UIImage? {
        guard let urlStr = coverURL, !urlStr.isEmpty else { return nil }
        if let cached = CoverImageCache.shared.image(forKey: urlStr) {
            return cached
        }
        if loadedURLString == urlStr {
            return loadedImage
        }
        return nil
    }

    private func loadRemoteCoverIfNeeded() async {
        guard coverPath == nil || coverPath?.isEmpty == true,
              let urlStr = coverURL, !urlStr.isEmpty,
              let url = URL(string: urlStr) else {
            return
        }
        if let cached = CoverImageCache.shared.image(forKey: urlStr) {
            loadedImage = cached
            loadedURLString = urlStr
            return
        }
        if let fetched = await CoverImageCache.shared.fetchImage(from: url) {
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                loadedImage = fetched
                loadedURLString = urlStr
            }
        }
    }
}

/// 輕量封面圖片下載與記憶體快取：
/// - 支援金石堂 `application/octet-stream` JPEG 與墊腳石 WebP 封面解碼
/// - 附帶瀏覽器 User-Agent 避免台灣書店 CDN 擋圖，並避免捲動閃爍
final class CoverImageCache: @unchecked Sendable {
    static let shared = CoverImageCache()

    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 250
        return c
    }()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 18
        config.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 120 * 1024 * 1024)
        return URLSession(configuration: config)
    }()

    func image(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func setImage(_ image: UIImage, forKey key: String) {
        cache.setObject(image, forKey: key as NSString)
    }

    func removeImage(forKey key: String) {
        cache.removeObject(forKey: key as NSString)
    }

    /// 清除記憶體與 URLCache 遠端圖片快取（保留本機手動上傳封面）。
    func clearRemoteCache() {
        cache.removeAllObjects()
        session.configuration.urlCache?.removeAllCachedResponses()
    }

    /// 目前 URLCache 遠端封面磁碟快取估算容量（bytes）。
    func remoteDiskCacheBytes() -> Int {
        session.configuration.urlCache?.currentDiskUsage ?? 0
    }

    func fetchImage(from url: URL) async -> UIImage? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            return nil
        }
        let key = url.absoluteString
        if let existing = image(forKey: key) {
            return existing
        }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("image/webp,image/jpeg,image/png,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        if url.host?.contains("kingstone.com.tw") == true {
            request.setValue("https://www.kingstone.com.tw/", forHTTPHeaderField: "Referer")
        }

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              !data.isEmpty,
              data.count <= 15 * 1024 * 1024,
              let uiImage = UIImage(data: data) else {
            return nil
        }

        setImage(uiImage, forKey: key)
        return uiImage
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
