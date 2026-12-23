import Foundation
import IMClientKit
import IMCore
import ProgressivePixelReveal
import SwiftUI
import ThumbHash
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// 解码后的 `~32×32` ThumbHash 占位图内存缓存。
///
/// 解码单张 ThumbHash 仅约 0.014ms，首次读取同步出图以保证 0ms 首帧无灰闪，
/// 随后由有界 `NSCache` 复用，避免聊天列表滚动复用 Cell 时重复计算。
@MainActor
final class ThumbHashPlaceholderCache {
    static let shared = ThumbHashPlaceholderCache()

    private let cache: NSCache<NSData, PlatformImage>
    private var dimensionsCache: [Data: LocalResourceImageDimensions] = [:]
    private var dimensionsOrder: [Data] = []

    init(countLimit: Int = 256, totalCostLimit: Int = 2 * 1024 * 1024) {
        let storage = NSCache<NSData, PlatformImage>()
        storage.countLimit = countLimit
        storage.totalCostLimit = totalCostLimit
        self.cache = storage
    }

    /// 从 ThumbHash 头部直接还原近似宽高比，在 0ms 首帧即按原图比例占位，避免预览下载后高度跳动。
    func approximateDimensions(for data: Data?) -> LocalResourceImageDimensions? {
        guard let data, ResourceDescriptor.thumbHashByteRange.contains(data.count) else {
            return nil
        }
        if let cached = dimensionsCache[data] {
            return cached
        }
        guard let thumbHash = try? ThumbHash(data: data) else {
            return nil
        }
        let ratio = Double(thumbHash.approximateAspectRatio)
        guard ratio.isFinite, ratio > 0 else { return nil }
        let clampedRatio = min(10.0, max(0.1, ratio))
        let width: Int
        let height: Int
        if clampedRatio >= 1.0 {
            width = max(1, Int((1000.0 * clampedRatio).rounded()))
            height = 1000
        } else {
            width = 1000
            height = max(1, Int((1000.0 / clampedRatio).rounded()))
        }
        guard let dimensions = try? LocalResourceImageDimensions(width: width, height: height) else {
            return nil
        }
        dimensionsCache[data] = dimensions
        dimensionsOrder.append(data)
        if dimensionsOrder.count > 256 {
            let oldest = dimensionsOrder.removeFirst()
            dimensionsCache.removeValue(forKey: oldest)
        }
        return dimensions
    }

    func image(for data: Data?) -> PlatformImage? {
        guard let data, ResourceDescriptor.thumbHashByteRange.contains(data.count) else {
            return nil
        }
        let key = data as NSData
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let thumbHash = try? ThumbHash(data: data),
              let cgImage = try? thumbHash.cgImage() else {
            return nil
        }
        #if os(iOS)
        let image = UIImage(cgImage: cgImage)
        #elseif os(macOS)
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        #endif
        let cost = max(1, cgImage.width * cgImage.height * 4)
        cache.setObject(image, forKey: key, cost: cost)
        return image
    }

    func removeAll() {
        cache.removeAllObjects()
        dimensionsCache.removeAll()
        dimensionsOrder.removeAll()
    }
}

/// 记录接收端像素揭晓的实时单调进度与完成终态，防止列表滚动复用或重载时倒退或重复播动画。
@MainActor
enum ReceiveRevealCompletionTracker {
    private static var activeProgress: [MediaID: Double] = [:]
    private static var activeOrder: [MediaID] = []
    private static var completedIDs: Set<MediaID> = []
    private static var insertionOrder: [MediaID] = []

    static func isCompleted(for mediaID: MediaID) -> Bool {
        completedIDs.contains(mediaID)
    }

    static func progress(for mediaID: MediaID) -> Double? {
        if completedIDs.contains(mediaID) {
            return 1.0
        }
        return activeProgress[mediaID]
    }

    static func recordProgress(_ progress: Double, for mediaID: MediaID) {
        guard !completedIDs.contains(mediaID) else { return }
        let clamped = min(1.0, max(0.0, progress))
        let monotonic = max(activeProgress[mediaID] ?? 0.0, clamped)
        if activeProgress[mediaID] == nil {
            activeOrder.append(mediaID)
            if activeOrder.count > 256 {
                let oldest = activeOrder.removeFirst()
                activeProgress.removeValue(forKey: oldest)
            }
        }
        activeProgress[mediaID] = monotonic
    }

    static func markCompleted(for mediaID: MediaID) {
        activeProgress.removeValue(forKey: mediaID)
        activeOrder.removeAll { $0 == mediaID }
        if completedIDs.insert(mediaID).inserted {
            insertionOrder.append(mediaID)
            if insertionOrder.count > 256 {
                let oldest = insertionOrder.removeFirst()
                completedIDs.remove(oldest)
            }
        }
    }
}

/// 接收端两阶段像素揭晓进度映射（参考 ThumbHashStreamDemo）：
/// 阶段 1：`ThumbHash` 严格锁定在彩色粗像素区 `[0.08, 0.28]`，绝不暴露 32px 放大模糊；
/// 阶段 2：高清预览就绪后双层交叉淡入（`0.24s`）并细化绽放至 `1.0`。
enum TwoStageRevealProgressMath {
    static let initialProgress: Double = 0.08
    static let stage1Cap: Double = 0.28
    static let stage1AsymptoticCap: Double = 0.27
    static let fastLoadThreshold: Duration = .milliseconds(150)
    static let fastFinishDuration: TimeInterval = 0.42
    static let normalFinishDuration: TimeInterval = 0.68
    static let textureCrossfadeDuration: TimeInterval = 0.24

    static func neutralPalette(for colorScheme: ColorScheme) -> ProgressivePalette {
        colorScheme == .dark
            ? ProgressivePalette(ink: Color(white: 0.72), backdrop: Color(white: 0.14))
            : ProgressivePalette(ink: Color(white: 0.20), backdrop: Color(white: 0.96))
    }

    /// 将真实下载字节映射至 `[0.08, 0.28]`，保证单调递增且绝不提前露糊。
    /// 当 `expectedBytes <= 0`（分块传输/未知长度）时使用指数渐近曲线逼近 `0.28`。
    static func stage1ByteProgress(
        receivedBytes: Int64,
        expectedBytes: Int64,
        previous: Double
    ) -> Double {
        let ratio: Double
        if expectedBytes > 0 {
            ratio = min(1.0, max(0.0, Double(receivedBytes) / Double(expectedBytes)))
        } else {
            ratio = 1.0 - exp(-Double(max(0, receivedBytes)) / 400_000.0)
        }
        let mapped = initialProgress + (stage1Cap - initialProgress) * ratio
        return min(stage1Cap, max(previous, mapped))
    }

    /// 面向单次小体积预览图请求的平滑渐近推进，严格封顶在 `0.27 < 0.28`。
    static func stage1AsymptoticProgress(
        elapsedSeconds: Double,
        previous: Double
    ) -> Double {
        let ratio = 1.0 - exp(-max(0.0, elapsedSeconds) / 0.85)
        let mapped = initialProgress + (stage1AsymptoticCap - initialProgress) * ratio
        return min(stage1AsymptoticCap, max(previous, mapped))
    }

    /// 极快加载（< 150ms）采用轻快收尾，常规弱网加载采用舒缓收尾。
    static func stage2FinishDuration(elapsed: Duration) -> TimeInterval {
        elapsed < fastLoadThreshold ? fastFinishDuration : normalFinishDuration
    }
}
