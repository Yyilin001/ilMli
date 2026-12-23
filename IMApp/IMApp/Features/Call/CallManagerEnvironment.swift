import SwiftUI

/// 全局 `AppCallManager` 注入环境键。
///
/// iOS 视频通话退后台策略：在 `AppCallManager` 监听 `didEnterBackground` / `willEnterForeground`
/// 自动暂停与恢复本地摄像头轨（避免系统挂起画面冻结并配合 `UIBackgroundModes: audio` 保活语音，
/// 无需受限的 `com.apple.developer.avfoundation.multitasking-camera-access` 特殊权限）。
private struct AppCallManagerKey: EnvironmentKey {
    static let defaultValue: AppCallManager? = nil
}

extension EnvironmentValues {
    var callManager: AppCallManager? {
        get { self[AppCallManagerKey.self] }
        set { self[AppCallManagerKey.self] = newValue }
    }
}
