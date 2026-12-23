import AVFoundation
import Foundation

/// 发送前的视频规范化与硬件压缩转码器：
/// - 默认模式（非原视频）：使用 `AVAssetExportSession` 硬件转码为 `H.264 MP4`（`shouldOptimizeForNetworkUse = true`，
///   moov 前置以支持接收端流式秒播），清空 GPS/设备等隐私元数据，并按分辨率阶梯自动压入 50 MB 上限；
/// - 原视频模式（勾选「原图」）：直接校验大小并保留原始字节。
enum ChatVideoTranscoder {
    static let maximumOutputBytes: Int64 = Int64(PhotoLibraryVideo.maximumInputBytes)
    /// 允许相册/相机先读入的最大原始输入体积（用于把 4K 大视频压缩进 50 MB）。
    static let maximumRawInputBytes: Int64 = 500 * 1_024 * 1_024

    nonisolated static func prepareForSending(
        sourceURL: URL,
        preserveOriginal: Bool,
        maximumBytes: Int64 = maximumOutputBytes
    ) async throws -> PhotoLibraryVideo {
        try Task.checkCancellation()
        if preserveOriginal {
            return try PhotoLibraryVideo.prepare(from: sourceURL, maximumBytes: Int(maximumBytes))
        }

        let values = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
        guard values[.type] as? FileAttributeType == .typeRegular,
              let sizeNumber = values[.size] as? NSNumber,
              sizeNumber.int64Value > 0 else {
            throw PhotoLibraryVideo.ImportError.unreadable
        }

        let asset = AVURLAsset(url: sourceURL)
        let tracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        guard let videoTrack = tracks.first else {
            // 非标准/无视频轨文件回退原样校验，保持向后兼容
            return try PhotoLibraryVideo.prepare(from: sourceURL, maximumBytes: Int(maximumBytes))
        }

        let naturalSize = (try? await videoTrack.load(.naturalSize)) ?? .zero
        let transform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
        let displayRect = CGRect(origin: .zero, size: naturalSize).applying(transform)
        let maxDimension = max(abs(displayRect.width), abs(displayRect.height))
        let presets = presetLadder(forMaxDimension: maxDimension)

        var sawOversizedOutput = false
        for preset in presets {
            try Task.checkCancellation()
            let compatible = await AVAssetExportSession.compatibility(
                ofExportPreset: preset,
                with: asset,
                outputFileType: .mp4
            )
            guard compatible else { continue }

            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("im-video-\(UUID().uuidString).mp4")
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            session.shouldOptimizeForNetworkUse = true
            // 使用系统共享过滤器剥离拍摄定位、设备序列号等原始隐私元数据
            session.metadata = []
            session.metadataItemFilter = .forSharing()

            do {
                try await export(session: session, to: destination)
            } catch is CancellationError {
                try? FileManager.default.removeItem(at: destination)
                throw CancellationError()
            } catch {
                try? FileManager.default.removeItem(at: destination)
                continue
            }

            let outAttrs = try? FileManager.default.attributesOfItem(atPath: destination.path)
            let outSize = (outAttrs?[.size] as? NSNumber)?.int64Value ?? 0
            if outSize > 0 && outSize <= maximumBytes {
                return PhotoLibraryVideo(temporaryFileURL: destination)
            }
            try? FileManager.default.removeItem(at: destination)
            if outSize > maximumBytes {
                sawOversizedOutput = true
            }
        }

        if sawOversizedOutput {
            throw PhotoLibraryVideo.ImportError.tooLarge
        }

        // 转码通道均不可用时，若原文件本身在体积上限内则退回安全拷贝
        return try PhotoLibraryVideo.prepare(from: sourceURL, maximumBytes: Int(maximumBytes))
    }

    nonisolated static func presetLadder(forMaxDimension maxDimension: CGFloat) -> [String] {
        if maxDimension >= 960 {
            return [
                AVAssetExportPreset1280x720,
                AVAssetExportPreset960x540,
                AVAssetExportPreset640x480,
                AVAssetExportPresetLowQuality,
            ]
        } else if maxDimension >= 640 {
            return [
                AVAssetExportPreset960x540,
                AVAssetExportPreset640x480,
                AVAssetExportPresetLowQuality,
            ]
        } else {
            return [
                AVAssetExportPresetMediumQuality,
                AVAssetExportPresetLowQuality,
            ]
        }
    }

    nonisolated private static func export(session: AVAssetExportSession, to outputURL: URL) async throws {
        if #available(iOS 18, macOS 15, *) {
            try await session.export(to: outputURL, as: .mp4)
        } else {
            let box = UncheckedExportSessionBox(session: session)
            session.outputURL = outputURL
            session.outputFileType = .mp4
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    box.session.exportAsynchronously {
                        switch box.session.status {
                        case .completed:
                            continuation.resume()
                        case .cancelled:
                            continuation.resume(throwing: CancellationError())
                        default:
                            continuation.resume(throwing: box.session.error ?? PhotoLibraryVideo.ImportError.unreadable)
                        }
                    }
                }
            } onCancel: {
                box.session.cancelExport()
            }
        }
    }
}

private final class UncheckedExportSessionBox: @unchecked Sendable {
    let session: AVAssetExportSession
    init(session: AVAssetExportSession) { self.session = session }
}
