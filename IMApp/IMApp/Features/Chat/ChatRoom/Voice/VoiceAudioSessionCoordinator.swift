import AVFoundation
import Foundation
#if os(iOS)
import UIKit
#endif

/// 统一管理麦克风权限、音频会话（录音 / 扬声器 / 听筒）、距离传感器贴耳切换及系统中断。
@MainActor
final class VoiceAudioSessionCoordinator {
    enum Mode: Equatable {
        case idle
        case recording
        case playback(earpiece: Bool)
    }

    static let shared = VoiceAudioSessionCoordinator()

    private(set) var mode: Mode = .idle
    /// 实时音视频通话激活期间由通话链路独占系统音频会话，防止语音消息逻辑误停会话。
    var isCallActive: Bool = false
    var onInterruptionBegan: (@MainActor () -> Void)?
    var onRouteUnavailable: (@MainActor () -> Void)?
    var onProximityChanged: (@MainActor (Bool) -> Void)?

    #if os(iOS)
    private var observers: [NSObjectProtocol] = []
    #endif

    private init() {
        #if os(iOS)
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw),
                  type == .began else { return }
            Task { @MainActor [weak self] in
                self?.onInterruptionBegan?()
            }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .oldDeviceUnavailable else { return }
            Task { @MainActor [weak self] in
                self?.onRouteUnavailable?()
            }
        })
        observers.append(center.addObserver(
            forName: UIDevice.proximityStateDidChangeNotification,
            object: UIDevice.current,
            queue: .main
        ) { [weak self] _ in
            let isNear = UIDevice.current.proximityState
            Task { @MainActor [weak self] in
                self?.onProximityChanged?(isNear)
            }
        })
        #endif
    }

    /// 跨平台请求麦克风权限（iOS 17+ `AVAudioApplication`；macOS `AVCaptureDevice`）。
    static func requestMicrophonePermission() async -> Bool {
        #if os(iOS)
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await AVAudioApplication.requestRecordPermission()
        @unknown default:
            return false
        }
        #elseif os(macOS)
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        @unknown default:
            return false
        }
        #else
        return false
        #endif
    }

    /// 当前是否连接了耳机或蓝牙音频输出（有外接耳机时不强制切听筒）。
    var hasExternalAudioOutput: Bool {
        #if os(iOS)
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return outputs.contains { port in
            switch port.portType {
            case .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio, .carAudio, .airPlay:
                return true
            default:
                return false
            }
        }
        #else
        return true
        #endif
    }

    func markRecordingActive() {
        #if os(iOS)
        UIDevice.current.isProximityMonitoringEnabled = false
        #endif
        mode = .recording
    }

    func activateRecording() throws {
        guard !isCallActive else { return }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothHFP]
        )
        try session.setActive(true, options: [])
        UIDevice.current.isProximityMonitoringEnabled = false
        #endif
        mode = .recording
    }

    func activatePlayback(earpiece: Bool) throws {
        guard !isCallActive else { return }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        let effectiveEarpiece = earpiece && !hasExternalAudioOutput
        if effectiveEarpiece {
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP])
            try session.overrideOutputAudioPort(.none)
        } else {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.overrideOutputAudioPort(.none)
        }
        try session.setActive(true, options: [])
        UIDevice.current.isProximityMonitoringEnabled = !hasExternalAudioOutput
        mode = .playback(earpiece: effectiveEarpiece)
        #else
        mode = .playback(earpiece: false)
        #endif
    }

    func deactivate() {
        #if os(iOS)
        UIDevice.current.isProximityMonitoringEnabled = false
        if mode != .idle && !isCallActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
        mode = .idle
    }
}
