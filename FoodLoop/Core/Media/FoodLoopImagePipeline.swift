import Foundation
import ImageIO
import SwiftUI
import UIKit

/// High-performance downsampling & in-memory caching image pipeline (RAM `NSCache`).
/// Offline-first: decodes strictly from local bundled or file-system image data off the Main Actor
/// with zero outgoing network requests.
public final class FoodLoopImagePipeline: @unchecked Sendable {
    public static let shared = FoodLoopImagePipeline()

    private let memoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 180
        cache.totalCostLimit = 48 * 1024 * 1024 // 48 MB decoded pixel budget
        return cache
    }()

    private let coordinator = InFlightImageCoordinator()

    public init() {}

    /// Deterministic cache key incorporating target pixel bucket so thumbnails don't evict hero images.
    public static func cacheKey(for url: URL, maxPixelSize: Int) -> String {
        let bucket = max(64, ((maxPixelSize + 63) / 64) * 64)
        return "\(url.absoluteString)#px\(bucket)"
    }

    /// Synchronous memory-cache lookup for zero-flicker SwiftUI cell reuse.
    public func cachedImage(for url: URL, maxPixelSize: Int) -> UIImage? {
        let key = Self.cacheKey(for: url, maxPixelSize: maxPixelSize) as NSString
        return memoryCache.object(forKey: key)
    }

    /// Stores a decoded image with accurate uncompressed byte cost.
    public func store(_ image: UIImage, forKey key: String) {
        let pixelW = Int(image.size.width * image.scale)
        let pixelH = Int(image.size.height * image.scale)
        let byteCost = max(1, pixelW * pixelH * 4)
        memoryCache.setObject(image, forKey: key as NSString, cost: byteCost)
    }

    public func clearMemoryCache() {
        memoryCache.removeAllObjects()
    }

    /// Decodes and downsamples image data strictly to `maxPixelSize` using `ImageIO` off the Main Actor.
    public static func downsample(data: Data, maxPixelSize: Int, scale: CGFloat = 1.0) -> UIImage? {
        let state = FoodLoopPerfMonitor.begin("ImageDownsample")
        defer { FoodLoopPerfMonitor.end("ImageDownsample", state) }

        let targetPx = max(32, maxPixelSize)
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }

        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: targetPx
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: max(1.0, scale), orientation: .up)
    }

    /// Decodes and caches local file-system images off-main-thread. Never makes remote network requests.
    public func loadImage(url: URL, targetPointSize: CGSize, displayScale: CGFloat) async -> UIImage? {
        guard url.isFileURL else { return nil }
        let maxSidePt = max(targetPointSize.width, targetPointSize.height, 120)
        let maxPixelSize = Int(ceil(maxSidePt * max(1.0, displayScale)))
        let key = Self.cacheKey(for: url, maxPixelSize: maxPixelSize)

        if let hit = memoryCache.object(forKey: key as NSString) {
            return hit
        }

        return await coordinator.coalesce(key: key) { [self] in
            if let hit = self.memoryCache.object(forKey: key as NSString) {
                return hit
            }
            guard let data = try? Data(contentsOf: url) else {
                return nil
            }
            let decoded = await Task.detached(priority: .userInitiated) {
                Self.downsample(data: data, maxPixelSize: maxPixelSize, scale: displayScale)
            }.value

            if let decoded {
                self.store(decoded, forKey: key)
            }
            return decoded
        }
    }
}

private actor InFlightImageCoordinator {
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    func coalesce(key: String, operation: @escaping @Sendable () async -> UIImage?) async -> UIImage? {
        if let existing = inFlight[key] {
            return await existing.value
        }
        let task = Task<UIImage?, Never> {
            await operation()
        }
        inFlight[key] = task
        let result = await task.value
        inFlight.removeValue(forKey: key)
        return result
    }
}

/// Drop-in SwiftUI cached image view backed by `FoodLoopImagePipeline` for local file URLs
/// with instant RAM-cache hit and graceful bundled fallback.
public struct FoodLoopCachedRemoteImage<Fallback: View>: View {
    @Environment(\.displayScale) private var displayScale

    let url: URL
    let targetSize: CGSize
    let fallback: () -> Fallback

    @State private var loadedImage: UIImage?

    public init(
        url: URL,
        targetSize: CGSize,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.url = url
        self.targetSize = targetSize
        self.fallback = fallback
    }

    private var requestedMaxPixelSize: Int {
        Int(ceil(max(targetSize.width, targetSize.height, 120) * max(1.0, displayScale)))
    }

    public var body: some View {
        let displayImage = loadedImage ?? FoodLoopImagePipeline.shared.cachedImage(
            for: url,
            maxPixelSize: requestedMaxPixelSize
        )

        Group {
            if let displayImage {
                Image(uiImage: displayImage)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(.easeIn(duration: 0.2)))
            } else {
                fallback()
            }
        }
        .task(id: "\(url.absoluteString)#\(requestedMaxPixelSize)") {
            guard url.isFileURL else { return }
            if let cached = FoodLoopImagePipeline.shared.cachedImage(for: url, maxPixelSize: requestedMaxPixelSize) {
                loadedImage = cached
                return
            }
            let image = await FoodLoopImagePipeline.shared.loadImage(
                url: url,
                targetPointSize: targetSize,
                displayScale: displayScale
            )
            if !Task.isCancelled, let image {
                loadedImage = image
            }
        }
    }
}
