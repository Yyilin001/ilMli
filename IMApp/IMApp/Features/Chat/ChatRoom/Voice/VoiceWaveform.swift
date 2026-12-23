import AVFoundation
import Foundation
import IMCore

/// 语音波形采样、归一化及音频文件离线包络提取。
enum VoiceWaveformSampler {
    static let barCount = 32

    /// 将 `AVAudioRecorder` 返回的分贝值（通常 `-60...0 dB`）映射为 `0...1` 的平滑视觉高度。
    static func normalizedLevel(fromDecibels dB: Float) -> Float {
        guard dB.isFinite else { return 0.08 }
        let floorDB: Float = -52
        let clamped = max(floorDB, min(0, dB))
        let linear = (clamped - floorDB) / -floorDB
        // 轻微开方压缩动态范围，使人声对话波峰更直观
        return max(0.08, min(1.0, sqrt(linear)))
    }

    /// 将任意长度的浮点电平序列重采样为固定 `barCount` 根 `0...255` 归一化波形。
    static func downsample(_ samples: [Float], to count: Int = barCount) -> [UInt8] {
        guard count > 0 else { return [] }
        guard !samples.isEmpty else { return Array(repeating: 48, count: count) }
        var result = [UInt8]()
        result.reserveCapacity(count)
        let total = samples.count
        for index in 0..<count {
            let start = (index * total) / count
            let end = max(start + 1, ((index + 1) * total) / count)
            var peak: Float = 0
            for i in start..<min(end, total) {
                peak = max(peak, samples[i])
            }
            let clamped = max(0.08, min(1.0, peak))
            result.append(UInt8((clamped * 255).rounded()))
        }
        return result
    }

    /// 离线扫描本地音频文件生成固定 `barCount` 根归一化波形（后台线程安全）。
    nonisolated static func extractWaveform(from fileURL: URL, count: Int = barCount) async -> [UInt8]? {
        guard count > 0 else { return nil }
        return await Task.detached(priority: .utility) {
            do {
                let file = try AVAudioFile(forReading: fileURL)
                let totalFrames = AVAudioFrameCount(max(0, file.length))
                guard totalFrames > 0 else { return nil }
                let format = file.processingFormat
                let chunkSize = max(1, Int(totalFrames) / count)
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(min(chunkSize, 16_384))) else {
                    return nil
                }
                var peaks = [Float](repeating: 0, count: count)
                var currentFrame = 0
                let channelCount = Int(format.channelCount)
                while currentFrame < Int(totalFrames) {
                    if Task.isCancelled { return nil }
                    let remaining = Int(totalFrames) - currentFrame
                    let toRead = AVAudioFrameCount(min(Int(buffer.frameCapacity), remaining))
                    try file.read(into: buffer, frameCount: toRead)
                    let readCount = Int(buffer.frameLength)
                    guard readCount > 0, let channelData = buffer.floatChannelData else { break }
                    for i in 0..<readCount {
                        let bucket = min(count - 1, (currentFrame + i) * count / Int(totalFrames))
                        var samplePeak: Float = 0
                        for ch in 0..<channelCount {
                            samplePeak = max(samplePeak, abs(channelData[ch][i]))
                        }
                        if samplePeak > peaks[bucket] {
                            peaks[bucket] = samplePeak
                        }
                    }
                    currentFrame += readCount
                }
                let maxPeak = max(0.05, peaks.max() ?? 1.0)
                return peaks.map { value in
                    let normalized = max(0.10, min(1.0, sqrt(value / maxPeak)))
                    return UInt8((normalized * 255).rounded())
                }
            } catch {
                return nil
            }
        }.value
    }

    /// 未下载或无波形时的稳定占位波形（基于 `mediaID` 生成，视觉自然且不闪烁）。
    static func placeholder(for seed: String, count: Int = barCount) -> [UInt8] {
        var state: UInt64 = 14695981039346656037
        for byte in seed.utf8 {
            state ^= UInt64(byte)
            state &*= 1099511628211
        }
        var bars = [UInt8]()
        bars.reserveCapacity(count)
        for index in 0..<count {
            state ^= state >> 12
            state ^= state << 25
            state ^= state >> 27
            let rand = Double((state &* 2685821657736338717) & 0xFFFF) / 65535.0
            let envelope = sin(Double(index + 1) / Double(count + 1) * .pi)
            let value = max(0.18, min(0.88, 0.22 + envelope * (0.28 + rand * 0.42)))
            bars.append(UInt8((value * 255).rounded()))
        }
        return bars
    }
}

/// 轻量持久化已听语音标记与波形缓存（按上限裁剪，避免 UserDefaults 膨胀）。
@MainActor
final class VoiceLocalMetadataStore {
    static let shared = VoiceLocalMetadataStore()

    private let playedKey = "im.voice.playedMessageIDs.v1"
    private let waveformKey = "im.voice.waveforms.v1"
    private let maxPlayedEntries = 1_000
    private let maxWaveformEntries = 400

    private var playedOrder: [String]
    private(set) var playedSet: Set<String>
    private var waveformOrder: [String]
    private var waveformMap: [String: [UInt8]]

    private init() {
        let defaults = UserDefaults.standard
        let savedPlayed = defaults.stringArray(forKey: playedKey) ?? []
        self.playedOrder = savedPlayed
        self.playedSet = Set(savedPlayed)

        if let savedWaveforms = defaults.dictionary(forKey: waveformKey) as? [String: Data] {
            var map: [String: [UInt8]] = [:]
            var order: [String] = []
            for (key, data) in savedWaveforms {
                map[key] = Array(data)
                order.append(key)
            }
            self.waveformMap = map
            self.waveformOrder = order
        } else {
            self.waveformMap = [:]
            self.waveformOrder = []
        }
    }

    func isPlayed(messageID: String) -> Bool {
        playedSet.contains(messageID)
    }

    func markPlayed(messageID: String) {
        guard playedSet.insert(messageID).inserted else { return }
        playedOrder.append(messageID)
        if playedOrder.count > maxPlayedEntries {
            let overflow = playedOrder.count - maxPlayedEntries
            let removed = playedOrder.prefix(overflow)
            playedOrder.removeFirst(overflow)
            for id in removed { playedSet.remove(id) }
        }
        UserDefaults.standard.set(playedOrder, forKey: playedKey)
    }

    func waveform(for mediaID: MediaID) -> [UInt8]? {
        waveformMap[mediaID.rawValue]
    }

    func saveWaveform(_ bars: [UInt8], for mediaID: MediaID) {
        let key = mediaID.rawValue
        if waveformMap[key] == nil {
            waveformOrder.append(key)
        }
        waveformMap[key] = bars
        if waveformOrder.count > maxWaveformEntries {
            let overflow = waveformOrder.count - maxWaveformEntries
            let removed = waveformOrder.prefix(overflow)
            waveformOrder.removeFirst(overflow)
            for old in removed { waveformMap.removeValue(forKey: old) }
        }
        let encoded = waveformMap.mapValues { Data($0) }
        UserDefaults.standard.set(encoded, forKey: waveformKey)
    }
}
