import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart' show CallKind, CallState;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../ui/chat/voice_message_bubble.dart';

/// Manages the real LiveKit WebRTC `Room` lifecycle driven by [ImCallStateMachine].
///
/// Enforces iOS CallKit / AVAudioSession arbitration:
/// - Immediately halts any voice message recording/playback when a call starts.
/// - Connects & publishes audio ONLY once `call.audioSessionActivated == true`.
/// - Cleanly disconnects and tears down tracks when the call ends.
final class LiveKitCallMediaController extends ChangeNotifier {
  LiveKitCallMediaController({required this.callStateMachine}) {
    _sub = callStateMachine.stream.listen(_onCallSnapshot);
  }

  final ImCallStateMachine callStateMachine;
  StreamSubscription<ImActiveCallSnapshot?>? _sub;
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _roomListener;
  String? _connectedCallId;
  bool _connecting = false;
  int _connectGeneration = 0;

  lk.Room? get room => _room;

  lk.VideoTrack? get localVideoTrack {
    final pubs = _room?.localParticipant?.videoTrackPublications;
    if (pubs == null || pubs.isEmpty) return null;
    for (final pub in pubs) {
      if (pub.track is lk.VideoTrack && !pub.muted) {
        return pub.track! as lk.VideoTrack;
      }
    }
    return null;
  }

  lk.VideoTrack? get remoteVideoTrack {
    final remotes = _room?.remoteParticipants.values;
    if (remotes == null) return null;
    for (final p in remotes) {
      for (final pub in p.videoTrackPublications) {
        if (pub.track is lk.VideoTrack && !pub.muted) {
          return pub.track! as lk.VideoTrack;
        }
      }
    }
    return null;
  }

  String? get videoQualityLabel {
    lk.VideoDimensions? dims;
    final remotes = _room?.remoteParticipants.values;
    if (remotes != null) {
      for (final p in remotes) {
        for (final pub in p.videoTrackPublications) {
          if (!pub.muted && pub.dimensions != null) {
            dims = pub.dimensions;
            break;
          }
        }
        if (dims != null) break;
      }
    }
    if (dims == null) {
      final localPubs = _room?.localParticipant?.videoTrackPublications;
      if (localPubs != null) {
        for (final pub in localPubs) {
          if (!pub.muted && pub.dimensions != null) {
            dims = pub.dimensions;
            break;
          }
        }
      }
    }
    if (dims == null) return null;
    final shortEdge = dims.width < dims.height ? dims.width : dims.height;
    if (shortEdge <= 0) return null;
    if (shortEdge >= 2160) return '4K';
    if (shortEdge >= 1440) return '2K';
    if (shortEdge >= 1000) return '1080p';
    if (shortEdge >= 700) return '720p';
    if (shortEdge >= 500) return '540p';
    if (shortEdge >= 340) return '360p';
    return '${shortEdge}p';
  }

  void _onCallSnapshot(ImActiveCallSnapshot? call) {
    if (call == null || call.state == CallState.ended) {
      unawaited(_disconnect());
      return;
    }

    // Halt any ongoing voice message playback/recording immediately.
    unawaited(VoiceMessageAudioArbiter.instance.suspendForRtcCall());

    final grant = call.mediaGrant;
    if (grant != null &&
        call.audioSessionActivated &&
        _connectedCallId != call.callId.rawValue &&
        !_connecting) {
      unawaited(_connect(call, grant));
    } else if (_room != null) {
      // Sync mute / camera (including mid-call upgrade/downgrade) / speaker flags.
      unawaited(_room?.localParticipant?.setMicrophoneEnabled(!call.isMuted));
      unawaited(
        _room?.localParticipant?.setCameraEnabled(
          call.kind == CallKind.video && call.isCameraEnabled,
        ),
      );
      unawaited(
        lk.AudioManager.instance.setSpeakerOutputPreferred(call.isSpeakerOn),
      );
    }
  }

