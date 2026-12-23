import Foundation
import IMCore

/// 仅用于本机提示，通话信令不携带具体的权限状态。
public enum CallMediaPermissionError: LocalizedError, Equatable, Sendable {
    case microphoneDenied
    case cameraDenied

    public var message: String {
        switch self {
        case .microphoneDenied: "请在系统设置中允许访问麦克风后再通话"
        case .cameraDenied: "请在系统设置中允许访问摄像头后再视频通话"
        }
    }

    public var errorDescription: String? { message }
}

/// 客户端媒体面连接状态（由 `RTCClientTransport` 实现汇报，如 `LiveKitRTCTransport`）。
public enum RTCConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case reconnecting
}

/// 媒体面实时事件流（屏蔽底层 LiveKit SDK 细节）。
public enum RTCTransportEvent: Equatable, Sendable {
    case connectionStateChanged(RTCConnectionState)
    case remoteParticipantJoined(identity: String)
    case remoteParticipantLeft(identity: String)
    case remoteVideoAvailabilityChanged(available: Bool)
    case remoteAudioMutedChanged(muted: Bool)
    case localVideoAvailabilityChanged(available: Bool)
    case networkQualityChanged(isPoor: Bool)
    case disconnected(reason: String?, roomDeleted: Bool = false)
}

/// 纯 Swift 媒体传输抽象协议：`IMClientKit` 仅依赖本协议，完全不 `import LiveKit`。
public protocol RTCClientTransport: Sendable {
    /// 异步媒体事件流。
    var events: AsyncStream<RTCTransportEvent> { get }
    /// 在拨号或加入媒体房间前检查采集权限，不启动采集。
    func prepareMedia(for kind: CallKind) async throws
    /// 使用服务端签发的短期 `CallMediaGrant` 连接 SFU 房间并发布初始音视频轨。
    func connect(grant: CallMediaGrant, initialKind: CallKind) async throws
    /// 使用续签的新票据重连媒体房间。
    func reconnect(grant: CallMediaGrant) async throws
    /// 断开并释放全部本地音视频采集与渲染资源。
    func disconnect() async
    /// 切换本地麦克风静音。
    func setMicrophoneMuted(_ muted: Bool) async throws
    /// 开启或关闭本地摄像头采集与发布。
    func setCameraEnabled(_ enabled: Bool) async throws
    /// 切换前后置摄像头（仅 iOS 有效，macOS 为无操作）。
    func switchCamera() async throws
    /// 切换扬声器 / 听筒（仅 iOS 有效）。
    func setSpeakerEnabled(_ enabled: Bool) async throws
}

/// 音频互斥仲裁协议：来电或通话建立时通知语音消息播放/录制立即停止，挂断后归还。
public protocol CallAudioArbitrating: Sendable {
    func acquireAudioForCall(isVideo: Bool) async
    func releaseAudioAfterCall() async
}

/// 默认空实现。
public struct NoopCallAudioArbitrator: CallAudioArbitrating {
    public init() {}
    public func acquireAudioForCall(isVideo: Bool) async {}
    public func releaseAudioAfterCall() async {}
}
