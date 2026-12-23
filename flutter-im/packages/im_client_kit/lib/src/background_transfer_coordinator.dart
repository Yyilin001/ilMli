import 'dart:async';
import 'dart:io';

import 'package:im_core/im_core.dart';

import 'media_remote_service.dart';
import 'media_transfer_manager.dart';
import 'sqlite_local_store.dart';

enum BackgroundTransferDirection {
  upload,
  download,
}

enum BackgroundTransferState {
  queued,
  running,
  paused,
  completed,
  failed,
  cancelled,
}

final class BackgroundTransferRecord {
  const BackgroundTransferRecord({
    required this.transferId,
    required this.direction,
    required this.mediaId,
    this.roomId,
    this.messageId,
    required this.localPath,
    required this.contentType,
    this.totalBytes = 0,
    this.completedBytes = 0,
    required this.state,
    required this.updatedAtMs,
  });

  final String transferId;
  final BackgroundTransferDirection direction;
  final String mediaId;
  final String? roomId;
  final String? messageId;
  final String localPath;
  final String contentType;
  final int totalBytes;
  final int completedBytes;
  final BackgroundTransferState state;
  final int updatedAtMs;

  double get progress =>
      totalBytes > 0 ? (completedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
}

/// Durable transfer queue with pause/resume/cancel & relaunch recovery,
/// aligned with iOS `BackgroundTransferCoordinator` + `GRDBBackgroundTransfers`.
final class ImBackgroundTransferCoordinator {
  ImBackgroundTransferCoordinator({
    required SqliteImLocalStore store,
    required ImMediaRemoteService mediaService,
  }) : _store = store,
       _mediaService = mediaService;

  final SqliteImLocalStore _store;
  final ImMediaRemoteService _mediaService;
  final Map<String, MediaTransferCancelToken> _activeTokens =
      <String, MediaTransferCancelToken>{};
  final StreamController<BackgroundTransferRecord> _updatesController =
      StreamController<BackgroundTransferRecord>.broadcast();

  Stream<BackgroundTransferRecord> get updates => _updatesController.stream;

  List<BackgroundTransferRecord> listTransfers() =>
      _store.listBackgroundTransfers();

  /// Enqueues a resumable download job persisted to SQLite and starts it.
  BackgroundTransferRecord enqueueDownload({
    required MediaId mediaId,
    required RoomId roomId,
    required MessageId messageId,
    required String contentType,
    int totalBytes = 0,
  }) {
    final transferId = 'dl_${mediaId.rawValue.toUpperCase()}';
    final record = BackgroundTransferRecord(
      transferId: transferId,
      direction: BackgroundTransferDirection.download,
      mediaId: mediaId.rawValue.toUpperCase(),
      roomId: roomId.rawValue.toUpperCase(),
      messageId: messageId.rawValue.toUpperCase(),
      localPath: '',
      contentType: contentType,
      totalBytes: totalBytes,
      completedBytes: 0,
      state: BackgroundTransferState.queued,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _persistAndEmit(record);
    return record;
  }

  /// Pauses an active transfer while retaining its `.part` file on disk for resume.
  void pause(String transferId) {
    _activeTokens.remove(transferId)?.cancel();
    final existing = listTransfers()
        .where((t) => t.transferId == transferId)
        .firstOrNull;
    if (existing != null) {
      _persistAndEmit(
        BackgroundTransferRecord(
          transferId: existing.transferId,
          direction: existing.direction,
          mediaId: existing.mediaId,
          roomId: existing.roomId,
          messageId: existing.messageId,
          localPath: existing.localPath,
          contentType: existing.contentType,
          totalBytes: existing.totalBytes,
          completedBytes: existing.completedBytes,
          state: BackgroundTransferState.paused,
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }
  }

  /// Cancels and removes a transfer record.
  void cancel(String transferId) {
    _activeTokens.remove(transferId)?.cancel();
    _store.deleteBackgroundTransfer(transferId);
  }

  /// Resumes all queued/paused download jobs (called on app launch or reconnect).
  Future<int> resumePendingDownloads() async {
    final pending = listTransfers().where(
      (t) =>
          t.direction == BackgroundTransferDirection.download &&
          (t.state == BackgroundTransferState.queued ||
              t.state == BackgroundTransferState.paused ||
              t.state == BackgroundTransferState.running),
    );
    var completed = 0;
    for (final job in pending) {
      if (job.roomId == null || job.messageId == null) continue;
      final token = MediaTransferCancelToken();
      _activeTokens[job.transferId] = token;
      _persistAndEmit(
        BackgroundTransferRecord(
          transferId: job.transferId,
          direction: job.direction,
          mediaId: job.mediaId,
          roomId: job.roomId,
          messageId: job.messageId,
          localPath: job.localPath,
          contentType: job.contentType,
          totalBytes: job.totalBytes,
          completedBytes: job.completedBytes,
          state: BackgroundTransferState.running,
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      try {
        final File file = await _mediaService.downloadMediaResumable(
          mediaId: MediaId(job.mediaId),
          roomId: RoomId(job.roomId!),
          messageId: MessageId(job.messageId!),
          tier: MediaCacheTier.original,
          contentType: job.contentType,
          cancelToken: token,
          onProgress: (received, total) {
            _persistAndEmit(
              BackgroundTransferRecord(
                transferId: job.transferId,
                direction: job.direction,
                mediaId: job.mediaId,
                roomId: job.roomId,
                messageId: job.messageId,
                localPath: job.localPath,
                contentType: job.contentType,
                totalBytes: total > 0 ? total : job.totalBytes,
                completedBytes: received,
                state: BackgroundTransferState.running,
                updatedAtMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
          },
        );
        final len = await file.length();
        _persistAndEmit(
          BackgroundTransferRecord(
            transferId: job.transferId,
            direction: job.direction,
            mediaId: job.mediaId,
            roomId: job.roomId,
            messageId: job.messageId,
            localPath: file.path,
            contentType: job.contentType,
            totalBytes: len,
            completedBytes: len,
            state: BackgroundTransferState.completed,
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        completed++;
      } catch (_) {
        if (!token.isCancelled) {
          _persistAndEmit(
            BackgroundTransferRecord(
              transferId: job.transferId,
              direction: job.direction,
              mediaId: job.mediaId,
              roomId: job.roomId,
              messageId: job.messageId,
              localPath: job.localPath,
              contentType: job.contentType,
              totalBytes: job.totalBytes,
              completedBytes: job.completedBytes,
              state: BackgroundTransferState.failed,
              updatedAtMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        }
      } finally {
        _activeTokens.remove(job.transferId);
      }
    }
    return completed;
  }

  void _persistAndEmit(BackgroundTransferRecord record) {
    _store.upsertBackgroundTransfer(record);
    if (!_updatesController.isClosed) {
      _updatesController.add(record);
    }
  }

  Future<void> close() async {
    for (final token in _activeTokens.values) {
      token.cancel();
    }
    _activeTokens.clear();
    await _updatesController.close();
  }
}
