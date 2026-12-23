import 'package:im_core/im_core.dart';

import 'sqlite_local_store.dart';

final class RoomEventGap {
  const RoomEventGap({
    required this.gapId,
    required this.roomId,
    required this.startSeq,
    required this.endSeq,
    required this.createdAtMs,
  });

  final int gapId;
  final RoomId roomId;
  final int startSeq;
  final int endSeq;
  final int createdAtMs;

  int get span => endSeq >= startSeq ? (endSeq - startSeq + 1) : 0;
}

/// Group event sequence gap detector & room recovery engine aligned with iOS
/// `GRDBRoomEventGaps` + `RoomRecoveryEngine`.
final class ImRoomRecoveryService {
  ImRoomRecoveryService(
    this._store, {
    this.fullRecoveryThreshold = 200,
  });

  final SqliteImLocalStore _store;
  final int fullRecoveryThreshold;

  /// Records a sequence gap `[lastAppliedSeq + 1, incomingSeq - 1]` when a group
  /// event arrives out-of-order or after a disconnect.
  bool recordIfGapDetected({
    required RoomId roomId,
    required int lastAppliedSeq,
    required int incomingSeq,
  }) {
    if (incomingSeq <= lastAppliedSeq + 1) {
      return false;
    }
    _store.insertRoomEventGap(
      roomId: roomId,
      startSeq: lastAppliedSeq + 1,
      endSeq: incomingSeq - 1,
    );
    return true;
  }

  List<RoomEventGap> listGaps({RoomId? roomId}) =>
      _store.listRoomEventGaps(roomId: roomId);

  /// Repairs all persisted gaps for [roomId] (or all rooms). Small gaps are filled
  /// via [pullRange]; oversized gaps trigger [triggerFullRoomRecovery].
  Future<int> repairGaps({
    RoomId? roomId,
    required Future<void> Function(RoomId roomId, int startSeq, int endSeq)
        pullRange,
    Future<void> Function(RoomId roomId)? triggerFullRoomRecovery,
  }) async {
    final gaps = listGaps(roomId: roomId);
    var repaired = 0;
    for (final gap in gaps) {
      if (gap.span > fullRecoveryThreshold && triggerFullRoomRecovery != null) {
        await triggerFullRoomRecovery(gap.roomId);
        _store.clearRoomEventGaps(gap.roomId);
        repaired++;
        continue;
      }
      await pullRange(gap.roomId, gap.startSeq, gap.endSeq);
      _store.deleteRoomEventGap(gap.gapId);
      repaired++;
    }
    return repaired;
  }
}
