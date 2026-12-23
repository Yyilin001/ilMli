import Foundation
import IMClientKit
import IMCore
import SwiftUI

/// Renders a single saved sticker (static image or animated GIF) using `StickerStore`.
/// Immediately releases its `ResourceFileLease` after copying small payloads (`<= 4 MiB`)
/// into a bounded `AnimatedImageFrameSession`, preventing lease exhaustion in large grids.
struct StickerThumbnailView: View {
    let record: LocalAccountSticker
    let store: StickerStore
    var maximumPixelSize: Int = 220
    var animate: Bool = true
    var showsGIFBadge: Bool = false

    @Environment(\.scenePhase) private var scenePhase
    @State private var currentFrame: PlatformImage?
    @State private var failed = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let currentFrame {
                    Image(platformImage: currentFrame)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else if failed {
                    Image(systemName: "photo")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.secondary.opacity(0.08))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showsGIFBadge && record.sticker.isAnimated {
                Text("GIF")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(3)
                    .allowsHitTesting(false)
            }
        }
        .task(id: LoadKey(
            id: record.id,
            checksum: record.sticker.checksum.value,
            maximumPixelSize: maximumPixelSize,
            animate: animate,
            active: scenePhase == .active
        )) {
            await loadAndAnimate()
        }
    }

    private struct LoadKey: Equatable {
        let id: UUID
        let checksum: String
        let maximumPixelSize: Int
        let animate: Bool
        let active: Bool
    }

    private func loadAndAnimate() async {
        let cacheNamespace = "sticker:\(record.sticker.checksum.value)"
        let frame0Key = "\(cacheNamespace):\(maximumPixelSize):0"
        if let cached = AnimatedImageFrameCache.shared.image(for: frame0Key) {
            currentFrame = cached
            if !record.sticker.isAnimated || !animate || scenePhase != .active {
                return
            }
        }

        let lease: ResourceFileLease
        do {
            lease = try await store.borrowFile(for: record)
        } catch is CancellationError {
            return
        } catch {
            failed = true
            return
        }

        // Read bounded bytes and release the file lease immediately so large grids never saturate the lease limit.
        let fileData = try? Data(contentsOf: lease.fileURL, options: [.mappedIfSafe])
        await lease.release()
        guard !Task.isCancelled, let fileData, !fileData.isEmpty else {
            if !Task.isCancelled { failed = true }
            return
        }

        guard let session = AnimatedImageFrameSession(
            data: fileData,
            cacheNamespace: cacheNamespace,
            maximumPixelSize: maximumPixelSize
        ) else {
            failed = true
            return
        }

        if let first = await session.frame(at: 0) {
            guard !Task.isCancelled else { return }
            failed = false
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
