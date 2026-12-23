import Foundation
import IMClientKit

extension Notification.Name {
    static let imCallDidAcquireAudio = Notification.Name("com.stskcxfz.imapp.callDidAcquireAudio")
    static let imCallDidReleaseAudio = Notification.Name("com.stskcxfz.imapp.callDidReleaseAudio")
}

/// 音视频通话与语音消息播录之间的互斥仲裁器。
///
/// - 来电/外呼启动时：立刻停止正在播放的语音消息、通知语音录制器取消，并锁定 `VoiceAudioSessionCoordinator` 避免误关通话音频会话；
/// - 挂断结束后：解锁 `VoiceAudioSessionCoordinator`，恢复普通语音消息的播录能力。
final class AppCallAudioArbitrator: CallAudioArbitrating, Sendable {
    func acquireAudioForCall(isVideo: Bool) async {
        await MainActor.run {
            VoiceAudioSessionCoordinator.shared.isCallActive = true
            VoiceMessagePlaybackController.shared.stop()
            NotificationCenter.default.post(name: .imCallDidAcquireAudio, object: nil)
        }
    }

    func releaseAudioAfterCall() async {
        await MainActor.run {
            VoiceAudioSessionCoordinator.shared.isCallActive = false
            NotificationCenter.default.post(name: .imCallDidReleaseAudio, object: nil)
        }
    }
}
