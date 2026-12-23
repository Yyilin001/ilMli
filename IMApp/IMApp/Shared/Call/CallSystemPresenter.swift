import Foundation
import IMClientKit
import IMCore
import UserNotifications
#if os(iOS)
import AVFoundation
import CallKit
import PushKit
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// 系统级来电/外呼呈现策略（纯函数，便于单元测试覆盖）。
enum CallSystemPresentationPolicy {
    /// 判断是否应当激活系统呼叫界面（CallKit 系统呼叫栏或本地来电通知）。
    ///
    /// - 规则：
    ///   1. VoIP Push 唤醒必须始终上报 CallKit（iOS 13+ 硬性要求）。
    ///   2. 应用已在前台活跃时，由应用内通话界面直接承接，不激活系统呼叫栏或本地通知横幅。
    ///   3. 应用在后台或非活跃状态时，上报系统呼叫界面。
    static func shouldPresentSystemCallUI(
        isAppForegroundActive: Bool,
        isVoIPPush: Bool = false
    ) -> Bool {
        if isVoIPPush {
            return true
        }
        return !isAppForegroundActive
    }
}

@MainActor
private var isCurrentApplicationForegroundActive: Bool {
    #if os(iOS)
    UIApplication.shared.applicationState == .active
    #elseif os(macOS)
    NSApplication.shared.isActive
    #else
    false
    #endif
}

/// iOS 系统级通话唤醒与来电展示模式。
enum CallSystemPresentationMode: String, Sendable {
    /// 海外 / 开发者模式：PushKit VoIP + CallKit 系统级原生来电锁屏接听。
    case callKit
    /// 国区 App Store 兼容 / macOS 模式：Time-Sensitive APNs + 应用内悬浮来电横幅。
    case fallback

    static func resolve(bundle: Bundle = .main) -> CallSystemPresentationMode {
        #if os(iOS)
        let raw = (bundle.object(forInfoDictionaryKey: "IMCallKitMode") as? String)?.lowercased() ?? "auto"
        switch raw {
        case "callkit": return .callKit
        case "fallback", "disabled": return .fallback
        default:
            // auto：中国大陆区域默认降级为 fallback，非 CN 区域启用 CallKit
            if Locale.current.region?.identifier.uppercased() == "CN" {
                return .fallback
            }
            return .callKit
        }
        #else
        return .fallback
        #endif
    }
}

/// VoIP / 通知触发的来电载荷。
struct SystemIncomingCallPayload: Sendable {
    let callID: CallID
    let roomID: RoomID
    let callerUserID: UserID
    let callerDisplayName: String
    let kind: CallKind
    let ringDeadlineUnixMilliseconds: Int64
}

/// 系统级来电呈现抽象回调（交由 `AppCallManager` 驱动状态机）。
@MainActor
protocol CallSystemPresenterDelegate: AnyObject {
    func systemPresenterDidReceiveVoIPToken(_ hexToken: String)
    func systemPresenterDidReceiveIncomingPush(_ payload: SystemIncomingCallPayload)
    func systemPresenterDidAnswerCall(_ callID: CallID)
    func systemPresenterDidEndCall(_ callID: CallID)
    func systemPresenterDidSetMuted(_ muted: Bool, for callID: CallID)
    func systemPresenterDidActivateAudioSession()
    func systemPresenterDidDeactivateAudioSession()
}

/// 双模式系统来电呈现协议（屏蔽 CallKit 与国区 Fallback 差异）。
@MainActor
protocol CallSystemPresenting: AnyObject {
    var mode: CallSystemPresentationMode { get }
    var delegate: (any CallSystemPresenterDelegate)? { get set }
    func start()
    func reportIncomingCall(_ payload: SystemIncomingCallPayload, completion: (@Sendable () -> Void)?)
    func reportOutgoingCallStarted(callID: CallID, peerName: String, hasVideo: Bool)
    func reportOutgoingCallConnected(callID: CallID)
    /// 应用内点击接听时，交由 CallKit 发起 `CXAnswerCallAction` 以确保系统激活 `AVAudioSession`。
    /// 返回 `true` 表示已交由系统回调驱动接听；返回 `false` 表示直接走应用内接听。
    func requestAnswerCall(callID: CallID) -> Bool
    func reportCallEnded(callID: CallID, reason: CallEndReason)
}

// MARK: - Fallback Presenter (China Mainland iOS & macOS)

@MainActor
final class FallbackCallSystemPresenter: CallSystemPresenting {
    let mode: CallSystemPresentationMode = .fallback
    weak var delegate: (any CallSystemPresenterDelegate)?

