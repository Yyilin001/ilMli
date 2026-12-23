import AVFoundation
import CallKit
import Flutter
import UIKit

/// First-party iOS CallKit + AVAudioSession bridge for Flutter (`com.stskcxfz.im/call`).
///
/// Mirrors native iOS `IMApp` audio arbitration:
/// - LiveKit audio auto-activation MUST stay disabled in Dart.
/// - Dart waits for `onAudioSessionActivated` emitted strictly from `provider(_:didActivate:)`.
final class IMCallPlatformChannel: NSObject, CXProviderDelegate {
  static let channelName = "com.stskcxfz.im/call"

  private let channel: FlutterMethodChannel
  private let provider: CXProvider
  private let callController = CXCallController()
  /// Tracks active CallKit UUIDs reported to `CXProvider` so `reportCallEnded`
  /// is idempotent and ends directly via `provider.reportCall(with:endedAt:reason:)`
  /// (matching native iOS `CallKitSystemPresenter`, with zero `CXEndCallAction`
  /// XPC round-trip delay or circular `onNativeEndCall` echo).
  private var activeCallUUIDs: Set<UUID> = []
  /// Tracks incoming calls answered from Flutter's in-app UI so CallKit's
  /// `perform CXAnswerCallAction` activates AVAudioSession without re-invoking
  /// `onNativeAnswerCall` back into Dart.
  private var inAppAnsweringUUIDs: Set<UUID> = []
  /// Tracks whether each CallKit-registered call has video so `CXAnswerCallAction`
  /// configures `.videoChat` instead of hardcoding `.voiceChat`.
  private var hasVideoByUUID: [UUID: Bool] = [:]
  /// Tracks calls handled directly in-app (foreground active or CN/simulator fallback)
  /// without activating CallKit's system call UI.
  private var directAudioUUIDs: Set<UUID> = []
  private var directAudioGeneration: UInt64 = 0
  private let directAudioQueue = DispatchQueue(label: "com.stskcxfz.flutterim.directCallAudio", qos: .userInitiated)

  private var isAppForegroundActive: Bool {
    UIApplication.shared.applicationState == .active
  }

  init(messenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)

    let config = CXProviderConfiguration()
    config.supportsVideo = true
    config.maximumCallsPerCallGroup = 1
    config.maximumCallGroups = 1
    config.supportedHandleTypes = [.generic]
    config.includesCallsInRecents = false
    self.provider = CXProvider(configuration: config)

