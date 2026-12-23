import 'identifiers.dart';

enum RoomKind {
  direct(1),
  group(2);

  const RoomKind(this.wireValue);
  final int wireValue;
}

enum RelationshipState {
  none,
  pendingOutgoing,
  pendingIncoming,
  friends,
  blocked,
}

enum MessageKind {
  text,
  image,
  voice,
  video,
  file,
  sticker,
  callRecord,
  systemNotice,
}

enum CallKind {
  audio(1),
  video(2);

  const CallKind(this.wireValue);
  final int wireValue;

  bool get isVideo => this == CallKind.video;
}

enum CallState {
  ringing(1),
  connecting(2),
  active(3),
  ended(4);

  const CallState(this.wireValue);
  final int wireValue;

  bool get isTerminal => this == CallState.ended;
}

enum CallEndReason {
  completed(1),
  cancelled(2),
  rejected(3),
  missed(4),
  busy(5),
  failed(6),
  answeredElsewhere(7);

  const CallEndReason(this.wireValue);
  final int wireValue;
}

/// Immutable timeline call record matching Swift `IMCore.CallRecord`.
final class CallRecord {
  const CallRecord({
    required this.callId,
    required this.initialKind,
    required this.finalKind,
    required this.endReason,
    required this.durationMilliseconds,
    required this.callerUserId,
  });

  final CallId callId;
  final CallKind initialKind;
  final CallKind finalKind;
  final CallEndReason endReason;
  final int durationMilliseconds;
  final UserId callerUserId;

  String get summaryPreviewText => switch (finalKind) {
    CallKind.audio => '[语音通话]',
    CallKind.video => '[视频通话]',
  };

  String statusText({required bool isOutgoing}) {
    switch (endReason) {
      case CallEndReason.completed:
        final totalSeconds = durationMilliseconds ~/ 1000;
        final hours = totalSeconds ~/ 3600;
        final minutes = (totalSeconds % 3600) ~/ 60;
        final seconds = totalSeconds % 60;
        String pad(int n) => n.toString().padLeft(2, '0');
        if (hours > 0) {
          return '通话时长 ${pad(hours)}:${pad(minutes)}:${pad(seconds)}';
        }
        return '通话时长 ${pad(minutes)}:${pad(seconds)}';
      case CallEndReason.cancelled:
        return isOutgoing ? '已取消' : '对方已取消';
      case CallEndReason.rejected:
        return isOutgoing ? '对方已拒绝' : '已拒绝';
      case CallEndReason.missed:
        return isOutgoing ? '对方无应答' : '未接听';
      case CallEndReason.busy:
        return '对方忙线中';
      case CallEndReason.failed:
        return '通话中断';
      case CallEndReason.answeredElsewhere:
        return '已在其他设备接听';
    }
  }
}

/// Constants matching `IMCore.ResourceBlockManifest`.
abstract final class ResourceBlockManifestConstants {
  static const int blockByteCount = 1048576; // 1 MiB
  static const int maximumByteCount = 512 * blockByteCount; // 512 MiB
  static const String manifestDigestPrefix = 'im-resource-blocks-v1\x00';

  static int expectedBlockCount(int byteCount) {
    if (byteCount < 1 || byteCount > maximumByteCount) {
      throw RangeError.range(byteCount, 1, maximumByteCount, 'byteCount');
    }
    return ((byteCount - 1) ~/ blockByteCount) + 1;
  }
}
