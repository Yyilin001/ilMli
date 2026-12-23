import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';
import 'package:im_protocol/src/generated/im_realtime/realtime.pb.dart' as proto;
import 'package:test/test.dart';

final class _FakeRealtimeClient extends TlsRealtimeClient {
  _FakeRealtimeClient()
    : super(environment: ImServerEnvironment.defaultTestServer);

  final StreamController<proto.Envelope> _pushes =
      StreamController<proto.Envelope>.broadcast();
  final StreamController<ImConnectionState> _states =
      StreamController<ImConnectionState>.broadcast();
  ImConnectionState _state = ImConnectionState.connected;

  final List<FrameCommand> sentCommands = <FrameCommand>[];
  Future<proto.Envelope> Function(
    FrameCommand command,
    proto.Envelope envelope,
  )?
  onSendRequest;

  @override
  Stream<proto.Envelope> get incomingPushes => _pushes.stream;

  @override
  Stream<ImConnectionState> get connectionStates => _states.stream;

  @override
  ImConnectionState get connectionState => _state;

  void push(proto.Envelope envelope) => _pushes.add(envelope);

  @override
  Future<proto.Envelope> sendRequest(
    FrameCommand command,
    proto.Envelope Function(int requestId, int protocolVersion) builder,
  ) {
    sentCommands.add(command);
    final env = builder(1, imRealtimeProtocolVersion);
    final handler = onSendRequest;
    if (handler != null) {
      return handler(command, env);
    }
    return Future<proto.Envelope>.value(proto.Envelope());
  }

  @override
  Future<void> dispose() async {
    _state = ImConnectionState.disconnected;
    await _pushes.close();
    await _states.close();
  }
}

final class _FakeCallBridge extends ImNativeCallPlatformBridge {
  Completer<void>? hangupGate;
  final List<(CallId, CallEndReason)> endedReports =
      <(CallId, CallEndReason)>[];

  @override
  Future<void> reportIncomingCall({
    required CallId callId,
    required String callerDisplayName,
    required bool isVideo,
  }) async {}

  @override
  Future<void> reportOutgoingCallStarted({
    required CallId callId,
    required String calleeDisplayName,
    required bool isVideo,
  }) async {}

  @override
  Future<void> reportCallConnected(
    CallId callId, {
    bool isOutgoing = true,
    bool speakerOn = false,
  }) async {}

  @override
  Future<void> reportCallEnded(CallId callId, CallEndReason reason) async {
    endedReports.add((callId, reason));
    final gate = hangupGate;
    if (gate != null) {
      await gate.future;
    }
  }
}