    func start() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func reportIncomingCall(_ payload: SystemIncomingCallPayload, completion: (@Sendable () -> Void)?) {
        #if os(macOS)
        presentMacIncomingWindowIfNeeded()
        #endif
        guard CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: isCurrentApplicationForegroundActive,
            isVoIPPush: false
        ) else {
            completion?()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = payload.callerDisplayName
        content.body = payload.kind.isVideo ? "邀请你进行视频通话" : "邀请你进行语音通话"
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = [
            "im_call_id": payload.callID.rawValue,
            "im_room_id": payload.roomID.rawValue,
            "im_caller_user_id": payload.callerUserID.rawValue,
            "im_call_kind": payload.kind.isVideo ? "video" : "audio",
        ]
        let request = UNNotificationRequest(
            identifier: "im.call.\(payload.callID.rawValue)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in
            completion?()
        }
    }

    func reportOutgoingCallStarted(callID: CallID, peerName: String, hasVideo: Bool) {}
    func reportOutgoingCallConnected(callID: CallID) {}
    func requestAnswerCall(callID: CallID) -> Bool { false }

    func reportCallEnded(callID: CallID, reason: CallEndReason) {
        let id = "im.call.\(callID.rawValue)"
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    #if os(macOS)
    private func presentMacIncomingWindowIfNeeded() {
        for window in NSApplication.shared.windows where window.canBecomeMain {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        }
        if !NSApplication.shared.isActive {
            _ = NSApplication.shared.requestUserAttention(.criticalRequest)
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        NSSound.beep()
    }
    #endif
}

// MARK: - CallKit + PushKit VoIP Presenter (iOS Global / Dev)

#if os(iOS)
@MainActor
final class CallKitSystemPresenter: NSObject, CallSystemPresenting {
    let mode: CallSystemPresentationMode = .callKit
    weak var delegate: (any CallSystemPresenterDelegate)?

    private let provider: CXProvider
    private let callController = CXCallController()
    private var pushRegistry: PKPushRegistry?
    private var activeCallUUIDs: [CallID: UUID] = [:]
    private var uuidToCallID: [UUID: CallID] = [:]
    private var hasVideoByUUID: [UUID: Bool] = [:]
    private var answeredByCallKit: Set<CallID> = []
    /// 前台未注册 CallKit、直接激活 `AVAudioSession` 的通话集合。
    private var directAudioCallIDs: Set<CallID> = []
    /// 前台来电（未注册 CallKit）等待用户点击应用内接听时的媒体类型记录。
    private var pendingDirectIncomingHasVideo: [CallID: Bool] = [:]
    private var directAudioGeneration: UInt64 = 0
    private let directAudioQueue = DispatchQueue(label: "com.stskcxfz.imapp.directCallAudio", qos: .userInitiated)

    override init() {
        let config = CXProviderConfiguration()
        config.supportsVideo = true
        config.maximumCallsPerCallGroup = 1
        config.maximumCallGroups = 1
        config.supportedHandleTypes = [.generic]
        config.includesCallsInRecents = false
        self.provider = CXProvider(configuration: config)
        super.init()
        self.provider.setDelegate(self, queue: .main)
    }

    func start() {
        guard pushRegistry == nil else { return }
        let registry = PKPushRegistry(queue: .main)
        registry.delegate = self
        registry.desiredPushTypes = [.voIP]
        pushRegistry = registry
    }

    func reportIncomingCall(_ payload: SystemIncomingCallPayload, completion: (@Sendable () -> Void)?) {
        reportIncomingCall(payload, isVoIPPush: false, completion: completion)
    }

    private func reportIncomingCall(
        _ payload: SystemIncomingCallPayload,
        isVoIPPush: Bool,
        completion: (@Sendable () -> Void)?
    ) {
        if activeCallUUIDs[payload.callID] != nil {
            completion?()
            return
        }
        guard CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: isCurrentApplicationForegroundActive,
            isVoIPPush: isVoIPPush
        ) else {
            pendingDirectIncomingHasVideo[payload.callID] = payload.kind.isVideo
            completion?()
            return
        }
        pendingDirectIncomingHasVideo.removeValue(forKey: payload.callID)
        let uuid = callUUID(for: payload.callID)
        hasVideoByUUID[uuid] = payload.kind.isVideo
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: payload.callerDisplayName)
        update.localizedCallerName = payload.callerDisplayName
        update.hasVideo = payload.kind.isVideo
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false

        provider.reportNewIncomingCall(with: uuid, update: update) { _ in
            completion?()
        }
    }

