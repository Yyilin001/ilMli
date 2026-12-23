import CoreGraphics
import Foundation
import ImageIO
import IMClientKit
import SwiftUI

/// Bounded, lazy-decoding animated image metadata (GIF / APNG / animated WebP).
/// Never decodes every frame up front into unbounded RAM.
struct AnimatedImageMetadata: Sendable, Equatable {
    let frameCount: Int
    let frameDurations: [TimeInterval]
    let pixelWidth: Int
    let pixelHeight: Int

    var isAnimated: Bool { frameCount > 1 }
    static let minimumFrameDuration: TimeInterval = 0.02
    static let defaultFrameDuration: TimeInterval = 0.10

    static func inspect(url: URL) -> AnimatedImageMetadata? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        return inspect(source: source)
    }

    static func inspect(data: Data) -> AnimatedImageMetadata? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        return inspect(source: source)
    }

    static func inspect(source: CGImageSource) -> AnimatedImageMetadata? {
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }
        let props0 = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (props0?[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let height = (props0?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        guard width > 0, height > 0, width <= 80_000_000 / height else { return nil }

        // Cap tracked frames to avoid pathological malformed GIFs consuming excessive work.
        let cappedCount = min(count, 600)
        var durations: [TimeInterval] = []
        durations.reserveCapacity(cappedCount)
        for index in 0..<cappedCount {
            durations.append(frameDelay(in: source, at: index))
        }
        return AnimatedImageMetadata(
            frameCount: cappedCount,
            frameDurations: durations,
            pixelWidth: width,
            pixelHeight: height
        )
    }

    static func frameDelay(in source: CGImageSource, at index: Int) -> TimeInterval {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else {
            return defaultFrameDuration
        }
        if let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
            if let unclamped = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclamped.isFinite, unclamped > 0 {
                return max(minimumFrameDuration, unclamped)
            }
            if let clamped = gif[kCGImagePropertyGIFDelayTime] as? Double, clamped.isFinite, clamped > 0 {
                return max(minimumFrameDuration, clamped)
            }
        }
        if let png = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
            if let unclamped = png[kCGImagePropertyAPNGUnclampedDelayTime] as? Double, unclamped.isFinite, unclamped > 0 {
                return max(minimumFrameDuration, unclamped)
            }
            if let clamped = png[kCGImagePropertyAPNGDelayTime] as? Double, clamped.isFinite, clamped > 0 {
                return max(minimumFrameDuration, clamped)
            }
        }
        if let webp = properties[kCGImagePropertyWebPDictionary] as? [CFString: Any] {
            if let unclamped = webp[kCGImagePropertyWebPUnclampedDelayTime] as? Double, unclamped.isFinite, unclamped > 0 {
                return max(minimumFrameDuration, unclamped)
            }
            if let clamped = webp[kCGImagePropertyWebPDelayTime] as? Double, clamped.isFinite, clamped > 0 {
                return max(minimumFrameDuration, clamped)
            }
        }
        return defaultFrameDuration
    }
}

/// Thread-safe, memory-bounded decoded frame cache shared by inline GIFs and sticker grids.
final class AnimatedImageFrameCache: @unchecked Sendable {
    static let shared = AnimatedImageFrameCache()

    private let cache = NSCache<NSString, SendableFrameBox>()

    private final class SendableFrameBox: NSObject {
        let image: PlatformImage
        init(_ image: PlatformImage) { self.image = image }
    }

    private init() {
        cache.countLimit = 240
        cache.totalCostLimit = 20 * 1024 * 1024 // 20 MiB hard ceiling across all animated surfaces
    }

    func image(for key: String) -> PlatformImage? {
        cache.object(forKey: key as NSString)?.image
    }

    func store(_ image: PlatformImage, for key: String, pixelCost: Int) {
        cache.setObject(SendableFrameBox(image), forKey: key as NSString, cost: max(1, pixelCost))
    }

    func clearAll() {
        cache.removeAllObjects()
    }
}

/// Stateless ImageIO frame decoder with bounded pixel size and alpha preservation.
enum AnimatedImageDecoder {
    nonisolated static func decodeFrame(
        from source: CGImageSource,
        index: Int,
        maximumPixelSize: Int
    ) -> (image: PlatformImage, cost: Int)? {
        guard !Task.isCancelled else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let raw = CGImageSourceCreateImageAtIndex(source, index, options as CFDictionary) else {
            return nil
        }
        let largest = max(raw.width, raw.height)
        let cgImage: CGImage
        if maximumPixelSize > 0 && largest > maximumPixelSize {
            cgImage = downsample(raw, maxPixelSize: maximumPixelSize) ?? raw
        } else {
            cgImage = raw
        }
        let cost = cgImage.width * cgImage.height * 4
        return (PlatformImage.from(cgImage: cgImage), cost)
    }