void main() {
  final roomId = RoomId(UuidBytesCodec.generateV4());
  final peerId = UserId(UuidBytesCodec.generateV4());

  test(
    'local hangup dismisses call immediately without waiting for network or CallKit, and formats duration',
    () async {
      final realtime = _FakeRealtimeClient();
      final bridge = _FakeCallBridge()..hangupGate = Completer<void>();
      final serverCallId = CallId(UuidBytesCodec.generateV4());
      final hangupRpcGate = Completer<proto.Envelope>();

      realtime.onSendRequest = (cmd, env) {
        if (cmd == FrameCommand.callCreate) {
          return Future<proto.Envelope>.value(
            proto.Envelope(
              callCreated: proto.CallCreated(
                callId: UuidBytesCodec.encode(serverCallId.rawValue),
                peerUserId: UuidBytesCodec.encode(peerId.rawValue),
                ringDeadlineMs: Int64(
                  DateTime.now().millisecondsSinceEpoch + 45000,
                ),
              ),
            ),
          );
        }
        if (cmd == FrameCommand.callHangup) {
          return hangupRpcGate.future;
        }
        return Future<proto.Envelope>.value(proto.Envelope());
      };

      final machine = ImCallStateMachine(
        realtimeClient: realtime,
        platformBridge: bridge,
      );
      final toasts = <String>[];
      final sub = machine.toastMessages.listen(toasts.add);

      await machine.startOutgoingCall(
        roomId: roomId,
        peerUserId: peerId,
        peerDisplayName: 'Alice',
        kind: CallKind.audio,
      );
      machine.onPlatformAudioSessionActivated();
      realtime.push(
        proto.Envelope(
          callAccepted: proto.CallAccepted(
            callId: UuidBytesCodec.encode(serverCallId.rawValue),
            mediaGrant: proto.CallMediaGrant(
              signalingUrl: 'wss://example.com',
              accessToken: 'tok',
              expiresAtMs: Int64(DateTime.now().millisecondsSinceEpoch + 60000),
            ),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(machine.currentCall?.state, CallState.active);
      expect(machine.currentCall?.connectedAt, isNotNull);

      // Even though both CallHangup RPC and CallKit reportCallEnded are blocked,
      // endOrRejectCall returns immediately and dismisses the call right away.
      await machine.endOrRejectCall();
      expect(machine.currentCall, isNull);
      expect(realtime.sentCommands, contains(FrameCommand.callHangup));
      await Future<void>.delayed(Duration.zero);
      expect(toasts, hasLength(1));
      expect(toasts.single, startsWith('通话时长 '));

      // Echoed CallEnded push from server must NOT emit a duplicate toast.
      realtime.push(
        proto.Envelope(
          callEnded: proto.CallEnded(
            callId: UuidBytesCodec.encode(serverCallId.rawValue),
            reason: proto.CallEndReason.CALL_END_REASON_COMPLETED,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(toasts, hasLength(1));

      bridge.hangupGate!.complete();
      hangupRpcGate.complete(proto.Envelope());
      await sub.cancel();
      await machine.dispose();
      await realtime.dispose();
    },
  );

  test(
    'incoming reject shows 已拒绝; remote cancel shows 对方已取消; outgoing reject shows 对方已拒绝',
    () async {
      final realtime = _FakeRealtimeClient();
      final bridge = _FakeCallBridge()..hangupGate = Completer<void>();
      final machine = ImCallStateMachine(
        realtimeClient: realtime,
        platformBridge: bridge,
      );
      final toasts = <String>[];
      final sub = machine.toastMessages.listen(toasts.add);

      // 1. Incoming call rejected by local callee -> 已拒绝
      final incoming1 = CallId(UuidBytesCodec.generateV4());
      realtime.push(
        proto.Envelope(
          callIncoming: proto.CallIncoming(
            callId: UuidBytesCodec.encode(incoming1.rawValue),
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            callerUserId: UuidBytesCodec.encode(peerId.rawValue),
            kind: proto.CallKind.CALL_KIND_AUDIO,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await machine.endOrRejectCall(isReject: true);
      expect(machine.currentCall, isNull);
      expect(realtime.sentCommands.last, FrameCommand.callReject);
      await Future<void>.delayed(Duration.zero);
      expect(toasts.last, '已拒绝');

      // 2. Incoming call cancelled by remote caller -> 对方已取消 (immediate, does not await bridge)
      final incoming2 = CallId(UuidBytesCodec.generateV4());
      realtime.push(
        proto.Envelope(
          callIncoming: proto.CallIncoming(
            callId: UuidBytesCodec.encode(incoming2.rawValue),
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            callerUserId: UuidBytesCodec.encode(peerId.rawValue),
            kind: proto.CallKind.CALL_KIND_VIDEO,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      realtime.push(
        proto.Envelope(
          callEnded: proto.CallEnded(
            callId: UuidBytesCodec.encode(incoming2.rawValue),
            reason: proto.CallEndReason.CALL_END_REASON_CANCELLED,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(machine.currentCall, isNull);
      expect(toasts.last, '对方已取消');

      // 3. Outgoing call rejected by remote callee -> 对方已拒绝
      final outgoing3 = CallId(UuidBytesCodec.generateV4());
      realtime.onSendRequest = (cmd, env) async {
        if (cmd == FrameCommand.callCreate) {
          return proto.Envelope(
            callCreated: proto.CallCreated(
              callId: UuidBytesCodec.encode(outgoing3.rawValue),
              peerUserId: UuidBytesCodec.encode(peerId.rawValue),
            ),
          );
        }
        return proto.Envelope();
      };
      await machine.startOutgoingCall(
        roomId: roomId,
        peerUserId: peerId,
        peerDisplayName: 'Alice',
        kind: CallKind.audio,
      );
      realtime.push(
        proto.Envelope(
          callEnded: proto.CallEnded(
            callId: UuidBytesCodec.encode(outgoing3.rawValue),
            reason: proto.CallEndReason.CALL_END_REASON_REJECTED,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(machine.currentCall, isNull);
      expect(toasts.last, '对方已拒绝');

      // 4. Outgoing call cancelled locally -> 已取消
      final outgoing4 = CallId(UuidBytesCodec.generateV4());
      realtime.onSendRequest = (cmd, env) async {
        if (cmd == FrameCommand.callCreate) {
          return proto.Envelope(
            callCreated: proto.CallCreated(
              callId: UuidBytesCodec.encode(outgoing4.rawValue),
              peerUserId: UuidBytesCodec.encode(peerId.rawValue),
            ),
          );
        }
        return proto.Envelope();
      };
      await machine.startOutgoingCall(
        roomId: roomId,
        peerUserId: peerId,
        peerDisplayName: 'Alice',
        kind: CallKind.audio,
      );
      await machine.endOrRejectCall();
      await Future<void>.delayed(Duration.zero);
      expect(machine.currentCall, isNull);
      expect(toasts.last, '已取消');

      // 5. Missed call: outgoing -> 对方无应答, incoming -> 未接来电
      final incoming5 = CallId(UuidBytesCodec.generateV4());
      realtime.push(
        proto.Envelope(
          callIncoming: proto.CallIncoming(
            callId: UuidBytesCodec.encode(incoming5.rawValue),
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            callerUserId: UuidBytesCodec.encode(peerId.rawValue),
            kind: proto.CallKind.CALL_KIND_AUDIO,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      realtime.push(
        proto.Envelope(
          callEnded: proto.CallEnded(
            callId: UuidBytesCodec.encode(incoming5.rawValue),
            reason: proto.CallEndReason.CALL_END_REASON_MISSED,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(toasts.last, '未接来电');

      bridge.hangupGate!.complete();
      await sub.cancel();
      await machine.dispose();
      await realtime.dispose();
    },
  );

  test(
    'LiveKit room deletion immediately finishes active call without waiting for delayed TLS CallEnded',
    () async {
      final realtime = _FakeRealtimeClient();
      final bridge = _FakeCallBridge();
      final callId = CallId(UuidBytesCodec.generateV4());
      realtime.onSendRequest = (cmd, env) async {
        if (cmd == FrameCommand.callCreate) {
          return proto.Envelope(
            callCreated: proto.CallCreated(
              callId: UuidBytesCodec.encode(callId.rawValue),
              peerUserId: UuidBytesCodec.encode(peerId.rawValue),
              mediaGrant: proto.CallMediaGrant(
                signalingUrl: 'wss://example.com',
                accessToken: 'tok',
                expiresAtMs: Int64(
                  DateTime.now().millisecondsSinceEpoch + 60000,
                ),
              ),
            ),
          );
        }
        return proto.Envelope();
      };

      final machine = ImCallStateMachine(
        realtimeClient: realtime,
        platformBridge: bridge,
      );
      final toasts = <String>[];
      final sub = machine.toastMessages.listen(toasts.add);

      await machine.startOutgoingCall(
        roomId: roomId,
        peerUserId: peerId,
        peerDisplayName: 'Alice',
        kind: CallKind.audio,
      );
      machine.onRtcPeerConnected(callId);
      expect(machine.currentCall?.state, CallState.active);

      machine.onRtcRoomDisconnected(callId, roomDeleted: true);
      expect(machine.currentCall, isNull);
      await Future<void>.delayed(Duration.zero);
      expect(toasts, hasLength(1));
      expect(toasts.single, startsWith('通话时长 '));

      await sub.cancel();
      await machine.dispose();
      await realtime.dispose();
    },
  );

  test(
    'active call normalizes delayed-webhook CallEnded(FAILED) to completed duration toast, while connecting still fails',
    () async {
      final realtime = _FakeRealtimeClient();
      final bridge = _FakeCallBridge();
      final activeCallId = CallId(UuidBytesCodec.generateV4());
      final connectingCallId = CallId(UuidBytesCodec.generateV4());
      var createCount = 0;

      realtime.onSendRequest = (cmd, env) async {
        if (cmd == FrameCommand.callCreate) {
          createCount++;
          final cid = createCount == 1 ? activeCallId : connectingCallId;
          return proto.Envelope(
            callCreated: proto.CallCreated(
              callId: UuidBytesCodec.encode(cid.rawValue),
              peerUserId: UuidBytesCodec.encode(peerId.rawValue),
              mediaGrant: proto.CallMediaGrant(
                signalingUrl: 'wss://example.com',
                accessToken: 'tok',
                expiresAtMs: Int64(
                  DateTime.now().millisecondsSinceEpoch + 60000,
                ),
              ),
            ),
          );
        }
        return proto.Envelope();
      };

      final machine = ImCallStateMachine(
        realtimeClient: realtime,
        platformBridge: bridge,
      );
      final toasts = <String>[];
      final sub = machine.toastMessages.listen(toasts.add);

      // 1. Active call receiving CallEnded(FAILED) -> normalized to completed duration toast.
      await machine.startOutgoingCall(
        roomId: roomId,
        peerUserId: peerId,
        peerDisplayName: 'Alice',
        kind: CallKind.audio,
      );
      machine.onRtcPeerConnected(activeCallId);
      expect(machine.currentCall?.state, CallState.active);

      realtime.push(
        proto.Envelope(
          callEnded: proto.CallEnded(
            callId: UuidBytesCodec.encode(activeCallId.rawValue),
            reason: proto.CallEndReason.CALL_END_REASON_FAILED,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(machine.currentCall, isNull);
      expect(toasts.last, startsWith('通话时长 '));
      expect(bridge.endedReports.last, (activeCallId, CallEndReason.completed));

      // 2. Connecting call (never active) receiving CallEnded(FAILED) -> still shows failure toast.
      await machine.startOutgoingCall(
        roomId: roomId,
        peerUserId: peerId,
        peerDisplayName: 'Alice',
        kind: CallKind.audio,
      );
      expect(machine.currentCall?.state, CallState.connecting);
      expect(machine.currentCall?.connectedAt, isNull);

      realtime.push(
        proto.Envelope(
          callEnded: proto.CallEnded(
            callId: UuidBytesCodec.encode(connectingCallId.rawValue),
            reason: proto.CallEndReason.CALL_END_REASON_FAILED,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(machine.currentCall, isNull);
      expect(toasts.last, '通话连接失败，请稍后重试');
      expect(bridge.endedReports.last, (connectingCallId, CallEndReason.failed));

      await sub.cancel();
      await machine.dispose();
      await realtime.dispose();
    },
  );
}