    super.init()
    self.provider.setDelegate(self, queue: .main)
    self.channel.setMethodCallHandler(handle)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = (call.arguments as? [String: Any]) ?? [:]
    switch call.method {
    case "reportIncomingCall":
      guard let rawId = args["callId"] as? String,
            let uuid = UUID(uuidString: rawId) else {
        result(FlutterError(code: "INVALID_ARG", message: "Invalid callId", details: nil))
        return
      }
      if activeCallUUIDs.contains(uuid) {
        result(nil)
        return
      }
      if isAppForegroundActive {
        // App is already active in foreground: let Flutter's in-app call overlay handle the call
        // without activating iOS's system CallKit banner / Dynamic Island.
        result(nil)
        return
      }
      let callerName = (args["callerDisplayName"] as? String) ?? "来电"
      let isVideo = (args["isVideo"] as? Bool) ?? false
      let update = CXCallUpdate()
      update.remoteHandle = CXHandle(type: .generic, value: callerName)
      update.localizedCallerName = callerName
      update.hasVideo = isVideo
      update.supportsHolding = false
      update.supportsGrouping = false
      update.supportsUngrouping = false
      provider.reportNewIncomingCall(with: uuid, update: update) { error in
        DispatchQueue.main.async {
          if error == nil {
            self.activeCallUUIDs.insert(uuid)
            self.hasVideoByUUID[uuid] = isVideo
          }
          // Never fail Dart on CN CallKit restriction or simulator; in-app UI still runs.
          result(nil)
        }
      }

    case "reportOutgoingCallStarted":
      guard let rawId = args["callId"] as? String,
            let uuid = UUID(uuidString: rawId) else {
        result(FlutterError(code: "INVALID_ARG", message: "Invalid callId", details: nil))
        return
      }
      if activeCallUUIDs.contains(uuid) || directAudioUUIDs.contains(uuid) {
        result(nil)
        return
      }
      let calleeName = (args["calleeDisplayName"] as? String) ?? "通话"
      let isVideo = (args["isVideo"] as? Bool) ?? false
      if isAppForegroundActive {
        // App is active in foreground: activate AVAudioSession directly without CXStartCallAction
        // so the iOS system call bar / Dynamic Island is not triggered.
        activateDirectAudioSession(for: uuid, isVideo: isVideo)
        result(nil)
        return
      }
      let handle = CXHandle(type: .generic, value: calleeName)
      let startAction = CXStartCallAction(call: uuid, handle: handle)
      startAction.isVideo = isVideo
      callController.request(CXTransaction(action: startAction)) { error in
        DispatchQueue.main.async {
          if error != nil {
            // Fallback on CN/simulator where CallKit is unavailable: activate audio directly.
            self.activateDirectAudioSession(for: uuid, isVideo: isVideo)
          } else {
            self.activeCallUUIDs.insert(uuid)
            self.hasVideoByUUID[uuid] = isVideo
            self.provider.reportOutgoingCall(with: uuid, startedConnectingAt: Date())
          }
          result(nil)
        }
      }

    case "ensureCallPermissions":
      let isVideo = (args["isVideo"] as? Bool) ?? false
      AVAudioSession.sharedInstance().requestRecordPermission { micGranted in
        if !micGranted {
          DispatchQueue.main.async { result(false) }
          return
        }
        if !isVideo {
          DispatchQueue.main.async { result(true) }
          return
        }
        AVCaptureDevice.requestAccess(for: .video) { camGranted in
          DispatchQueue.main.async { result(camGranted) }
        }
      }

    case "reportIncomingCallAnswered":
      guard let rawId = args["callId"] as? String,
            let uuid = UUID(uuidString: rawId) else {
        result(nil)
        return
      }
      let isVideo = (args["isVideo"] as? Bool) ?? false
      if !activeCallUUIDs.contains(uuid) {
        // CallKit was not registered (foreground active, CN fallback, or simulator); activate directly.
        activateDirectAudioSession(for: uuid, isVideo: isVideo)
        result(nil)
        return
      }
      inAppAnsweringUUIDs.insert(uuid)
      let answerAction = CXAnswerCallAction(call: uuid)
      callController.request(CXTransaction(action: answerAction)) { error in
        DispatchQueue.main.async {
          if error != nil {
            self.inAppAnsweringUUIDs.remove(uuid)
            self.activateDirectAudioSession(for: uuid, isVideo: isVideo)
          }
          result(nil)
        }
      }

    case "reportCallConnected":
      guard let rawId = args["callId"] as? String,
            let uuid = UUID(uuidString: rawId) else {
        result(nil)
        return
      }
      let isOutgoing = (args["isOutgoing"] as? Bool) ?? true
      if isOutgoing && activeCallUUIDs.contains(uuid) {
        provider.reportOutgoingCall(with: uuid, connectedAt: Date())
      }
      result(nil)

    case "reportCallEnded":
      guard let rawId = args["callId"] as? String,
            let uuid = UUID(uuidString: rawId) else {
        result(nil)
        return
      }
      inAppAnsweringUUIDs.remove(uuid)
      hasVideoByUUID.removeValue(forKey: uuid)
      let wasActive = activeCallUUIDs.remove(uuid) != nil
      let wasDirectAudio = directAudioUUIDs.remove(uuid) != nil
      let reason = mapEndReason(args["reason"] as? String)
      if wasActive {
        // Direct provider report matches native CallKitSystemPresenter: instant,
        // non-blocking, and avoids circular CXEndCallAction -> onNativeEndCall echo.
        provider.reportCall(with: uuid, endedAt: Date(), reason: reason)
      } else if wasDirectAudio && activeCallUUIDs.isEmpty && directAudioUUIDs.isEmpty {
        deactivateDirectAudioSession()
      }
      result(nil)

    case "setSpeakerphoneOn":
      let enabled = (args["enabled"] as? Bool) ?? false
      do {
        let session = AVAudioSession.sharedInstance()
        try session.overrideOutputAudioPort(enabled ? .speaker : .none)
        result(nil)
      } catch {
        result(FlutterError(code: "AUDIO_ERROR", message: error.localizedDescription, details: nil))
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func mapEndReason(_ raw: String?) -> CXCallEndedReason {
    switch raw {
    case "failed": return .failed
    case "missed", "cancelled", "rejected": return .unanswered
    case "answeredElsewhere": return .answeredElsewhere
    default: return .remoteEnded
    }
  }

  // MARK: - CXProviderDelegate

  func providerDidReset(_ provider: CXProvider) {
    activeCallUUIDs.removeAll()
    inAppAnsweringUUIDs.removeAll()
    hasVideoByUUID.removeAll()
    if directAudioUUIDs.isEmpty {
      DispatchQueue.main.async {
        self.channel.invokeMethod("onAudioSessionDeactivated", arguments: nil)
      }
    }
  }

  func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
    configureCallAudioSession(isVideo: hasVideoByUUID[action.callUUID] ?? action.isVideo)
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    configureCallAudioSession(isVideo: hasVideoByUUID[action.callUUID] ?? false)
    let answeredInApp = inAppAnsweringUUIDs.remove(action.callUUID) != nil
    if !answeredInApp {
      DispatchQueue.main.async {
        self.channel.invokeMethod("onNativeAnswerCall", arguments: ["callId": action.callUUID.uuidString.lowercased()])
      }
    }
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
    activeCallUUIDs.remove(action.callUUID)
    inAppAnsweringUUIDs.remove(action.callUUID)
    hasVideoByUUID.removeValue(forKey: action.callUUID)
    DispatchQueue.main.async {
      self.channel.invokeMethod("onNativeEndCall", arguments: ["callId": action.callUUID.uuidString.lowercased()])
    }
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
    DispatchQueue.main.async {
      self.channel.invokeMethod("onNativeMuteChanged", arguments: [
        "callId": action.callUUID.uuidString.lowercased(),
        "muted": action.isMuted,
      ])
    }
    action.fulfill()
  }

  func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
    DispatchQueue.main.async {
      self.channel.invokeMethod("onAudioSessionActivated", arguments: nil)
    }
  }

