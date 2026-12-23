import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/src/generated/im_realtime/realtime.pb.dart' as proto;

import 'session_models.dart';
import 'tls_realtime_client.dart';

/// Ephemeral LiveKit media grant (never persisted to disk).
final class ImCallMediaGrant {
  const ImCallMediaGrant({
    required this.signalingUrl,
    required this.accessToken,
    required this.expiresAtMs,
  });

  final String signalingUrl;
  final String accessToken;
  final int expiresAtMs;
}

final class ImActiveCallSnapshot {
  const ImActiveCallSnapshot({
    required this.callId,
    required this.roomId,
    required this.peerUserId,
    required this.kind,
    required this.state,
    required this.isOutgoing,
    required this.audioSessionActivated,
    this.mediaGrant,
    this.connectedAt,
    this.isMuted = false,
    this.isSpeakerOn = false,
    this.isCameraEnabled = false,
    this.pendingIncomingVideoUpgrade = false,
    this.awaitingVideoUpgradeResponse = false,
    this.ringDeadlineMs,
    this.endReason,
  });

  final CallId callId;
  final RoomId roomId;
  final UserId peerUserId;
  final CallKind kind;
  final CallState state;
  final bool isOutgoing;

  /// True only AFTER iOS `CXProviderDelegate.didActivate` or Android audio focus grant.
  /// LiveKit microphone capture MUST wait until this flag becomes true.
  final bool audioSessionActivated;
  final ImCallMediaGrant? mediaGrant;
  final DateTime? connectedAt;
  final bool isMuted;
  final bool isSpeakerOn;
  final bool isCameraEnabled;
  final bool pendingIncomingVideoUpgrade;
  final bool awaitingVideoUpgradeResponse;
  final int? ringDeadlineMs;
  final CallEndReason? endReason;

  ImActiveCallSnapshot copyWith({
    CallId? callId,
    UserId? peerUserId,
    CallKind? kind,
    CallState? state,
    bool? audioSessionActivated,
    ImCallMediaGrant? mediaGrant,
    DateTime? connectedAt,
    bool? isMuted,
    bool? isSpeakerOn,
    bool? isCameraEnabled,
    bool? pendingIncomingVideoUpgrade,
    bool? awaitingVideoUpgradeResponse,
    int? ringDeadlineMs,
    CallEndReason? endReason,
  }) {
    final nextState = state ?? this.state;
    final resolvedConnectedAt =
        connectedAt ??
        this.connectedAt ??
        (nextState == CallState.active ? DateTime.now() : null);
    return ImActiveCallSnapshot(
      callId: callId ?? this.callId,
      roomId: roomId,
      peerUserId: peerUserId ?? this.peerUserId,
      kind: kind ?? this.kind,
      state: nextState,
      isOutgoing: isOutgoing,
      audioSessionActivated:
          audioSessionActivated ?? this.audioSessionActivated,
      mediaGrant: mediaGrant ?? this.mediaGrant,
      connectedAt: resolvedConnectedAt,
      isMuted: isMuted ?? this.isMuted,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      pendingIncomingVideoUpgrade:
          pendingIncomingVideoUpgrade ?? this.pendingIncomingVideoUpgrade,
      awaitingVideoUpgradeResponse:
          awaitingVideoUpgradeResponse ?? this.awaitingVideoUpgradeResponse,
      ringDeadlineMs: ringDeadlineMs ?? this.ringDeadlineMs,
      endReason: endReason ?? this.endReason,
    );
  }
}

/// Unified audio arbitration hook ensuring calls immediately stop voice-message
/// playback and hold-to-talk recording, and restore cleanly on hangup.
abstract interface class ImVoiceAudioArbitrator {
  Future<void> suspendVoiceMessagingForCall();
  Future<void> resumeVoiceMessagingAfterCall();
}

/// First-party native CallKit (iOS) / ConnectionService (Android) bridge contract.
abstract class ImNativeCallPlatformBridge {
  Future<bool> ensureCallPermissions({required bool isVideo}) async => true;

  Future<void> reportIncomingCall({
    required CallId callId,
    required String callerDisplayName,
    required bool isVideo,
  });

  Future<void> reportIncomingCallAnswered(
    CallId callId, {
    required bool isVideo,
  }) async {
    await reportCallConnected(callId, isOutgoing: false, speakerOn: isVideo);
  }

  Future<void> reportOutgoingCallStarted({
    required CallId callId,
    required String calleeDisplayName,
    required bool isVideo,
  });

  Future<void> reportCallConnected(
    CallId callId, {
    bool isOutgoing = true,
    bool speakerOn = false,
  });

  Future<void> reportCallEnded(CallId callId, CallEndReason reason);

  Future<void> setSpeakerphoneOn(bool enabled) async {}
}

