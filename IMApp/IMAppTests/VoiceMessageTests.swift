import AVFoundation
import Foundation
import IMClientKit
import IMCore
import Testing
@testable import IMApp

@Suite("VoiceMessageTests")
struct VoiceMessageTests {
    @Test("分贝映射与波形下采样保持有效范围和 32 根输出")
    func decibelAndDownsamplingNormalization() {
        #expect(VoiceWaveformSampler.normalizedLevel(fromDecibels: -80) >= 0.08)
        #expect(VoiceWaveformSampler.normalizedLevel(fromDecibels: 0) == 1.0)
        #expect(VoiceWaveformSampler.normalizedLevel(fromDecibels: -26) > VoiceWaveformSampler.normalizedLevel(fromDecibels: -48))

        let empty = VoiceWaveformSampler.downsample([])
        #expect(empty.count == VoiceWaveformSampler.barCount)

        let raw: [Float] = (0..<120).map { i in Float(i % 10) / 10.0 }
        let bars = VoiceWaveformSampler.downsample(raw)
        #expect(bars.count == VoiceWaveformSampler.barCount)
        #expect(bars.allSatisfy { $0 >= 20 })
    }

    @Test("离线音频文件波形提取能够正确解析真实音频样本")
    func offlineAudioFileWaveformExtraction() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-voice-test-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }

        let sampleRate: Double = 16_000
        let frameCount = AVAudioFrameCount(sampleRate) // 1 second
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount))
        buffer.frameLength = frameCount
        let channel = try #require(buffer.floatChannelData?[0])
        for i in 0..<Int(frameCount) {
            // 前半段静音、后半段 440Hz 正弦波，验证后半段波形明显高于前半段
            let t = Double(i) / sampleRate
            channel[i] = i < Int(frameCount / 2) ? 0.01 : Float(sin(2 * .pi * 440 * t) * 0.8)
        }
        do {
            let audioFile = try AVAudioFile(
                forWriting: url,
                settings: format.settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            try audioFile.write(from: buffer)
        }

        let extracted = try #require(await VoiceWaveformSampler.extractWaveform(from: url))
        #expect(extracted.count == VoiceWaveformSampler.barCount)
        let firstQuarterPeak = extracted.prefix(8).max() ?? 0
        let lastQuarterPeak = extracted.suffix(8).max() ?? 0
        #expect(lastQuarterPeak > firstQuarterPeak)
    }

    @MainActor
    @Test("语音时长格式化与已听标记、波形缓存一致")
    func durationFormattingAndLocalMetadataStore() {
        #expect(VoiceMessageBubble.formatSeconds(0.4) == "1\"")
        #expect(VoiceMessageBubble.formatSeconds(14.2) == "14\"")
        #expect(VoiceMessageBubble.formatSeconds(60) == "1:00")
        #expect(VoiceMessageBubble.formatSeconds(75) == "1:15")

        let msgID = "voice-test-\(UUID().uuidString)"
        let mediaID = MediaID(uuid: UUID())
        let store = VoiceLocalMetadataStore.shared
        #expect(!store.isPlayed(messageID: msgID))
        store.markPlayed(messageID: msgID)
        #expect(store.isPlayed(messageID: msgID))

        let bars: [UInt8] = Array(repeating: 128, count: VoiceWaveformSampler.barCount)
        store.saveWaveform(bars, for: mediaID)
        #expect(store.waveform(for: mediaID) == bars)
    }

    @Test("占位波形对同一 mediaID 确定稳定")
    func placeholderWaveformIsDeterministic() {
        let a = VoiceWaveformSampler.placeholder(for: "media-abc")
        let b = VoiceWaveformSampler.placeholder(for: "media-abc")
        let c = VoiceWaveformSampler.placeholder(for: "media-xyz")
        #expect(a == b)
        #expect(a != c)
        #expect(a.count == VoiceWaveformSampler.barCount)
    }
}
