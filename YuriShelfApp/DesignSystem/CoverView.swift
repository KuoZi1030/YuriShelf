import ImageIO
import SwiftUI
import UIKit
import YuriShelfCore

/// 規格 4.5 / 5.1 ＋ P2：非同步縮圖降採樣封面顯示元件
/// - 優先命中記憶體縮圖快取（零閃爍）→ 背景執行緒 ImageIO 降採樣解碼本機檔 → 遠端下載快取 → 乾淨書名佔位封面。
/// - 嚴格固定 2:3 比例，絕不拉伸變形、不卡住主執行緒捲動。
struct BookCoverView: View {
    let title: String
    let volume: String
    let coverPath: String?
    let coverURL: String?
    let container: AppGroupContainer
    var cornerRadius: CGFloat = 8
    /// P2：縮圖最大像素邊長（書架預設 360px 省記憶體，詳情頁可傳 900px 呈現高畫質大封）。
    var maxThumbnailPixelSize: CGFloat = 360

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var decodedImage: UIImage?
    @State private var decodedKey: String?

    private var sizeTier: Int {
        Int(max(180, maxThumbnailPixelSize).rounded())
    }

    private var localCacheKey: String? {
        guard let coverPath, !coverPath.isEmpty else { return nil }
        return CoverImageCache.localKey(for: coverPath, pixelSize: sizeTier)
    }

    private var activeTaskKey: String {
        "\(coverPath ?? "")|\(coverURL ?? "")|\(sizeTier)"
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let img = immediateCachedImage() {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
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
        .task(id: activeTaskKey) {
            await loadCoverAsyncIfNeeded()
        }
    }

    private func immediateCachedImage() -> UIImage? {
        if let localKey = localCacheKey {
            if let cached = CoverImageCache.shared.image(forKey: localKey) {
                return cached
            }
            if decodedKey == localKey, let decodedImage {
                return decodedImage
            }
            return nil
        }
        if let urlStr = coverURL, !urlStr.isEmpty {
            if let cached = CoverImageCache.shared.image(forKey: urlStr) {
                return cached
            }
            if decodedKey == urlStr, let decodedImage {
                return decodedImage
            }
        }
        return nil
    }

    private func loadCoverAsyncIfNeeded() async {
        // 1. 優先非同步降採樣解碼本機快取封面（絕不阻塞主執行緒捲動）
        if let coverPath, !coverPath.isEmpty, let localKey = localCacheKey {
            if let cached = CoverImageCache.shared.image(forKey: localKey) {
                decodedImage = cached
                decodedKey = localKey
                return
            }
            let fileURL = container.coverFileURL(named: coverPath)
            let targetPixels = CGFloat(sizeTier)
            let loaded: UIImage? = await Task.detached(priority: .userInitiated) {
                CoverImageCache.downsampleImage(at: fileURL, maxPixelSize: targetPixels)
            }.value
            guard !Task.isCancelled else { return }
            if let loaded {
                CoverImageCache.shared.setImage(loaded, forKey: localKey)
                withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                    decodedImage = loaded
                    decodedKey = localKey
                }
                return
            }
        }

        // 2. 次選遠端封面下載與快取
        guard let urlStr = coverURL, !urlStr.isEmpty, let url = URL(string: urlStr) else {
            return
        }
        if let cached = CoverImageCache.shared.image(forKey: urlStr) {
            decodedImage = cached
            decodedKey = urlStr
            return
        }
        if let fetched = await CoverImageCache.shared.fetchImage(from: url, maxPixelSize: CGFloat(sizeTier)) {
            guard !Task.isCancelled else { return }
            withAnimation(YuriTheme.fastAnimation(reduceMotion: reduceMotion)) {
                decodedImage = fetched
                decodedKey = urlStr
            }
        }
    }
}

/// 輕量封面圖片下載與分層降採樣記憶體快取（64 MB 成本上限，支援本機多尺寸層級驅逐）。
final class CoverImageCache: @unchecked Sendable {
    static let shared = CoverImageCache()

    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 320
        c.totalCostLimit = 64 * 1024 * 1024
        return c
    }()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 18
        config.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 120 * 1024 * 1024)
        return URLSession(configuration: config)
    }()

    static func localKey(for filename: String, pixelSize: Int) -> String {
        "local:\(filename)@\(pixelSize)"
    }

    func image(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func setImage(_ image: UIImage, forKey key: String) {
        let cost: Int
        if let cg = image.cgImage {
            cost = cg.bytesPerRow * cg.height
        } else {
            cost = Int(image.size.width * image.size.height * 4)
        }
        cache.setObject(image, forKey: key as NSString, cost: max(cost, 1))
    }

    func removeImage(forKey key: String) {
        cache.removeObject(forKey: key as NSString)
    }

    /// 清除指定本機封面在所有縮圖尺寸層級的記憶體快取。
    func removeImages(forLocalCoverPath filename: String) {
        removeImage(forKey: "local:\(filename)")
        for tier in [240, 320, 360, 480, 640, 900] {
            removeImage(forKey: Self.localKey(for: filename, pixelSize: tier))
        }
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

    /// 使用 ImageIO 高效降採樣解碼磁碟圖片，大幅降低解碼記憶體峰值。
    static func downsampleImage(at url: URL, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        return downsample(source: source, maxPixelSize: maxPixelSize)
    }

    static func downsampleImage(data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }
        return downsample(source: source, maxPixelSize: maxPixelSize)
    }

    private static func downsample(source: CGImageSource, maxPixelSize: CGFloat) -> UIImage? {
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
            return UIImage(cgImage: cgImage)
        }
        if let cgFull = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return UIImage(cgImage: cgFull)
        }
        return nil
    }

    func fetchImage(from url: URL, maxPixelSize: CGFloat = 640) async -> UIImage? {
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
              data.count <= 15 * 1024 * 1024 else {
            return nil
        }

        let targetPixels = max(360, maxPixelSize)
        let uiImage: UIImage? = await Task.detached(priority: .utility) {
            Self.downsampleImage(data: data, maxPixelSize: targetPixels) ?? UIImage(data: data)
        }.value

        guard let uiImage else { return nil }
        setImage(uiImage, forKey: key)
        return uiImage
    }
}

/// 查無封面時的乾淨「書名文字佔位封面」（無破圖、深暖灰／奶油書房自適應＋細緻強調色點綴）。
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
