import 'dart:convert';
import 'dart:math';

import 'package:im_core/im_core.dart';

import 'sqlite_local_store.dart';

enum OperationWorkKind {
  profileUpdate,
  contactRemark,
  groupNickname,
  readReceipt,
  preferenceUpdate,
  groupAction,
  mediaSend,
}

enum OperationWorkStatus {
  pending,
  running,
  failed,
}

final class OperationWorkRecord {
  const OperationWorkRecord({
    required this.operationId,
    required this.kind,
    required this.payload,
    required this.attemptCount,
    required this.status,
    required this.nextRetryAtMs,
    required this.createdAtMs,
    this.lastError,
  });

  final String operationId;
  final OperationWorkKind kind;
  final Map<String, Object?> payload;
  final int attemptCount;
  final OperationWorkStatus status;
  final int nextRetryAtMs;
  final int createdAtMs;
  final String? lastError;
}

/// Durable idempotent write-operation queue with exponential backoff retry &
/// crash recovery, aligned with iOS `OperationWorkStore` + `CommandRetryScheduler`.
final class ImOperationWorkService {
  ImOperationWorkService(
    this._store, {
    this.maxAttempts = 8,
    int Function()? nowMsProvider,
  }) : _nowMs = nowMsProvider ?? (() => DateTime.now().millisecondsSinceEpoch);

  final SqliteImLocalStore _store;
  final int maxAttempts;
  final int Function() _nowMs;

  /// Enqueues an idempotent write operation into SQLite before network submission.
  OperationWorkRecord enqueue({
    required OperationWorkKind kind,
    required Map<String, Object?> payload,
    String? operationId,
  }) {
    final now = _nowMs();
    final record = OperationWorkRecord(
      operationId: operationId ?? UuidBytesCodec.generateV4().toUpperCase(),
      kind: kind,
      payload: payload,
      attemptCount: 0,
      status: OperationWorkStatus.pending,
      nextRetryAtMs: now,
      createdAtMs: now,
    );
    _store.upsertOperationWork(
      operationId: record.operationId,
      kind: record.kind.name,
      payloadJson: jsonEncode(record.payload),
      attemptCount: record.attemptCount,
      status: record.status.name,
      nextRetryAtMs: record.nextRetryAtMs,
      createdAtMs: record.createdAtMs,
    );
    return record;
  }

  List<OperationWorkRecord> listPending({bool dueOnly = false}) {
    final rows = _store.listOperationWork(
      dueBeforeMs: dueOnly ? _nowMs() : null,
    );
    return [
      for (final r in rows)
        OperationWorkRecord(
          operationId: r.operationId,
          kind: OperationWorkKind.values.firstWhere(
            (k) => k.name == r.kind,
            orElse: () => OperationWorkKind.groupAction,
          ),
          payload: (jsonDecode(r.payloadJson) as Map<String, dynamic>)
              .cast<String, Object?>(),
          attemptCount: r.attemptCount,
          status: OperationWorkStatus.values.firstWhere(
            (s) => s.name == r.status,
            orElse: () => OperationWorkStatus.pending,
          ),
          nextRetryAtMs: r.nextRetryAtMs,
          createdAtMs: r.createdAtMs,
          lastError: r.lastError,
        ),
    ];
  }

  /// Drains all due pending operations using [executor], deleting succeeded items
  /// and scheduling exponential backoff on transient failures.
  Future<int> drainDue(
    Future<void> Function(OperationWorkRecord op) executor,
  ) async {
    final due = listPending(dueOnly: true);
    var completed = 0;
    for (final op in due) {
      if (op.status == OperationWorkStatus.failed) continue;
      try {
        await executor(op);
        _store.deleteOperationWork(op.operationId);
        completed++;
      } catch (error) {
        final nextAttempts = op.attemptCount + 1;
        final exhausted = nextAttempts >= maxAttempts;
        final backoffMs = min(60000, 1000 * (1 << min(nextAttempts - 1, 6)));
        _store.upsertOperationWork(
          operationId: op.operationId,
          kind: op.kind.name,
          payloadJson: jsonEncode(op.payload),
          attemptCount: nextAttempts,
          status: exhausted
              ? OperationWorkStatus.failed.name
              : OperationWorkStatus.pending.name,
          nextRetryAtMs: _nowMs() + backoffMs,
          createdAtMs: op.createdAtMs,
          lastError: error.toString(),
        );
      }
    }
    return completed;
  }
}