    func reportOutgoingCallStarted(callID: CallID, peerName: String, hasVideo: Bool) {
        if activeCallUUIDs[callID] != nil || directAudioCallIDs.contains(callID) { return }
        guard CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: isCurrentApplicationForegroundActive,
            isVoIPPush: false
        ) else {
            directAudioCallIDs.insert(callID)
            activateDirectAudioSession(hasVideo: hasVideo)
            return
        }
        let uuid = callUUID(for: callID)
        hasVideoByUUID[uuid] = hasVideo
        let handle = CXHandle(type: .generic, value: peerName)
        let action = CXStartCallAction(call: uuid, handle: handle)
        action.isVideo = hasVideo
        let transaction = CXTransaction(action: action)
        callController.request(transaction) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor [weak self] in
                guard let self, self.activeCallUUIDs.removeValue(forKey: callID) == uuid else { return }
                self.uuidToCallID.removeValue(forKey: uuid)
                self.hasVideoByUUID.removeValue(forKey: uuid)
                self.directAudioCallIDs.insert(callID)
                self.activateDirectAudioSession(hasVideo: hasVideo)
            }
        }
        provider.reportOutgoingCall(with: uuid, startedConnectingAt: Date())
    }

    func reportOutgoingCallConnected(callID: CallID) {
        guard let uuid = activeCallUUIDs[callID] else { return }
        provider.reportOutgoingCall(with: uuid, connectedAt: Date())
    }

    func requestAnswerCall(callID: CallID) -> Bool {
        if let uuid = activeCallUUIDs[callID] {
            guard !answeredByCallKit.contains(callID) else {
                return false
            }
            let action = CXAnswerCallAction(call: uuid)
            callController.request(CXTransaction(action: action)) { [weak self] error in
                guard error != nil else { return }
                Task { @MainActor [weak self] in
                    guard let self, self.activeCallUUIDs[callID] == uuid, !self.answeredByCallKit.contains(callID) else { return }
                    self.delegate?.systemPresenterDidAnswerCall(callID)
                }
            }
            return true
        }
        // 前台来电未注册 CallKit：接听时直接激活应用内音频会话，避免 LiveKit 等待 CallKit didActivate 超时。
        if !directAudioCallIDs.contains(callID) {
            let hasVideo = pendingDirectIncomingHasVideo.removeValue(forKey: callID) ?? false
            directAudioCallIDs.insert(callID)
            activateDirectAudioSession(hasVideo: hasVideo)
        }
        return false
    }

    func reportCallEnded(callID: CallID, reason: CallEndReason) {
        answeredByCallKit.remove(callID)
        pendingDirectIncomingHasVideo.removeValue(forKey: callID)
        if directAudioCallIDs.remove(callID) != nil {
            if directAudioCallIDs.isEmpty && activeCallUUIDs.isEmpty {
                deactivateDirectAudioSession()
            }
            return
        }
        guard let uuid = activeCallUUIDs.removeValue(forKey: callID) else { return }
        uuidToCallID.removeValue(forKey: uuid)
        hasVideoByUUID.removeValue(forKey: uuid)
        let cxReason: CXCallEndedReason
        switch reason {
        case .completed, .cancelled, .rejected: cxReason = .remoteEnded
        case .missed: cxReason = .unanswered
        case .busy: cxReason = .declinedElsewhere
        case .answeredElsewhere: cxReason = .answeredElsewhere
        case .failed: cxReason = .failed
        }
        provider.reportCall(with: uuid, endedAt: Date(), reason: cxReason)
    }

    private func activateDirectAudioSession(hasVideo: Bool) {
        directAudioGeneration &+= 1
        let generation = directAudioGeneration
        directAudioQueue.async { [weak self] in
            let session = AVAudioSession.sharedInstance()
            let mode: AVAudioSession.Mode = hasVideo ? .videoChat : .voiceChat
            try? session.setCategory(.playAndRecord, mode: mode, options: [.allowBluetoothHFP, .allowBluetoothA2DP])
            try? session.setActive(true)
            Task { @MainActor [weak self] in
                guard let self, self.directAudioGeneration == generation else { return }
                self.delegate?.systemPresenterDidActivateAudioSession()
            }
        }
    }

    private func deactivateDirectAudioSession() {
        directAudioGeneration &+= 1
        let generation = directAudioGeneration
        delegate?.systemPresenterDidDeactivateAudioSession()
        directAudioQueue.async { [weak self] in
            Task { @MainActor [weak self] in
                guard let self,
                      self.directAudioGeneration == generation,
                      self.directAudioCallIDs.isEmpty,
                      self.activeCallUUIDs.isEmpty else {
                    return
                }
                self.directAudioQueue.async {
                    let session = AVAudioSession.sharedInstance()
                    try? session.overrideOutputAudioPort(.none)
                    try? session.setActive(false, options: .notifyOthersOnDeactivation)
                }
            }
        }
    }

    private func configureCallKitAudioSession(hasVideo: Bool) {
        // CallKit 接管音频会话激活：App 必须在 action.fulfill() 前仅配置 category 与 mode，
        // 严禁手动 setActive(true)，由系统回调 provider(_:didActivate:) 统一激活。
        let session = AVAudioSession.sharedInstance()
        let mode: AVAudioSession.Mode = hasVideo ? .videoChat : .voiceChat
        try? session.setCategory(.playAndRecord, mode: mode, options: [.allowBluetoothHFP, .allowBluetoothA2DP])
    }

    private func callUUID(for callID: CallID) -> UUID {
        if let existing = activeCallUUIDs[callID] { return existing }
        let uuid = callID.uuidValue ?? UUID()
        activeCallUUIDs[callID] = uuid
        uuidToCallID[uuid] = callID
        return uuid
    }
}