    nonisolated private static func downsample(_ image: CGImage, maxPixelSize: Int) -> CGImage? {
        let largest = max(image.width, image.height)
        guard largest > maxPixelSize, largest > 0 else { return image }
        let scale = Double(maxPixelSize) / Double(largest)
        let targetWidth = max(1, Int((Double(image.width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage()
    }
}

/// Dedicated background actor for decoding individual frames without blocking the main actor.
actor AnimatedImageFrameSession {
    private let source: CGImageSource
    private let cacheNamespace: String
    private let maximumPixelSize: Int
    let metadata: AnimatedImageMetadata

    init?(url: URL, cacheNamespace: String, maximumPixelSize: Int) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let metadata = AnimatedImageMetadata.inspect(source: source) else {
            return nil
        }
        self.source = source
        self.cacheNamespace = cacheNamespace
        self.maximumPixelSize = maximumPixelSize
        self.metadata = metadata
    }

    init?(data: Data, cacheNamespace: String, maximumPixelSize: Int) {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let metadata = AnimatedImageMetadata.inspect(source: source) else {
            return nil
        }
        self.source = source
        self.cacheNamespace = cacheNamespace
        self.maximumPixelSize = maximumPixelSize
        self.metadata = metadata
    }

    func frame(at index: Int) -> SendableImage? {
        guard index >= 0, index < metadata.frameCount, !Task.isCancelled else { return nil }
        let key = "\(cacheNamespace):\(maximumPixelSize):\(index)"
        if let cached = AnimatedImageFrameCache.shared.image(for: key) {
            return SendableImage(image: cached)
        }
        guard let decoded = AnimatedImageDecoder.decodeFrame(
            from: source,
            index: index,
            maximumPixelSize: maximumPixelSize
        ) else {
            return nil
        }
        AnimatedImageFrameCache.shared.store(decoded.image, for: key, pixelCost: decoded.cost)
        return SendableImage(image: decoded.image)
    }
}

/// Renders an animated or static image from a local file URL.
/// Automatically pauses when off-screen or when the app leaves `.active`.
struct AnimatedFileImageView: View {
    let fileURL: URL
    let cacheKey: String
    var maximumPixelSize: Int = 360
    var contentMode: ContentMode = .fit
    var placeholderImage: PlatformImage? = nil
    var animate: Bool = true

    @Environment(\.scenePhase) private var scenePhase
    @State private var currentFrame: PlatformImage?

    var body: some View {
        Group {
            if let image = currentFrame ?? placeholderImage {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Color.clear
            }
        }
        .task(id: PlaybackIdentity(url: fileURL, cacheKey: cacheKey, maximumPixelSize: maximumPixelSize, active: scenePhase == .active, animate: animate)) {
            await runPlaybackLoop()
        }
    }

    private struct PlaybackIdentity: Equatable {
        let url: URL
        let cacheKey: String
        let maximumPixelSize: Int
        let active: Bool
        let animate: Bool
    }

    private func runPlaybackLoop() async {
        guard let session = AnimatedImageFrameSession(
            url: fileURL,
            cacheNamespace: cacheKey,
            maximumPixelSize: maximumPixelSize
        ) else {
            return
        }
        if let first = await session.frame(at: 0) {
            guard !Task.isCancelled else { return }
            currentFrame = first.image
        }
        let metadata = session.metadata
        guard animate, scenePhase == .active, metadata.isAnimated else { return }

        var frameIndex = 0
        while !Task.isCancelled {
            let duration = metadata.frameDurations[frameIndex]
            let nanoseconds = UInt64(max(20_000_000, (duration * 1_000_000_000).rounded()))
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            frameIndex = (frameIndex + 1) % metadata.frameCount
            if let next = await session.frame(at: frameIndex) {
                guard !Task.isCancelled else { return }
                currentFrame = next.image
            }
        }
    }
}

/// Borrows a file lease for the lifetime of the visible view and plays animated GIFs inline.
struct AnimatedMediaLeaseView: View {
    struct LeaseHandle: Sendable {
        let fileURL: URL
        let release: @Sendable () async -> Void
    }

    let cacheKey: String
    let borrowLease: @Sendable () async throws -> LeaseHandle
    var maximumPixelSize: Int = 360
    var contentMode: ContentMode = .fit
    var placeholderImage: PlatformImage? = nil
    var animate: Bool = true
    var onUnavailable: (@MainActor () -> Void)? = nil

    @State private var activeLease: LeaseHandle?

    var body: some View {
        Group {
            if let lease = activeLease {
                AnimatedFileImageView(
                    fileURL: lease.fileURL,
                    cacheKey: cacheKey,
                    maximumPixelSize: maximumPixelSize,
                    contentMode: contentMode,
                    placeholderImage: placeholderImage,
                    animate: animate
                )
            } else if let placeholderImage {
                Image(platformImage: placeholderImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Color.clear
            }
        }
        .task(id: cacheKey) {
            if let previous = activeLease {
                activeLease = nil
                await previous.release()
            }
            do {
                let lease = try await borrowLease()
                if Task.isCancelled {
                    await lease.release()
                    return
                }
                activeLease = lease
            } catch is CancellationError {
                return
            } catch {
                onUnavailable?()
            }
        }
        .onDisappear {
            let lease = activeLease
            activeLease = nil
            if let lease {
                Task { await lease.release() }
            }
        }
    }
}
