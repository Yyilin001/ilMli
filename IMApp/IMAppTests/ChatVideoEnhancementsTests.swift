import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import Testing
@testable import IMApp

struct ChatVideoEnhancementsTests {
    @Test("视频转码预设阶梯按分辨率合理降档")
    func presetLadderScalesByResolution() {
        #expect(ChatVideoTranscoder.presetLadder(forMaxDimension: 3840).first == AVAssetExportPreset1280x720)
        #expect(ChatVideoTranscoder.presetLadder(forMaxDimension: 1080).first == AVAssetExportPreset1280x720)
        #expect(ChatVideoTranscoder.presetLadder(forMaxDimension: 720).first == AVAssetExportPreset960x540)
        #expect(ChatVideoTranscoder.presetLadder(forMaxDimension: 480).first == AVAssetExportPresetMediumQuality)
    }

    @Test("非原图发送时自动将 MOV 转码为精简 MP4 并剥离隐私元数据")
    func transcodesMovToMp4AndStripsMetadata() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-video-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let sourceURL = dir.appendingPathComponent("sample.mov")
        try await writeSyntheticMov(to: sourceURL, width: 320, height: 240, frameCount: 12)

        let transcoded = try await ChatVideoTranscoder.prepareForSending(
            sourceURL: sourceURL,
            preserveOriginal: false
        )
        defer { transcoded.cleanup() }

        #expect(transcoded.temporaryFileURL.pathExtension == "mp4")
        let outAsset = AVURLAsset(url: transcoded.temporaryFileURL)
        let tracks = try await outAsset.loadTracks(withMediaType: .video)
        #expect(!tracks.isEmpty)
        let commonMetadata = try await outAsset.load(.commonMetadata)
        #expect(!commonMetadata.contains { $0.commonKey == .commonKeyLocation })

        let preserved = try await ChatVideoTranscoder.prepareForSending(
            sourceURL: sourceURL,
            preserveOriginal: true
        )
        defer { preserved.cleanup() }
        #expect(preserved.temporaryFileURL.pathExtension == "mov")
    }

    @MainActor
    @Test("播放器倍速循环与静音开关状态一致")
    func playerModelRateAndMuteControls() {
        let model = LocalMediaPlayerModel()
        #expect(model.playbackRate == 1.0)
        #expect(model.formattedPlaybackRate == "1×")
        #expect(model.isMuted == false)

        model.cyclePlaybackRate()
        #expect(model.playbackRate == 1.25)
        #expect(model.formattedPlaybackRate == "1.25×")

        model.cyclePlaybackRate()
        #expect(model.playbackRate == 1.5)
        #expect(model.formattedPlaybackRate == "1.5×")

        model.cyclePlaybackRate()
        #expect(model.playbackRate == 2.0)
        #expect(model.formattedPlaybackRate == "2×")

        model.cyclePlaybackRate()
        #expect(model.playbackRate == 1.0)

        model.toggleMute()
        #expect(model.isMuted == true)
        model.toggleMute()
        #expect(model.isMuted == false)
    }

    private func writeSyntheticMov(to url: URL, width: Int, height: Int, frameCount: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let locationItem = AVMutableMetadataItem()
        locationItem.identifier = .quickTimeMetadataLocationISO6709
        locationItem.value = "+37.3349-122.0090/" as NSString
        writer.metadata = [locationItem]

        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            if let buffer {
                CVPixelBufferLockBaseAddress(buffer, [])
                if let base = CVPixelBufferGetBaseAddress(buffer) {
                    memset(base, Int32(frame * 15), CVPixelBufferGetBytesPerRow(buffer) * height)
                }
                CVPixelBufferUnlockBaseAddress(buffer, [])
                adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 24))
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error {
            throw error
        }
    }
}