extension CallKitSystemPresenter: PKPushRegistryDelegate {
    nonisolated func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        guard type == .voIP else { return }
        let hex = pushCredentials.token.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            self.delegate?.systemPresenterDidReceiveVoIPToken(hex)
        }
    }

    nonisolated func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        guard type == .voIP else {
            completion()
            return
        }
        let dict = payload.dictionaryPayload
        let callIDString = (dict["call_id"] as? String) ?? UUID().uuidString
        let roomIDString = (dict["room_id"] as? String) ?? UUID().uuidString
        let callerString = (dict["caller_user_id"] as? String) ?? UUID().uuidString
        let kind: CallKind = ((dict["kind"] as? String) == "video") ? .video : .audio
        let deadlineMs = (dict["ring_deadline_ms"] as? Int64)
            ?? Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000)

        let callID = (try? CallID(callIDString)) ?? CallID(uuid: UUID())
        let roomID = (try? RoomID(roomIDString)) ?? RoomID(uuid: UUID())
        let callerUserID = (try? UserID(callerString)) ?? UserID(uuid: UUID())

        let incoming = SystemIncomingCallPayload(
            callID: callID,
            roomID: roomID,
            callerUserID: callerUserID,
            callerDisplayName: (dict["caller_name"] as? String) ?? "来电",
            kind: kind,
            ringDeadlineUnixMilliseconds: deadlineMs
        )

        // iOS 13+ 硬性要求：收到 VoIP Push 必须立即同步调 reportNewIncomingCall，
        // 即使通话可能已取消，后续再由 AppCallManager 对账并立刻调 reportCall(endedAt:reason:.remoteEnded)。
        nonisolated(unsafe) let finishPush = completion
        MainActor.assumeIsolated {
            self.reportIncomingCall(incoming, isVoIPPush: true) {
                finishPush()
            }
            self.delegate?.systemPresenterDidReceiveIncomingPush(incoming)
        }
    }
}

extension CallKitSystemPresenter: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        MainActor.assumeIsolated {
            let ids = Array(self.activeCallUUIDs.keys)
            self.activeCallUUIDs.removeAll()
            self.uuidToCallID.removeAll()
            self.hasVideoByUUID.removeAll()
            self.answeredByCallKit.removeAll()
            for id in ids {
                self.delegate?.systemPresenterDidEndCall(id)
            }
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        // 邀请已由信令发出。若对端已结束这通电话，不能再启动排队中的系统拨号。
        let uuid = action.callUUID
        let isVideo = action.isVideo
        let allowed = MainActor.assumeIsolated { () -> Bool in
            guard self.uuidToCallID[uuid] != nil else { return false }
            self.configureCallKitAudioSession(hasVideo: self.hasVideoByUUID[uuid] ?? isVideo)
            return true
        }
        guard allowed else {
            action.fail()
            return
        }
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        let uuid = action.callUUID
        MainActor.assumeIsolated {
            self.configureCallKitAudioSession(hasVideo: self.hasVideoByUUID[uuid] ?? false)
            if let callID = self.uuidToCallID[uuid] {
                self.answeredByCallKit.insert(callID)
                self.delegate?.systemPresenterDidAnswerCall(callID)
            }
        }
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        let uuid = action.callUUID
        MainActor.assumeIsolated {
            self.hasVideoByUUID.removeValue(forKey: uuid)
            if let callID = self.uuidToCallID.removeValue(forKey: uuid) {
                self.activeCallUUIDs.removeValue(forKey: callID)
                self.answeredByCallKit.remove(callID)
                self.delegate?.systemPresenterDidEndCall(callID)
            }
        }
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        let uuid = action.callUUID
        let isMuted = action.isMuted
        MainActor.assumeIsolated {
            if let callID = self.uuidToCallID[uuid] {
                self.delegate?.systemPresenterDidSetMuted(isMuted, for: callID)
            }
        }
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        MainActor.assumeIsolated {
            self.delegate?.systemPresenterDidActivateAudioSession()
        }
    }

    nonisolated func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        MainActor.assumeIsolated {
            self.delegate?.systemPresenterDidDeactivateAudioSession()
        }
    }
}
#endif