/// 1v1 audio/video call state machine aligned with iOS CallKit + LiveKit design.
///
/// Key invariants enforced:
/// 1. Ringing happens strictly via `IMServer` signaling; LiveKit room join only starts
///    after `CallAccepted` delivers a short-lived `CallMediaGrant`.
/// 2. LiveKit audio capture waits for [onPlatformAudioSessionActivated] (iOS CallKit
///    `didActivate` / Android audio focus grant).
/// 3. Incoming/outgoing calls immediately invoke [ImVoiceAudioArbitrator.suspendVoiceMessagingForCall].
/// 4. [syncActiveCallAfterReconnect] sends `CallSyncActive` after foreground/reconnect so
///    backgrounded callees never miss ringing calls.
final class ImCallStateMachine {
  ImCallStateMachine({
    required this.realtimeClient,
    required this.platformBridge,
    this.audioArbitrator,
  }) {
    _pushSubscription = realtimeClient.incomingPushes.listen(_handleServerPush);
    _connSubscription = realtimeClient.connectionStates.listen((connState) {
      if (connState == ImConnectionState.connected) {
        unawaited(syncActiveCallAfterReconnect().catchError((_) {}));
      }
    });
  }

  final TlsRealtimeClient realtimeClient;
  final ImNativeCallPlatformBridge platformBridge;
  final ImVoiceAudioArbitrator? audioArbitrator;

  final StreamController<ImActiveCallSnapshot?> _controller =
      StreamController<ImActiveCallSnapshot?>.broadcast();
  final StreamController<String> _toastController =
      StreamController<String>.broadcast();
  StreamSubscription<proto.Envelope>? _pushSubscription;
  StreamSubscription<ImConnectionState>? _connSubscription;
  Timer? _ringingWatchdog;
  Timer? _remoteLeftTimer;
  CallId? _acceptingCallId;
  CallId? _outgoingClientCallId;
  final Set<CallId> _cancelledAcceptIds = <CallId>{};

  ImActiveCallSnapshot? _current;

  ImActiveCallSnapshot? get currentCall => _current;
  Stream<ImActiveCallSnapshot?> get stream => _controller.stream;
  Stream<String> get toastMessages => _toastController.stream;

  void _emitToast(String message) {
    if (!_toastController.isClosed && message.trim().isNotEmpty) {
      _toastController.add(message.trim());
    }
  }