  func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
    DispatchQueue.main.async {
      self.channel.invokeMethod("onAudioSessionDeactivated", arguments: nil)
    }
  }

  private func activateDirectAudioSession(for uuid: UUID, isVideo: Bool) {
    directAudioGeneration &+= 1
    let generation = directAudioGeneration
    directAudioUUIDs.insert(uuid)
    directAudioQueue.async { [weak self] in
      self?.configureCallAudioSession(isVideo: isVideo)
      try? AVAudioSession.sharedInstance().setActive(true)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.directAudioGeneration == generation else { return }
        self.channel.invokeMethod("onAudioSessionActivated", arguments: nil)
      }
    }
  }

  private func deactivateDirectAudioSession() {
    directAudioGeneration &+= 1
    let generation = directAudioGeneration
    directAudioQueue.async { [weak self] in
      DispatchQueue.main.async { [weak self] in
        guard let self,
              self.directAudioGeneration == generation,
              self.directAudioUUIDs.isEmpty,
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

  private func configureCallAudioSession(isVideo: Bool = false) {
    let session = AVAudioSession.sharedInstance()
    let mode: AVAudioSession.Mode = isVideo ? .videoChat : .voiceChat
    let options: AVAudioSession.CategoryOptions = isVideo
      ? [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker]
      : [.allowBluetooth, .allowBluetoothA2DP]
    try? session.setCategory(.playAndRecord, mode: mode, options: options)
  }
}