  Future<void> switchCamera() async {
    final pubs = _room?.localParticipant?.videoTrackPublications;
    if (pubs == null) return;
    for (final pub in pubs) {
      final track = pub.track;
      if (track is lk.LocalVideoTrack) {
        final currentOpts = track.currentOptions;
        if (currentOpts is lk.CameraCaptureOptions) {
          final nextPos = currentOpts.cameraPosition == lk.CameraPosition.front
              ? lk.CameraPosition.back
              : lk.CameraPosition.front;
          await track.setCameraPosition(nextPos);
          notifyListeners();
        }
        return;
      }
    }
  }

  Future<void> _connect(
    ImActiveCallSnapshot call,
    ImCallMediaGrant grant,
  ) async {
    final gen = ++_connectGeneration;
    _connecting = true;
    lk.Room? room;
    lk.EventsListener<lk.RoomEvent>? listener;
    try {
      await _disconnect(bumpGeneration: false);
      if (gen != _connectGeneration ||
          callStateMachine.currentCall?.callId != call.callId) {
        return;
      }
      room = lk.Room(
        roomOptions: lk.RoomOptions(
          defaultCameraCaptureOptions: const lk.CameraCaptureOptions(
            params: lk.VideoParametersPresets.h1080_169,
          ),
          defaultVideoPublishOptions: lk.VideoPublishOptions(
            videoEncoding: lk.VideoParametersPresets.h1080_169.encoding,
            simulcast: true,
          ),
          adaptiveStream: true,
          dynacast: true,
        ),
      );
      final callId = call.callId;
      listener = room.createListener()
        ..on<lk.RoomEvent>((_) => notifyListeners())
        ..on<lk.ParticipantConnectedEvent>((_) {
          if (gen == _connectGeneration) {
            callStateMachine.onRtcPeerConnected(callId);
          }
        })
        ..on<lk.ParticipantDisconnectedEvent>((_) {
          if (gen == _connectGeneration) {
            callStateMachine.onRemoteRtcParticipantLeft(callId);
          }
        })
        ..on<lk.RoomDisconnectedEvent>((event) {
          if (gen == _connectGeneration) {
            final reason = event.reason;
            final roomDeleted =
                reason == lk.DisconnectReason.roomDeleted ||
                reason == lk.DisconnectReason.participantRemoved ||
                reason == lk.DisconnectReason.roomClosed;
            callStateMachine.onRtcRoomDisconnected(
              callId,
              roomDeleted: roomDeleted,
            );
          }
        });
      await room.connect(grant.signalingUrl, grant.accessToken);
      if (gen != _connectGeneration ||
          callStateMachine.currentCall?.callId != call.callId) {
        await listener.dispose();
        await room.disconnect();
        await room.dispose();
        return;
      }
      _room = room;
      _roomListener = listener;
      _connectedCallId = call.callId.rawValue;
      await room.localParticipant?.setMicrophoneEnabled(!call.isMuted);
      if (call.kind == CallKind.video) {
        await room.localParticipant?.setCameraEnabled(call.isCameraEnabled);
      }
      await lk.AudioManager.instance.setSpeakerOutputPreferred(call.isSpeakerOn);
      if (gen != _connectGeneration ||
          callStateMachine.currentCall?.callId != call.callId) {
        await _disconnect(bumpGeneration: false);
        return;
      }
      if (room.remoteParticipants.isNotEmpty) {
        callStateMachine.onRtcPeerConnected(callId);
      }
      notifyListeners();
    } catch (_) {
      if (gen != _connectGeneration) {
        try {
          await listener?.dispose();
          await room?.disconnect();
          await room?.dispose();
        } catch (_) {}
      }
      // Keep signaling state alive even if media negotiation retries.
    } finally {
      if (gen == _connectGeneration) {
        _connecting = false;
      }
    }
  }

  Future<void> _disconnect({bool bumpGeneration = true}) async {
    if (bumpGeneration) {
      _connectGeneration++;
      _connecting = false;
    }
    _connectedCallId = null;
    final listener = _roomListener;
    _roomListener = null;
    final room = _room;
    _room = null;
    if (room != null) {
      notifyListeners();
    }
    if (listener != null) {
      try {
        await listener.dispose();
      } catch (_) {}
    }
    if (room != null) {
      try {
        await room.disconnect();
        await room.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_disconnect());
    super.dispose();
  }
}