  void _emit(ImActiveCallSnapshot? next) {
    _current = next;
    _ringingWatchdog?.cancel();
    _ringingWatchdog = null;
    if (next == null) {
      _remoteLeftTimer?.cancel();
      _remoteLeftTimer = null;
    }
    if (next != null && next.state == CallState.ringing) {
      final trackedCallId = next.callId;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final deadlineMs = next.ringDeadlineMs;
      final waitMs = (deadlineMs != null && deadlineMs > nowMs)
          ? (deadlineMs - nowMs + 1000).clamp(5000, 90000)
          : 65000;
      _ringingWatchdog = Timer(Duration(milliseconds: waitMs), () {
        final active = _current;
        if (active == null ||
            active.callId != trackedCallId ||
            active.state != CallState.ringing) {
          return;
        }
        if (realtimeClient.connectionState == ImConnectionState.connected) {
          unawaited(syncActiveCallAfterReconnect().catchError((_) {}));
        } else {
          _finishCallLocally(active, CallEndReason.missed);
        }
      });
    }
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  Future<ImActiveCallSnapshot> startOutgoingCall({
    required RoomId roomId,
    required UserId peerUserId,
    required String peerDisplayName,
    required CallKind kind,
  }) async {
    if (_current != null || _outgoingClientCallId != null) {
      throw StateError('当前已有正在进行的通话');
    }
    final granted = await platformBridge.ensureCallPermissions(
      isVideo: kind.isVideo,
    );
    if (!granted) {
      final msg = kind.isVideo ? '请先授予麦克风和摄像头权限后再发起视频通话' : '请先授予麦克风权限后再发起语音通话';
      _emitToast(msg);
      throw StateError(msg);
    }
    if (_current != null || _outgoingClientCallId != null) {
      throw StateError('当前已有正在进行的通话');
    }
    final clientCallId = CallId(UuidBytesCodec.generateV4());
    _outgoingClientCallId = clientCallId;
    await audioArbitrator?.suspendVoiceMessagingForCall();
    // Show outgoing calling stage immediately (matches iOS CallSessionCoordinator).
    final provisional = ImActiveCallSnapshot(
      callId: clientCallId,
      roomId: roomId,
      peerUserId: peerUserId,
      kind: kind,
      state: CallState.ringing,
      isOutgoing: true,
      audioSessionActivated: false,
      isCameraEnabled: kind.isVideo,
      isSpeakerOn: kind.isVideo,
    );
    _emit(provisional);

    try {
      final reply = await realtimeClient.sendRequest(
        FrameCommand.callCreate,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callCreate: proto.CallCreate(
            clientCallId: UuidBytesCodec.encode(clientCallId.rawValue),
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            kind: kind == CallKind.video
                ? proto.CallKind.CALL_KIND_VIDEO
                : proto.CallKind.CALL_KIND_AUDIO,
          ),
        ),
      );
      if (_outgoingClientCallId != clientCallId) {
        // User already cancelled locally while CallCreate was in flight.
        if (reply.whichBody() == proto.Envelope_Body.callCreated) {
          final created = reply.callCreated;
          final serverCallId = CallId(UuidBytesCodec.decode(created.callId));
          final useHangup = created.hasMediaGrant();
          _sendEndSignalInBackground(
            serverCallId,
            useHangup ? _CallEndSignal.hangup : _CallEndSignal.cancel,
          );
        }
        return provisional;
      }
      if (reply.whichBody() != proto.Envelope_Body.callCreated) {
        var reason = CallEndReason.failed;
        String? banner;
        if (reply.whichBody() == proto.Envelope_Body.error) {
          final code = reply.error.code;
          switch (code) {
            case 'CALL_BUSY':
              reason = CallEndReason.busy;
              banner = '对方正在通话中';
            case 'CALL_PERMISSION_DENIED':
              banner = '仅互为好友且未拉黑的联系人可发起通话';
            case 'CALL_UNAVAILABLE':
              banner = '服务端尚未启用音视频通话';
            case 'CALL_NOT_PARTICIPANT':
              banner = '你不是该会话成员，无法发起通话';
            case 'CALL_INVALID_STATE':
              banner = '当前通话状态无效，请重试';
            default:
              banner = '通话连接失败，请稍后重试';
          }
        }
        final active = _current;
        if (active != null && active.callId == clientCallId) {
          _finishCallLocally(active, reason, bannerOverride: banner);
        } else {
          unawaited(audioArbitrator?.resumeVoiceMessagingAfterCall());
          _emitToast(banner ?? '通话连接失败，请稍后重试');
        }
        throw StateError(banner ?? '通话连接失败，请稍后重试');
      }
      final created = reply.callCreated;
      final callId = CallId(UuidBytesCodec.decode(created.callId));
      final resolvedPeerId = created.peerUserId.length == 16
          ? UserId(UuidBytesCodec.decode(created.peerUserId))
          : peerUserId;
      final currentSnap = _current;
      final audioAlreadyActive = currentSnap?.audioSessionActivated ?? false;
      final merged = created.hasMediaGrant();
      final nextState = merged
          ? (audioAlreadyActive ? CallState.active : CallState.connecting)
          : CallState.ringing;
      final snapshot = ImActiveCallSnapshot(
        callId: callId,
        roomId: roomId,
        peerUserId: resolvedPeerId,
        kind: kind,
        state: nextState,
        isOutgoing: true,
        audioSessionActivated: audioAlreadyActive,
        mediaGrant: merged ? _mapGrant(created.mediaGrant) : null,
        connectedAt: nextState == CallState.active ? DateTime.now() : null,
        isCameraEnabled: kind.isVideo,
        isSpeakerOn: kind.isVideo,
        ringDeadlineMs: created.ringDeadlineMs.toInt() > 0
            ? created.ringDeadlineMs.toInt()
            : null,
      );
      _emit(snapshot);
      unawaited(
        platformBridge
            .reportOutgoingCallStarted(
              callId: callId,
              calleeDisplayName: peerDisplayName,
              isVideo: kind.isVideo,
            )
            .catchError((_) {}),
      );
      return snapshot;
    } catch (error) {
      if (_outgoingClientCallId == clientCallId &&
          _current?.callId == clientCallId) {
        _finishCallLocally(
          _current!,
          CallEndReason.failed,
          bannerOverride: '通话连接失败，请稍后重试',
        );
      }
      rethrow;
    } finally {
      if (_outgoingClientCallId == clientCallId) {
        _outgoingClientCallId = null;
      }
    }
  }

  Future<ImActiveCallSnapshot> acceptIncomingCall(
    CallId callId, {
    bool fromNativeCallKit = false,
  }) async {
    final active = _current;
    if (active == null || active.callId != callId) {
      throw StateError('该来电已结束或不存在');
    }
    if (active.state == CallState.active) {
      return active;
    }
    if (_acceptingCallId == callId) {
      return active;
    }
    _acceptingCallId = callId;
    try {
      final granted = await platformBridge.ensureCallPermissions(
        isVideo: active.kind.isVideo,
      );
      if (!granted) {
        final msg = active.kind.isVideo
            ? '未授予麦克风/摄像头权限，无法接听视频通话'
            : '未授予麦克风权限，无法接听语音通话';
        _emitToast(msg);
        await endOrRejectCall(isReject: true, silentToast: true);
        throw StateError(msg);
      }
      if (_current?.callId != callId || _cancelledAcceptIds.contains(callId)) {
        return active;
      }
      await audioArbitrator?.suspendVoiceMessagingForCall();
      // Transition to connecting immediately to prevent duplicate taps.
      _emit(active.copyWith(state: CallState.connecting));

      final reply = await realtimeClient.sendRequest(
        FrameCommand.callAccept,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callAccept: proto.CallAccept(
            callId: UuidBytesCodec.encode(callId.rawValue),
          ),
        ),
      );
      if (_cancelledAcceptIds.remove(callId)) {
        if (reply.whichBody() == proto.Envelope_Body.callAccepted) {
          _sendEndSignalInBackground(callId, _CallEndSignal.hangup);
        }
        return active;
      }
      final currentAfter = _current;
      if (currentAfter == null || currentAfter.callId != callId) {
        return active;
      }
      if (reply.whichBody() != proto.Envelope_Body.callAccepted) {
        final code = reply.whichBody() == proto.Envelope_Body.error
            ? reply.error.code
            : '${reply.whichBody()}';
        final (reason, msg) = switch (code) {
          'CALL_NOT_FOUND' => (CallEndReason.cancelled, '对方已取消'),
          'CALL_INVALID_STATE' => (
            CallEndReason.answeredElsewhere,
            '已在其他设备接听',
          ),
          'CALL_BUSY' => (CallEndReason.busy, '对方正在通话中'),
          'CALL_UNAVAILABLE' => (CallEndReason.failed, '服务端尚未启用音视频通话'),
          _ => (CallEndReason.failed, '接听失败'),
        };
        _finishCallLocally(currentAfter, reason, bannerOverride: msg);
        throw StateError(msg);
      }
      final accepted = reply.callAccepted;
      final latest = _current ?? currentAfter;
      final updated = latest.copyWith(
        state: latest.audioSessionActivated
            ? CallState.active
            : CallState.connecting,
        mediaGrant: accepted.hasMediaGrant()
            ? _mapGrant(accepted.mediaGrant)
            : latest.mediaGrant,
      );
      _emit(updated);
      if (!fromNativeCallKit) {
        unawaited(
          platformBridge
              .reportIncomingCallAnswered(callId, isVideo: updated.kind.isVideo)
              .catchError((_) {}),
        );
      } else {
        unawaited(
          platformBridge
              .reportCallConnected(
                callId,
                isOutgoing: false,
                speakerOn: updated.isSpeakerOn,
              )
              .catchError((_) {}),
        );
      }
      return updated;
    } finally {
      _cancelledAcceptIds.remove(callId);
      if (_acceptingCallId == callId) {
        _acceptingCallId = null;
      }
    }
  }

  /// Immediately dismisses the local call stage (0ms UI latency, matching iOS
  /// `CallSessionCoordinator.cancelOrHangupCall`), then sends signaling and tears
  /// down platform/audio state concurrently without blocking the UI.
  Future<void> endOrRejectCall({
    bool isReject = false,
    bool silentToast = false,
  }) async {
    final active = _current;
    if (active == null) {
      _outgoingClientCallId = null;
      return;
    }

    // If CallCreate hasn't returned yet, cancel the pending outgoing attempt.
    if (_outgoingClientCallId == active.callId) {
      _outgoingClientCallId = null;
      _finishCallLocally(
        active,
        CallEndReason.cancelled,
        silentToast: silentToast,
      );
      return;
    }

    final CallEndReason reason;
    final _CallEndSignal? signal;
    if (active.state == CallState.ringing && active.isOutgoing) {
      reason = CallEndReason.cancelled;
      signal = _CallEndSignal.cancel;
    } else if (active.state == CallState.ringing && !active.isOutgoing) {
      reason = CallEndReason.rejected;
      signal = _CallEndSignal.reject;
    } else if (active.state == CallState.connecting &&
        active.mediaGrant == null) {
      // Accept RPC is still in flight; close UI immediately and hang up once accepted.
      _cancelledAcceptIds.add(active.callId);
      reason = CallEndReason.cancelled;
      signal = null;
    } else {
      reason = isReject ? CallEndReason.rejected : CallEndReason.completed;
      signal = _CallEndSignal.hangup;
    }

    // 1. Dismiss UI and publish terminal toast synchronously (0ms latency).
    _finishCallLocally(active, reason, silentToast: silentToast);

    // 2. Send end signal concurrently without blocking the UI or throwing.
    if (signal != null) {
      _sendEndSignalInBackground(active.callId, signal);
    }
  }

  void _sendEndSignalInBackground(CallId callId, _CallEndSignal signal) {
    if (realtimeClient.connectionState != ImConnectionState.connected) {
      return;
    }
    final callBytes = UuidBytesCodec.encode(callId.rawValue);
    final Future<proto.Envelope> request = switch (signal) {
      _CallEndSignal.reject => realtimeClient.sendRequest(
        FrameCommand.callReject,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callReject: proto.CallReject(callId: callBytes),
        ),
      ),
      _CallEndSignal.cancel => realtimeClient.sendRequest(
        FrameCommand.callCancel,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callCancel: proto.CallCancel(callId: callBytes),
        ),
      ),
      _CallEndSignal.hangup => realtimeClient.sendRequest(
        FrameCommand.callHangup,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callHangup: proto.CallHangup(callId: callBytes),
        ),
      ),
    };
    unawaited(request.timeout(const Duration(seconds: 6)).catchError((_) {
      return proto.Envelope();
    }));
  }

  /// Queries `IMServer` immediately after foreground/reconnect so:
  /// 1. Backgrounded callees still present incoming ringing UI.
  /// 2. Backgrounded callers/callees whose peer rejected, cancelled, or hung up
  ///    immediately clear the stale local call instead of getting stuck in ringing.
  /// 3. Backgrounded callers whose peer accepted while away seamlessly transition
  ///    to connecting/active with the fresh media grant.
  Future<void> syncActiveCallAfterReconnect() async {
    if (realtimeClient.connectionState != ImConnectionState.connected) {
      return;
    }
    final reply = await realtimeClient.sendRequest(
      FrameCommand.callSyncActive,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        callSyncActive: proto.CallSyncActive(),
      ),
    );
    if (reply.whichBody() != proto.Envelope_Body.callActiveState) {
      return;
    }
    final activeState = reply.callActiveState;
    if (!activeState.hasActiveCall() ||
        activeState.activeCall.callId.length != 16 ||
        activeState.activeCall.state == proto.CallState.CALL_STATE_ENDED) {
      final stale = _current;
      if (stale != null && _outgoingClientCallId != stale.callId) {
        // Match iOS CallSessionCoordinator.reconcileActiveCallOnReconnect:
        // avoid falsely claiming "对方已拒绝" when cancelled/missed/ended remotely.
        final reason =
            (stale.state == CallState.connecting && stale.connectedAt == null)
            ? CallEndReason.failed
            : CallEndReason.completed;
        _finishCallLocally(stale, reason);
      }
      return;
    }

    final activeSnap = activeState.activeCall;
    final callId = CallId(UuidBytesCodec.decode(activeSnap.callId));
    final serverConnected =
        activeSnap.state == proto.CallState.CALL_STATE_CONNECTING ||
        activeSnap.state == proto.CallState.CALL_STATE_ACTIVE;

    final existing = _current;
    if (existing != null && existing.callId == callId) {
      if (serverConnected && existing.state == CallState.ringing) {
        final nextGrant = activeState.hasMediaGrant()
            ? _mapGrant(activeState.mediaGrant)
            : existing.mediaGrant;
        _emit(
          existing.copyWith(
            state: existing.audioSessionActivated
                ? CallState.active
                : CallState.connecting,
            mediaGrant: nextGrant,
          ),
        );
        unawaited(
          platformBridge
              .reportCallConnected(
                callId,
                isOutgoing: existing.isOutgoing,
                speakerOn: existing.isSpeakerOn,
              )
              .catchError((_) {}),
        );
      }
      return;
    }

    if (existing != null && existing.callId != callId) {
      _finishCallLocally(existing, CallEndReason.cancelled, silentToast: true);
    }

    final kind = activeSnap.currentKind == proto.CallKind.CALL_KIND_VIDEO
        ? CallKind.video
        : CallKind.audio;
    final roomId = RoomId(UuidBytesCodec.decode(activeSnap.roomId));
    final callerId = UserId(UuidBytesCodec.decode(activeSnap.callerUserId));
    final snapshot = ImActiveCallSnapshot(
      callId: callId,
      roomId: roomId,
      peerUserId: callerId,
      kind: kind,
      state: (serverConnected || activeState.hasMediaGrant())
          ? CallState.connecting
          : CallState.ringing,
      isOutgoing: false,
      audioSessionActivated: false,
      mediaGrant: activeState.hasMediaGrant()
          ? _mapGrant(activeState.mediaGrant)
          : null,
      isCameraEnabled: kind.isVideo,
      isSpeakerOn: kind.isVideo,
      ringDeadlineMs: activeSnap.ringDeadlineMs.toInt() > 0
          ? activeSnap.ringDeadlineMs.toInt()
          : null,
    );
    await audioArbitrator?.suspendVoiceMessagingForCall();
    _emit(snapshot);
    unawaited(
      platformBridge
          .reportIncomingCall(
            callId: callId,
            callerDisplayName: '来电',
            isVideo: kind.isVideo,
          )
          .catchError((_) {}),
    );
  }

  /// Invoked by native CallKit `didActivate` (iOS) or AudioFocus grant (Android).
  void onPlatformAudioSessionActivated() {
    final active = _current;
    if (active == null || active.audioSessionActivated) {
      return;
    }
    _emit(
      active.copyWith(
        audioSessionActivated: true,
        state: active.state == CallState.connecting
            ? CallState.active
            : active.state,
      ),
    );
  }

  /// Invoked by LiveKit when the remote participant joins or room connects.
  void onRtcPeerConnected(CallId callId) {
    final active = _current;
    if (active == null || active.callId != callId) return;
    _remoteLeftTimer?.cancel();
    _remoteLeftTimer = null;
    if (active.state == CallState.connecting) {
      _emit(active.copyWith(state: CallState.active));
    }
  }

  /// Fast-path remote hangup detector: in a 1v1 call, if the remote participant
  /// leaves the LiveKit room before the TLS `CallEnded` push arrives, immediately
  /// reconcile with `IMServer` instead of waiting in silence.
  void onRemoteRtcParticipantLeft(CallId callId) {
    final active = _current;
    if (active == null || active.callId != callId) return;
    if (realtimeClient.connectionState == ImConnectionState.connected) {
      unawaited(syncActiveCallAfterReconnect().catchError((_) {}));
    }
    _remoteLeftTimer?.cancel();
    _remoteLeftTimer = Timer(const Duration(milliseconds: 1200), () {
      final latest = _current;
      if (latest == null || latest.callId != callId) return;
      if (realtimeClient.connectionState == ImConnectionState.connected) {
        unawaited(syncActiveCallAfterReconnect().catchError((_) {}));
      } else {
        _finishCallLocally(latest, CallEndReason.completed);
      }
    });
  }

  /// Invoked when LiveKit disconnects the active room (e.g. server deleted the
  /// room on peer hangup, or media link terminated).
  void onRtcRoomDisconnected(CallId callId, {bool roomDeleted = false}) {
    final active = _current;
    if (active == null || active.callId != callId) return;
    if (roomDeleted) {
      _finishCallLocally(active, CallEndReason.completed);
      return;
    }
    if (realtimeClient.connectionState == ImConnectionState.connected) {
      unawaited(syncActiveCallAfterReconnect().catchError((_) {}));
    } else {
      _finishCallLocally(active, CallEndReason.failed);
    }
  }

  void toggleMute() {
    final active = _current;
    if (active == null) return;
    _emit(active.copyWith(isMuted: !active.isMuted));
  }

  void setMuted(bool muted) {
    final active = _current;
    if (active == null || active.isMuted == muted) return;
    _emit(active.copyWith(isMuted: muted));
  }

  void toggleSpeaker() {
    final active = _current;
    if (active == null) return;
    final nextSpeaker = !active.isSpeakerOn;
    _emit(active.copyWith(isSpeakerOn: nextSpeaker));
    unawaited(platformBridge.setSpeakerphoneOn(nextSpeaker));
  }

  void toggleCamera() {
    final active = _current;
    if (active == null || !active.kind.isVideo) return;
    _emit(active.copyWith(isCameraEnabled: !active.isCameraEnabled));
  }

  /// Requests upgrading an active voice call to video (`CallMediaUpgradeRequest`).
  Future<void> requestUpgradeToVideo() async {
    final active = _current;
    if (active == null ||
        active.state != CallState.active ||
        active.kind.isVideo ||
        active.awaitingVideoUpgradeResponse) {
      return;
    }
    final granted = await platformBridge.ensureCallPermissions(isVideo: true);
    if (!granted) {
      _emitToast('请先授予摄像头权限后再切换视频通话');
      return;
    }
    _emit(active.copyWith(awaitingVideoUpgradeResponse: true));
    try {
      await realtimeClient.sendRequest(
        FrameCommand.callMediaUpgradeRequest,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callMediaUpgradeRequest: proto.CallMediaUpgradeRequest(
            callId: UuidBytesCodec.encode(active.callId.rawValue),
            targetKind: proto.CallKind.CALL_KIND_VIDEO,
          ),
        ),
      );
      _emitToast('已发送视频通话邀请，等待对方同意');
    } catch (_) {
      final latest = _current;
      if (latest != null && latest.callId == active.callId) {
        _emit(latest.copyWith(awaitingVideoUpgradeResponse: false));
      }
      _emitToast('请求切换视频失败');
    }
  }

  /// Responds to a peer's incoming video upgrade request (`CallMediaUpgradeRespond`).
  Future<void> respondToVideoUpgrade({required bool accept}) async {
    final active = _current;
    if (active == null || !active.pendingIncomingVideoUpgrade) return;
    if (accept) {
      final granted = await platformBridge.ensureCallPermissions(isVideo: true);
      if (!granted) {
        _emitToast('未授予摄像头权限，已拒绝视频邀请');
        accept = false;
      }
    }
    _emit(active.copyWith(pendingIncomingVideoUpgrade: false));
    try {
      await realtimeClient.sendRequest(
        FrameCommand.callMediaUpgradeRespond,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callMediaUpgradeRespond: proto.CallMediaUpgradeRespond(
            callId: UuidBytesCodec.encode(active.callId.rawValue),
            accepted: accept,
          ),
        ),
      );
      final latest = _current;
      if (latest != null && latest.callId == active.callId && accept) {
        _emit(
          latest.copyWith(
            kind: CallKind.video,
            isCameraEnabled: true,
            isSpeakerOn: true,
            pendingIncomingVideoUpgrade: false,
          ),
        );
        unawaited(platformBridge.setSpeakerphoneOn(true));
      }
    } catch (_) {
      _emitToast('处理视频切换请求失败');
    }
  }

  /// Downgrades an active video call back to audio-only (`CallMediaDowngrade`).
  Future<void> downgradeToAudio() async {
    final active = _current;
    if (active == null || !active.kind.isVideo) return;
    try {
      await realtimeClient.sendRequest(
        FrameCommand.callMediaDowngrade,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          callMediaDowngrade: proto.CallMediaDowngrade(
            callId: UuidBytesCodec.encode(active.callId.rawValue),
            targetKind: proto.CallKind.CALL_KIND_AUDIO,
          ),
        ),
      );
      final latest = _current;
      if (latest != null && latest.callId == active.callId) {
        _emit(latest.copyWith(kind: CallKind.audio, isCameraEnabled: false));
        _emitToast('已切换为语音通话');
      }
    } catch (_) {
      _emitToast('切换语音失败');
    }
  }

  /// Renews an expiring LiveKit media grant (`CallRenewMediaGrant`).
  Future<ImCallMediaGrant?> renewMediaGrant() async {
    final active = _current;
    if (active == null || active.state.isTerminal) return null;
    final reply = await realtimeClient.sendRequest(
      FrameCommand.callRenewMediaGrant,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        callRenewMediaGrant: proto.CallRenewMediaGrant(
          callId: UuidBytesCodec.encode(active.callId.rawValue),
        ),
      ),
    );
    if (reply.whichBody() == proto.Envelope_Body.callMediaGrantRenewed &&
        reply.callMediaGrantRenewed.hasMediaGrant()) {
      final renewed = _mapGrant(reply.callMediaGrantRenewed.mediaGrant);
      final latest = _current;
      if (latest != null && latest.callId == active.callId) {
        _emit(latest.copyWith(mediaGrant: renewed));
      }
      return renewed;
    }
    return null;
  }

  void _handleServerPush(proto.Envelope envelope) {
    switch (envelope.whichBody()) {
      case proto.Envelope_Body.callIncoming:
        final incoming = envelope.callIncoming;
        final callId = CallId(UuidBytesCodec.decode(incoming.callId));
        if (_current?.callId == callId) {
          return;
        }
        final roomId = RoomId(UuidBytesCodec.decode(incoming.roomId));
        final callerId = UserId(UuidBytesCodec.decode(incoming.callerUserId));
        final kind = incoming.kind == proto.CallKind.CALL_KIND_VIDEO
            ? CallKind.video
            : CallKind.audio;
        unawaited(audioArbitrator?.suspendVoiceMessagingForCall());
        _emit(
          ImActiveCallSnapshot(
            callId: callId,
            roomId: roomId,
            peerUserId: callerId,
            kind: kind,
            state: CallState.ringing,
            isOutgoing: false,
            audioSessionActivated: false,
            isCameraEnabled: kind.isVideo,
            isSpeakerOn: kind.isVideo,
            ringDeadlineMs: incoming.ringDeadlineMs.toInt() > 0
                ? incoming.ringDeadlineMs.toInt()
                : null,
          ),
        );
        unawaited(
          platformBridge
              .reportIncomingCall(
                callId: callId,
                callerDisplayName: '来电',
                isVideo: kind.isVideo,
              )
              .catchError((_) {}),
        );
      case proto.Envelope_Body.callAccepted:
        final accepted = envelope.callAccepted;
        final active = _current;
        if (active != null &&
            active.callId == CallId(UuidBytesCodec.decode(accepted.callId))) {
          _emit(
            active.copyWith(
              state: active.audioSessionActivated
                  ? CallState.active
                  : CallState.connecting,
              mediaGrant: accepted.hasMediaGrant()
                  ? _mapGrant(accepted.mediaGrant)
                  : active.mediaGrant,
            ),
          );
          unawaited(
            platformBridge
                .reportCallConnected(
                  active.callId,
                  isOutgoing: active.isOutgoing,
                  speakerOn: active.isSpeakerOn,
                )
                .catchError((_) {}),
          );
        }
      case proto.Envelope_Body.callEnded:
        final ended = envelope.callEnded;
        final callId = CallId(UuidBytesCodec.decode(ended.callId));
        final active = _current;
        if (active != null && active.callId == callId) {
          var reason = _mapEndReason(ended.reason);
          if (reason == CallEndReason.failed &&
              (active.state == CallState.active ||
                  active.connectedAt != null)) {
            reason = CallEndReason.completed;
          }
          _finishCallLocally(active, reason);
        }
      case proto.Envelope_Body.callDismissed:
        final dismissed = envelope.callDismissed;
        final callId = CallId(UuidBytesCodec.decode(dismissed.callId));
        final active = _current;
        if (active != null && active.callId == callId) {
          final reason = _mapEndReason(dismissed.reason);
          _finishCallLocally(
            active,
            reason == CallEndReason.failed
                ? CallEndReason.answeredElsewhere
                : reason,
          );
        }
      case proto.Envelope_Body.callMediaUpgradeRequested:
        final req = envelope.callMediaUpgradeRequested;
        final callId = CallId(UuidBytesCodec.decode(req.callId));
        final active = _current;
        if (active != null && active.callId == callId) {
          _emit(active.copyWith(pendingIncomingVideoUpgrade: true));
        }
      case proto.Envelope_Body.callMediaUpgradeResponded:
        final resp = envelope.callMediaUpgradeResponded;
        final callId = CallId(UuidBytesCodec.decode(resp.callId));
        final active = _current;
        if (active != null && active.callId == callId) {
          if (resp.accepted) {
            _emit(
              active.copyWith(
                kind: CallKind.video,
                isCameraEnabled: true,
                isSpeakerOn: true,
                awaitingVideoUpgradeResponse: false,
                pendingIncomingVideoUpgrade: false,
              ),
            );
            unawaited(platformBridge.setSpeakerphoneOn(true));
          } else {
            _emit(active.copyWith(awaitingVideoUpgradeResponse: false));
            _emitToast('对方拒绝开启视频');
          }
        }
      case proto.Envelope_Body.callMediaDowngraded:
        final down = envelope.callMediaDowngraded;
        final callId = CallId(UuidBytesCodec.decode(down.callId));
        final active = _current;
        if (active != null && active.callId == callId) {
          _emit(
            active.copyWith(
              kind: CallKind.audio,
              isCameraEnabled: false,
              pendingIncomingVideoUpgrade: false,
              awaitingVideoUpgradeResponse: false,
            ),
          );
          _emitToast('对方已切换为语音通话');
        }
      case proto.Envelope_Body.callMediaGrantRenewed:
        final renewed = envelope.callMediaGrantRenewed;
        final callId = CallId(UuidBytesCodec.decode(renewed.callId));
        final active = _current;
        if (active != null &&
            active.callId == callId &&
            renewed.hasMediaGrant()) {
          _emit(active.copyWith(mediaGrant: _mapGrant(renewed.mediaGrant)));
        }
      default:
        break;
    }
  }

  /// Publishes terminal state synchronously (0ms UI dismiss, matching iOS
  /// `CallSessionCoordinator.finishLocally`) and performs platform/audio cleanup
  /// in the background so CallKit/AudioFocus never stalls UI dismissal.
  void _finishCallLocally(
    ImActiveCallSnapshot active,
    CallEndReason reason, {
    String? bannerOverride,
    bool silentToast = false,
  }) {
    if (_current?.callId != active.callId) {
      return;
    }
    _ringingWatchdog?.cancel();
    _ringingWatchdog = null;
    _remoteLeftTimer?.cancel();
    _remoteLeftTimer = null;

    // 1. Dismiss UI immediately before any async bridge/network work.
    _emit(null);

    // 2. Emit exact iOS-aligned status toast once.
    if (!silentToast) {
      _emitToast(bannerOverride ?? _formatEndToast(active, reason));
    }

    // 3. Tear down CallKit / AudioFocus / voice-message arbitration concurrently.
    unawaited(
      platformBridge.reportCallEnded(active.callId, reason).catchError((_) {}),
    );
    unawaited(
      audioArbitrator?.resumeVoiceMessagingAfterCall().catchError((_) {}) ??
          Future<void>.value(),
    );
  }

  /// Matches iOS `CallSessionCoordinator.bannerText(for:isOutgoing:)` and
  /// `AppCallManager.applyUIState` (`通话时长 MM:SS`).
  String _formatEndToast(ImActiveCallSnapshot active, CallEndReason reason) {
    if (reason == CallEndReason.completed && active.connectedAt != null) {
      final elapsed = DateTime.now()
          .difference(active.connectedAt!)
          .inSeconds
          .clamp(0, 86400 * 7);
      return '通话时长 ${_formatCallDuration(elapsed)}';
    }
    return switch (reason) {
      CallEndReason.completed => '通话已结束',
      CallEndReason.cancelled => active.isOutgoing ? '已取消' : '对方已取消',
      CallEndReason.rejected => active.isOutgoing ? '对方已拒绝' : '已拒绝',
      CallEndReason.missed => active.isOutgoing ? '对方无应答' : '未接来电',
      CallEndReason.busy => '对方正在通话中',
      CallEndReason.failed => '通话连接失败，请稍后重试',
      CallEndReason.answeredElsewhere => '已在其他设备接听',
    };
  }

  String _formatCallDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  ImCallMediaGrant _mapGrant(proto.CallMediaGrant grant) {
    return ImCallMediaGrant(
      signalingUrl: grant.signalingUrl,
      accessToken: grant.accessToken,
      expiresAtMs: grant.expiresAtMs.toInt(),
    );
  }

  CallEndReason _mapEndReason(proto.CallEndReason reason) => switch (reason) {
    proto.CallEndReason.CALL_END_REASON_COMPLETED => CallEndReason.completed,
    proto.CallEndReason.CALL_END_REASON_CANCELLED => CallEndReason.cancelled,
    proto.CallEndReason.CALL_END_REASON_REJECTED => CallEndReason.rejected,
    proto.CallEndReason.CALL_END_REASON_MISSED => CallEndReason.missed,
    proto.CallEndReason.CALL_END_REASON_BUSY => CallEndReason.busy,
    proto.CallEndReason.CALL_END_REASON_ANSWERED_ELSEWHERE =>
      CallEndReason.answeredElsewhere,
    _ => CallEndReason.failed,
  };

  Future<void> dispose() async {
    _ringingWatchdog?.cancel();
    _ringingWatchdog = null;
    _remoteLeftTimer?.cancel();
    _remoteLeftTimer = null;
    await _connSubscription?.cancel();
    await _pushSubscription?.cancel();
    await _controller.close();
    await _toastController.close();
  }
}

enum _CallEndSignal { cancel, reject, hangup }
