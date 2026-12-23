import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart' as proto;
import 'package:im_protocol/src/generated/im_realtime/realtime.pb.dart'
    as wire;

import 'http_auth_repository.dart';
import 'media_remote_service.dart';
import 'send_message_fingerprint.dart';
import 'session_models.dart';
import 'snapshot_decoder.dart';
import 'sqlite_local_store.dart';
import 'tls_realtime_client.dart';

sealed class LiveSyncEvent {
  const LiveSyncEvent();
}

final class LiveRoomsUpdatedEvent extends LiveSyncEvent {
  const LiveRoomsUpdatedEvent(this.rooms);
  final List<StoredRoomRecord> rooms;
}

final class LiveMessageReceivedEvent extends LiveSyncEvent {
  const LiveMessageReceivedEvent({
    required this.slotId,
    required this.message,
  });

  final int slotId;
  final StoredMessageRecord message;
}

final class LiveMessageUpdatedEvent extends LiveSyncEvent {
  const LiveMessageUpdatedEvent({
    required this.slotId,
    required this.message,
  });

  final int slotId;
  final StoredMessageRecord message;
}

final class LiveReadReceiptEvent extends LiveSyncEvent {
  const LiveReadReceiptEvent({
    required this.roomId,
    required this.readThroughSequence,
  });

  final RoomId roomId;
  final int readThroughSequence;
}

final class LiveRelationshipRecord {
  const LiveRelationshipRecord({
    required this.targetUserId,
    required this.state,
    this.requestedByUserId,
    required this.updatedAtMs,
  });

  final UserId targetUserId;
  /// `'none' | 'pending' | 'accepted'`
  final String state;
  final UserId? requestedByUserId;
  final int updatedAtMs;
}

final class LiveRelationshipEvent extends LiveSyncEvent {
  const LiveRelationshipEvent(this.record);
  final LiveRelationshipRecord record;
}

final class LiveUserBlockEvent extends LiveSyncEvent {
  const LiveUserBlockEvent({
    required this.targetUserId,
    required this.isBlocked,
  });

  final UserId targetUserId;
  final bool isBlocked;
}

final class LiveFavoriteRecord {
  const LiveFavoriteRecord({
    required this.favoriteId,
    this.sourceRoomId,
    this.sourceMessageId,
    required this.senderName,
    required this.sourceName,
    required this.text,
    required this.attachmentCount,
    required this.savedAtMs,
  });

  final String favoriteId;
  final RoomId? sourceRoomId;
  final MessageId? sourceMessageId;
  final String senderName;
  final String sourceName;
  final String text;
  final int attachmentCount;
  final int savedAtMs;
}

final class LiveFavoriteEvent extends LiveSyncEvent {
  const LiveFavoriteEvent({required this.favoriteId, this.record});

  final String favoriteId;
  /// `null` indicates the favorite was removed.
  final LiveFavoriteRecord? record;
}

final class LiveContactAliasInvalidatedEvent extends LiveSyncEvent {
  const LiveContactAliasInvalidatedEvent(this.targetUserId);

  final UserId targetUserId;
}

final class LiveRoomAnnouncementEvent extends LiveSyncEvent {
  const LiveRoomAnnouncementEvent({required this.roomId, required this.body});
  final RoomId roomId;
  final String body;
}

final class LiveRoomPinnedMessageEvent extends LiveSyncEvent {
  const LiveRoomPinnedMessageEvent({
    required this.roomId,
    required this.messageId,
    required this.isPinned,
  });

  final RoomId roomId;
  final MessageId messageId;
  final bool isPinned;
}

final class LivePresenceEvent extends LiveSyncEvent {
  const LivePresenceEvent({
    required this.roomId,
    required this.targetUserId,
    required this.isOnline,
    this.expiresAtMs = 0,
  });

  final RoomId roomId;
  final UserId targetUserId;
  final bool isOnline;
  final int expiresAtMs;
}

final class LiveTypingEvent extends LiveSyncEvent {
  const LiveTypingEvent({
    required this.roomId,
    required this.userId,
    required this.isTyping,
    this.expiresAtMs = 0,
  });

  final RoomId roomId;
  final UserId userId;
  final bool isTyping;
  final int expiresAtMs;
}

final class LiveRoomMemberInfo {
  const LiveRoomMemberInfo({
    required this.userId,
    required this.role,
  });

  final UserId userId;
  final String role;
}

final class LiveSyncStatusEvent extends LiveSyncEvent {
  const LiveSyncStatusEvent({
    required this.connectionState,
    this.isSyncing = false,
    this.errorMessage,
  });

  final ImConnectionState connectionState;
  final bool isSyncing;
  final String? errorMessage;
}

final class LiveRoomTailResult {
  const LiveRoomTailResult({
    required this.messages,
    required this.hasOlder,
    required this.oldestSequence,
    required this.newestSequence,
  });

  final List<StoredMessageRecord> messages;
  final bool hasOlder;
  final int oldestSequence;
  final int newestSequence;
}

/// Real `IMServer` synchronization, room directory, history pagination,
/// and idempotent message-sending service backed by [SqliteImLocalStore].
final class ImLiveSyncService {
  ImLiveSyncService({
    required this.environment,
    required this.credentialStore,
    required this.authRepository,
    required this.localStore,
    TlsRealtimeClient? realtimeClient,
  }) : _realtime = realtimeClient ?? TlsRealtimeClient(environment: environment);

  final proto.ImServerEnvironment environment;
  final ImSecureCredentialStore credentialStore;
  final HttpImAuthRepository authRepository;
  final SqliteImLocalStore localStore;
  final TlsRealtimeClient _realtime;

  final StreamController<LiveSyncEvent> _events =
      StreamController<LiveSyncEvent>.broadcast();
  final Map<String, String> _directPeerNames = <String, String>{};
  final Map<String, String> _directPeerHandles = <String, String>{};
  final Map<String, UserId> _directPeerUserIds = <String, UserId>{};
  final Map<String, String> _groupTitles = <String, String>{};
  final Set<String> _subscribedRooms = <String>{};
  final Set<String> _pullingRooms = <String>{};
  final Map<String, int> _pendingRoomHeads = <String, int>{};

  StreamSubscription<proto.Envelope>? _pushSub;
  StreamSubscription<ImConnectionState>? _connSub;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  UserId? _currentUserId;
  bool _running = false;
  bool _syncInFlight = false;
  bool _syncRequestedAgain = false;
  String _syncToken = '';
  int _generation = 1;

  Stream<LiveSyncEvent> get events => _events.stream;
  TlsRealtimeClient get realtimeClient => _realtime;
  UserId? get currentUserId => _currentUserId;

  Map<String, String> get directPeerHandles =>
      Map<String, String>.unmodifiable(_directPeerHandles);
  Map<String, UserId> get directPeerUserIds =>
      Map<String, UserId>.unmodifiable(_directPeerUserIds);

  Future<void> start() async {
    if (_running) return;
    _running = true;
    _generation = localStore.getPersonalSyncGeneration();
    _syncToken = localStore.getPersonalSyncToken();

    // Emit locally cached SQLite rooms immediately before network completes.
    final cached = localStore.listRooms();
    for (final r in cached) {
      if (r.kind == RoomKind.direct) {
        if (r.peerUserId != null) {
          _directPeerUserIds[r.roomId.rawValue] = r.peerUserId!;
        }
        if (r.title.isNotEmpty && !r.title.startsWith('联系人 ')) {
          _directPeerNames[r.roomId.rawValue] = r.title;
        }
      } else if (r.title.isNotEmpty && !r.title.startsWith('群聊 ')) {
        _groupTitles[r.roomId.rawValue] = r.title;
      }
    }
    if (cached.isNotEmpty) {
      _emit(LiveRoomsUpdatedEvent(cached));
    }

    _connSub = _realtime.connectionStates.listen((state) {
      _emit(LiveSyncStatusEvent(connectionState: state));
      if (state == ImConnectionState.disconnected && _running) {
        _subscribedRooms.clear();
        _scheduleReconnect();
      } else if (state == ImConnectionState.connected) {
        _reconnectAttempt = 0;
        _reconnectTimer?.cancel();
        _reconnectTimer = null;
      }
    });
    _pushSub = _realtime.incomingPushes.listen(_onServerPush);

    await connectAndSync();
  }

  void _scheduleReconnect() {
    if (!_running || _reconnectTimer != null) return;
    const delays = <int>[1, 2, 4, 8, 15];
    final seconds = delays[_reconnectAttempt < delays.length
        ? _reconnectAttempt
        : delays.length - 1];
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      if (_running && _realtime.connectionState != ImConnectionState.connected) {
        unawaited(connectAndSync());
      }
    });
  }

  Future<void> connectAndSync() async {
    if (!_running) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _emit(
      const LiveSyncStatusEvent(
        connectionState: ImConnectionState.connecting,
        isSyncing: true,
      ),
    );
    try {
      var creds = await credentialStore.loadCredentials();
      if (creds == null) {
        _running = false;
        authRepository.notifySessionInvalidated('本地登录凭据已失效，请重新登录');
        _emit(
          const LiveSyncStatusEvent(
            connectionState: ImConnectionState.disconnected,
            errorMessage: '登录会话已失效，请重新登录',
          ),
        );
        return;
      }
      if (creds.isAccessTokenExpired()) {
        creds = await authRepository.refreshCredentials(environment);
      }
      _currentUserId = creds.userId;

      if (_realtime.connectionState != ImConnectionState.connected) {
        _subscribedRooms.clear();
        try {
          await _realtime.connectAndAuthenticate(creds);
        } on ImRealtimeAuthRejectedException catch (authErr) {
          if (authErr.code == 'UNAUTHENTICATED' && !authErr.retryable) {
            creds = await authRepository.refreshCredentials(
              environment,
              rejectedAccessToken: creds.accessToken,
            );
            _currentUserId = creds.userId;
            await _realtime.connectAndAuthenticate(creds);
          } else {
            rethrow;
          }
        }
        // Best-effort account room changes registration (matches Swift RoomRecoveryEngine).
        try {
          await _realtime.sendRequest(
            FrameCommand.accountRoomChangesStart,
            (reqId, version) => proto.Envelope(
              requestId: Int64(reqId),
              protocolVersion: version,
              accountRoomChangesStart: proto.AccountRoomChangesStart(),
            ),
          );
        } catch (_) {
          // Non-fatal if server does not require explicit registration.
        }
      }
      await _runFullSyncCycle();
      _emit(
        LiveSyncStatusEvent(
          connectionState: _realtime.connectionState,
          isSyncing: false,
        ),
      );
    } on ImClientAuthException catch (error) {
      final hasCreds = (await credentialStore.loadCredentials()) != null;
      if (!hasCreds) {
        _running = false;
      }
      _emit(
        LiveSyncStatusEvent(
          connectionState: _realtime.connectionState,
          isSyncing: false,
          errorMessage: error.message,
        ),
      );
      if (_running) {
        _scheduleReconnect();
      }
    } catch (error) {
      _emit(
        LiveSyncStatusEvent(
          connectionState: _realtime.connectionState,
          isSyncing: false,
          errorMessage: error.toString(),
        ),
      );
      if (_running) {
        _scheduleReconnect();
      }
    }
  }

  Future<void> _runFullSyncCycle() async {
    if (!_running || _realtime.connectionState != ImConnectionState.connected) {
      return;
    }
    if (_syncInFlight) {
      _syncRequestedAgain = true;
      return;
    }
    _syncInFlight = true;
    try {
      do {
        if (!_running ||
            _realtime.connectionState != ImConnectionState.connected) {
          return;
        }
        _syncRequestedAgain = false;
        await _syncPersonalStream();
        await _syncRoomDirectoryAndLatest();
        final rooms = localStore.listRooms();
        _emit(LiveRoomsUpdatedEvent(rooms));
        await _subscribeAllRooms(rooms);
        await _drainPendingRoomHeads();
        await _flushPendingOutbox();
      } while (_syncRequestedAgain && _running);
    } finally {
      _syncInFlight = false;
    }
  }

  Future<void> _flushPendingOutbox() async {
    if (!_running ||
        _realtime.connectionState != ImConnectionState.connected ||
        _currentUserId == null) {
      return;
    }
    final pending = localStore.listPendingOutbox();
    for (final op in pending) {
      if (!_running || _realtime.connectionState != ImConnectionState.connected) {
        return;
      }
      try {
        await sendMessage(
          roomId: op.roomId,
          text: op.textBody,
          mediaIds: [for (final m in op.mediaIds) MediaId(m)],
          replyToMessageId: op.replyToMessageId,
          clientMessageId: op.clientMessageId,
        );
      } catch (_) {
        // Leave in pending_outbox for next reconnect cycle.
      }
    }
  }

  Future<void> _syncPersonalStream() async {
    var applied = localStore.getPersonalSyncWatermark();
    var forceSnapshot =
        (applied == 0 && _syncToken.isEmpty) ||
        localStore
            .listRooms()
            .any((r) => r.kind == RoomKind.direct && r.peerUserId == null);
    var retryCount = 0;
    for (var round = 0; round < 24; round++) {
      final reply = await _realtime.sendRequest(
        FrameCommand.syncPull,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          syncPull: proto.SyncPull(
            syncToken: forceSnapshot ? '' : _syncToken,
            maxRecords: 200,
            requireSnapshot: forceSnapshot,
            localGeneration: Int64(_generation),
            appliedSequence: Int64(forceSnapshot ? 0 : applied),
          ),
        ),
      );

      switch (reply.whichBody()) {
        case proto.Envelope_Body.error:
          // Server returns `RESET_PREPARING` (retryable: true) while building the
          // snapshot on cold start; wait `retryAfterSeconds` and retry just like iOS!
          if (reply.error.retryable && retryCount < 8 && _running) {
            retryCount++;
            final waitSec = reply.error.retryAfterSeconds > 0
                ? reply.error.retryAfterSeconds.clamp(1, 5)
                : 1;
            await Future<void>.delayed(Duration(seconds: waitSec));
            continue;
          }
          return;
        case proto.Envelope_Body.resetRequired:
          retryCount = 0;
          forceSnapshot = false;
          await _importSnapshot(reply.resetRequired);
          applied = localStore.getPersonalSyncWatermark();
        case proto.Envelope_Body.syncBatch:
          retryCount = 0;
          forceSnapshot = false;
          final batch = reply.syncBatch;
          _generation = batch.generation.toInt();
          _syncToken = batch.nextSyncToken;
          for (final rec in batch.records) {
            _applyPersonalPayload(rec.payload);
            final seq = rec.userSyncSequence.toInt();
            if (seq > applied) {
              applied = seq;
            }
          }
          localStore.setPersonalSyncWatermark(applied);
          localStore.setPersonalSyncGeneration(_generation);
          localStore.setPersonalSyncToken(_syncToken);
          if (batch.syncReceipt.isNotEmpty) {
            await _realtime.sendRequest(
              FrameCommand.syncAck,
              (reqId, version) => proto.Envelope(
                requestId: Int64(reqId),
                protocolVersion: version,
                syncAck: proto.SyncAck(
                  generation: batch.generation,
                  highestContiguousSequence: Int64(applied),
                  syncReceipt: batch.syncReceipt,
                ),
              ),
            );
          }
          if (!batch.hasMore) {
            return;
          }
        default:
          return;
      }
    }
  }

  Future<void> _importSnapshot(proto.ResetRequired reset) async {
    final manifestReply = await _realtime.sendRequest(
      FrameCommand.syncSnapshot,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        syncSnapshot: proto.SyncSnapshot(
          snapshotId: reset.snapshotId,
          generation: reset.generation,
        ),
      ),
    );
    if (manifestReply.whichBody() != proto.Envelope_Body.snapshotManifest) {
      return;
    }
    final manifest = manifestReply.snapshotManifest;
    for (var pageIndex = 0; pageIndex < manifest.pageCount; pageIndex++) {
      final pageReply = await _realtime.sendRequest(
        FrameCommand.snapshotPagePull,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          snapshotPagePull: proto.SnapshotPagePull(
            snapshotId: manifest.snapshotId,
            generation: manifest.generation,
            rootDigest: manifest.rootDigest,
            pageIndex: pageIndex,
          ),
        ),
      );
      if (pageReply.whichBody() != proto.Envelope_Body.snapshotPage) {
        break;
      }
      final items = SnapshotProjectionDecoder.decode(
        Uint8List.fromList(pageReply.snapshotPage.payload),
      );
      for (final item in items) {
        try {
          final payload = proto.PersonalSyncPayload.fromBuffer(item.payload);
          _applyPersonalPayload(payload);
        } catch (_) {
          // Ignore unknown/forward-compatible projection items.
        }
      }
    }

    _generation = manifest.generation.toInt();
    _syncToken = manifest.nextSyncToken;
    localStore.setPersonalSyncWatermark(manifest.baseUserSyncSequence.toInt());
    localStore.setPersonalSyncGeneration(_generation);
    localStore.setPersonalSyncToken(_syncToken);

    await _realtime.sendRequest(
      FrameCommand.snapshotAck,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        snapshotAck: proto.SnapshotAck(
          snapshotId: manifest.snapshotId,
          generation: manifest.generation,
          baseUserSyncSequence: manifest.baseUserSyncSequence,
          snapshotReceipt: manifest.syncReceipt,
        ),
      ),
    );
  }

  void _applyPersonalPayload(proto.PersonalSyncPayload payload) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    switch (payload.whichKind()) {
      case proto.PersonalSyncPayload_Kind.directRoomProfile:
        final p = payload.directRoomProfile;
        if (p.roomId.length != 16) return;
        final roomId = RoomId(UuidBytesCodec.decode(p.roomId));
        final display = p.displayName.trim().isNotEmpty
            ? p.displayName.trim()
            : '@${p.publicHandle}';
        _directPeerNames[roomId.rawValue] = display;
        if (p.publicHandle.isNotEmpty) {
          _directPeerHandles[roomId.rawValue] = p.publicHandle;
        }
        UserId? peerUser;
        if (p.targetUserId.length == 16) {
          peerUser = UserId(UuidBytesCodec.decode(p.targetUserId));
          _directPeerUserIds[roomId.rawValue] = peerUser;
        }
        localStore.upsertRoom(
          roomId: roomId,
          kind: RoomKind.direct,
          title: display,
          peerUserId: peerUser,
          updatedAtMs: p.updatedAtMs.toInt() > 0 ? p.updatedAtMs.toInt() : nowMs,
        );
      case proto.PersonalSyncPayload_Kind.groupCreated:
        final g = payload.groupCreated;
        if (g.roomId.length != 16) return;
        final roomId = RoomId(UuidBytesCodec.decode(g.roomId));
        final title = g.title.trim().isNotEmpty ? g.title.trim() : '群聊';
        _groupTitles[roomId.rawValue] = title;
        localStore.upsertRoom(
          roomId: roomId,
          kind: RoomKind.group,
          title: title,
          updatedAtMs: g.createdAtMs.toInt() > 0 ? g.createdAtMs.toInt() : nowMs,
        );
      case proto.PersonalSyncPayload_Kind.membershipChanged:
        final m = payload.membershipChanged;
        if (m.roomId.length != 16) return;
        final roomId = RoomId(UuidBytesCodec.decode(m.roomId));
        final title = m.title.trim().isNotEmpty
            ? m.title.trim()
            : (_groupTitles[roomId.rawValue] ?? '群聊');
        _groupTitles[roomId.rawValue] = title;
        localStore.upsertRoom(
          roomId: roomId,
          kind: RoomKind.group,
          title: title,
          updatedAtMs: m.createdAtMs.toInt() > 0 ? m.createdAtMs.toInt() : nowMs,
        );
      case proto.PersonalSyncPayload_Kind.directReadReceipt:
        final rr = payload.directReadReceipt;
        if (rr.roomId.length != 16 || !rr.isVisible) return;
        final roomId = RoomId(UuidBytesCodec.decode(rr.roomId));
        _emit(
          LiveReadReceiptEvent(
            roomId: roomId,
            readThroughSequence: rr.readThroughRoomSequence.toInt(),
          ),
        );
      case proto.PersonalSyncPayload_Kind.relationship:
        final rel = payload.relationship;
        if (rel.targetUserId.length != 16) return;
        final targetId = UserId(UuidBytesCodec.decode(rel.targetUserId));
        final reqBy = rel.requestedByUserId.length == 16
            ? UserId(UuidBytesCodec.decode(rel.requestedByUserId))
            : null;
        final stateName = switch (rel.state) {
          wire.RelationshipState.RELATIONSHIP_STATE_PENDING => 'pending',
          wire.RelationshipState.RELATIONSHIP_STATE_ACCEPTED => 'accepted',
          _ => 'none',
        };
        final updatedAtMs = rel.updatedAtMs.toInt() > 0
            ? rel.updatedAtMs.toInt()
            : nowMs;
        localStore.upsertRelationship(
          targetUserId: targetId,
          state: stateName,
          requestedByUserId: reqBy,
          updatedAtMs: updatedAtMs,
        );
        _emit(
          LiveRelationshipEvent(
            LiveRelationshipRecord(
              targetUserId: targetId,
              state: stateName,
              requestedByUserId: reqBy,
              updatedAtMs: updatedAtMs,
            ),
          ),
        );
      case proto.PersonalSyncPayload_Kind.roomHead:
        final head = payload.roomHead;
        if (head.roomId.length != 16) return;
        final roomId = RoomId(UuidBytesCodec.decode(head.roomId));
        final headSeq = head.roomSequence.toInt();
        final prevPending = _pendingRoomHeads[roomId.rawValue] ?? 0;
        if (headSeq > prevPending) {
          _pendingRoomHeads[roomId.rawValue] = headSeq;
        }
      case proto.PersonalSyncPayload_Kind.userBlock:
        final ub = payload.userBlock;
        if (ub.targetUserId.length != 16) return;
        final blockedTargetId = UserId(UuidBytesCodec.decode(ub.targetUserId));
        localStore.upsertUserBlock(
          targetUserId: blockedTargetId,
          isBlocked: ub.isBlocked,
          updatedAtMs: nowMs,
        );
        _emit(
          LiveUserBlockEvent(
            targetUserId: blockedTargetId,
            isBlocked: ub.isBlocked,
          ),
        );
      case proto.PersonalSyncPayload_Kind.favoriteSnapshot:
        final fav = payload.favoriteSnapshot;
        if (fav.id.length != 16) return;
        final favId = UuidBytesCodec.decode(fav.id);
        if (!fav.hasSnapshot()) {
          localStore.deleteFavorite(favId);
          _emit(LiveFavoriteEvent(favoriteId: favId));
        } else {
          final snap = fav.snapshot;
          final savedAtMs = snap.savedAtMs.toInt() > 0
              ? snap.savedAtMs.toInt()
              : nowMs;
          final sourceRoom = snap.sourceRoomId.length == 16
              ? RoomId(UuidBytesCodec.decode(snap.sourceRoomId))
              : null;
          final sourceMessage = snap.sourceMessageId.length == 16
              ? MessageId(UuidBytesCodec.decode(snap.sourceMessageId))
              : null;
          if (sourceRoom != null && sourceMessage != null) {
            localStore.upsertFavorite(
              StoredFavoriteRecord(
                favoriteId: favId,
                sourceRoomId: sourceRoom,
                sourceMessageId: sourceMessage,
                previewText: snap.text,
                createdAtMs: savedAtMs,
              ),
            );
          }
          _emit(
            LiveFavoriteEvent(
              favoriteId: favId,
              record: LiveFavoriteRecord(
                favoriteId: favId,
                sourceRoomId: sourceRoom,
                sourceMessageId: sourceMessage,
                senderName: snap.senderName,
                sourceName: snap.sourceName,
                text: snap.text,
                attachmentCount: snap.attachments.length,
                savedAtMs: savedAtMs,
              ),
            ),
          );
        }
      case proto.PersonalSyncPayload_Kind.contactAlias:
        final alias = payload.contactAlias;
        if (alias.targetUserId.length == 16) {
          _emit(
            LiveContactAliasInvalidatedEvent(
              UserId(UuidBytesCodec.decode(alias.targetUserId)),
            ),
          );
        }
      case proto.PersonalSyncPayload_Kind.conversationState:
        final c = payload.conversationState;
        if (c.roomId.length != 16) return;
        final roomId = RoomId(UuidBytesCodec.decode(c.roomId));
        final existing = localStore
            .listRooms()
            .where((r) => r.roomId == roomId)
            .firstOrNull;
        localStore.upsertRoom(
          roomId: roomId,
          kind: existing?.kind ?? RoomKind.direct,
          title: existing?.title ?? _resolveRoomTitle(roomId, RoomKind.direct),
          pinned: c.isPinned,
          muted: c.muteUntilMs.toInt() > nowMs,
          updatedAtMs: existing?.updatedAtMs ?? nowMs,
        );
      default:
        break;
    }
  }

  Future<void> _syncRoomDirectoryAndLatest() async {
    final entries = <proto.UserRoomDirectoryEntry>[];
    var cursor = '';
    for (var page = 0; page < 10; page++) {
      final reply = await _realtime.sendRequest(
        FrameCommand.userRoomDirectoryList,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          userRoomDirectoryList: proto.UserRoomDirectoryList(
            cursor: cursor,
            pageSize: 100,
          ),
        ),
      );
      if (reply.whichBody() != proto.Envelope_Body.userRoomDirectoryPage) {
        break;
      }
      final dirPage = reply.userRoomDirectoryPage;
      entries.addAll(dirPage.rooms);
      if (dirPage.nextCursor.isEmpty || dirPage.rooms.isEmpty) {
        break;
      }
      cursor = dirPage.nextCursor;
    }

    if (entries.isEmpty) {
      return;
    }

    final roomBytesList = [
      for (final e in entries)
        if (e.roomId.length == 16) e.roomId,
    ];
    final stateByRoom = <String, proto.RoomSyncState>{};
    final latestByRoom = <String, proto.RoomLatestVisibleSnapshot>{};

    // Fetch sync states (unread count, head) and latest visible previews in chunks of 50.
    for (var offset = 0; offset < roomBytesList.length; offset += 50) {
      final chunk = roomBytesList.sublist(
        offset,
        offset + 50 < roomBytesList.length ? offset + 50 : roomBytesList.length,
      );
      final stateReply = await _realtime.sendRequest(
        FrameCommand.roomSyncStateBatch,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          roomSyncStateBatch: proto.RoomSyncStateBatch(roomIds: chunk),
        ),
      );
      if (stateReply.whichBody() ==
          proto.Envelope_Body.roomSyncStateBatchResult) {
        for (final item in stateReply.roomSyncStateBatchResult.rooms) {
          if (item.roomId.length == 16 &&
              item.whichResult() == proto.RoomSyncStateResult_Result.state) {
            stateByRoom[UuidBytesCodec.decode(item.roomId)] = item.state;
          }
        }
      }

      final latestReply = await _realtime.sendRequest(
        FrameCommand.roomLatestVisibleBatch,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          roomLatestVisibleBatch: proto.RoomLatestVisibleBatch(roomIds: chunk),
        ),
      );
      if (latestReply.whichBody() ==
          proto.Envelope_Body.roomLatestVisibleBatchResult) {
        for (final item in latestReply.roomLatestVisibleBatchResult.rooms) {
          if (item.roomId.length == 16 &&
              item.whichResult() ==
                  proto.RoomLatestVisibleResult_Result.snapshot) {
            latestByRoom[UuidBytesCodec.decode(item.roomId)] = item.snapshot;
          }
        }
      }
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final entry in entries) {
      if (entry.roomId.length != 16) continue;
      final roomId = RoomId(UuidBytesCodec.decode(entry.roomId));
      final kind = entry.roomKind == wire.RoomKind.ROOM_KIND_GROUP
          ? RoomKind.group
          : RoomKind.direct;
      final state = stateByRoom[roomId.rawValue];
      final latestSnap = latestByRoom[roomId.rawValue];
      final latestMsg = latestSnap != null && latestSnap.hasLatest()
          ? latestSnap.latest
          : null;
      final preview = latestMsg == null
          ? '暂无消息'
          : (latestMsg.preview.isNotEmpty
                ? latestMsg.preview
                : (latestMsg.mediaCount > 0 ? '[媒体消息]' : ''));
      final updatedAtMs = latestMsg != null && latestMsg.createdAtMs.toInt() > 0
          ? latestMsg.createdAtMs.toInt()
          : nowMs;

      final existingRoom = localStore.getRoom(roomId);
      final serverHead = state?.head.toInt() ?? (latestSnap?.head.toInt() ?? 0);
      final existingApplied = existingRoom?.appliedGroupSequence ?? 0;
      // If we already pulled messages for this room previously and server head moved forward,
      // schedule an incremental GroupEventPull so live chats receive every new message.
      if (existingApplied > 0 && serverHead > existingApplied) {
        final prevPending = _pendingRoomHeads[roomId.rawValue] ?? 0;
        if (serverHead > prevPending) {
          _pendingRoomHeads[roomId.rawValue] = serverHead;
        }
      }
      UserId? peerUser =
          _directPeerUserIds[roomId.rawValue] ?? existingRoom?.peerUserId;
      // Backfill peerUserId for direct rooms on warm start / upgraded SQLite DBs.
      if (kind == RoomKind.direct && peerUser == null && _currentUserId != null) {
        try {
          final members = await listRoomMembers(roomId, pageSize: 10);
          for (final m in members) {
            if (m.userId != _currentUserId) {
              peerUser = m.userId;
              _directPeerUserIds[roomId.rawValue] = peerUser;
              break;
            }
          }
        } catch (_) {
          // Best-effort direct peer discovery.
        }
      }
      localStore.upsertRoom(
        roomId: roomId,
        kind: kind,
        title: _resolveRoomTitle(roomId, kind),
        unreadCount: state?.unreadCount.toInt() ?? 0,
        lastSequence: serverHead,
        appliedGroupSequence: existingApplied > 0 ? existingApplied : serverHead,
        lastPreview: preview,
        peerUserId: peerUser,
        updatedAtMs: updatedAtMs,
      );
    }
  }

  Future<void> _subscribeAllRooms(List<StoredRoomRecord> rooms) async {
    final limit = rooms.length < 100 ? rooms.length : 100;
    for (var i = 0; i < limit; i++) {
      final room = rooms[i];
      if (_subscribedRooms.contains(room.roomId.rawValue)) continue;
      _subscribedRooms.add(room.roomId.rawValue);
      final baseline = room.appliedGroupSequence > 0
          ? room.appliedGroupSequence
          : room.lastSequence;
      await _subscribeRoom(room.roomId, afterSequence: baseline);
    }
  }

  Future<void> _drainPendingRoomHeads() async {
    if (_pendingRoomHeads.isEmpty) return;
    final snapshot = Map<String, int>.of(_pendingRoomHeads);
    _pendingRoomHeads.clear();
    for (final entry in snapshot.entries) {
      final roomId = RoomId(entry.key);
      final targetHead = entry.value;
      final room = localStore.getRoom(roomId);
      final currentApplied = room?.appliedGroupSequence ?? 0;
      if (targetHead > currentApplied) {
        await _pullRoomEventsAfter(roomId, afterSequence: currentApplied);
      }
    }
  }

  /// Loads real message history for [roomId] via `GroupEventTailPull` and subscribes
  /// to real-time `GroupEventAvailable` notifications for this room.
  Future<LiveRoomTailResult> loadRoomTail(
    RoomId roomId, {
    int beforeRoomSequence = 0,
    int pageSize = 50,
  }) async {
    LiveRoomTailResult loadFromCache() {
      final cached = localStore.loadMessagesBefore(
        roomId: roomId,
        beforeSequence: beforeRoomSequence > 0 ? beforeRoomSequence : null,
        limit: pageSize,
      );
      return LiveRoomTailResult(
        messages: cached,
        hasOlder: false,
        oldestSequence: cached.isEmpty ? 0 : cached.first.sequence,
        newestSequence: cached.isEmpty ? 0 : cached.last.sequence,
      );
    }

    if (_realtime.connectionState != ImConnectionState.connected) {
      return loadFromCache();
    }

    final roomBytes = UuidBytesCodec.encode(roomId.rawValue);
    final proto.Envelope reply;
    try {
      reply = await _realtime.sendRequest(
        FrameCommand.groupEventTailPull,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          groupEventTailPull: proto.GroupEventTailPull(
            roomId: roomBytes,
            beforeRoomSequence: Int64(beforeRoomSequence),
            pageSize: pageSize,
          ),
        ),
      );
    } catch (_) {
      return loadFromCache();
    }
    if (reply.whichBody() != proto.Envelope_Body.groupEventTailPage) {
      // Some gateway deployments (e.g. routed/actor room stores) do not expose
      // GroupEventTailPull and return INVALID_ARGUMENT; fall back to the
      // universal GroupEventPull range query.
      return _loadRoomTailViaForwardPull(
        roomId,
        beforeRoomSequence: beforeRoomSequence,
        pageSize: pageSize,
        fallback: loadFromCache,
      );
    }

    final page = reply.groupEventTailPage;
    final parsed = <StoredMessageRecord>[];
    for (final ev in page.events) {
      final record = _decodeGroupEvent(roomId, ev);
      if (record != null) {
        parsed.add(record);
      }
    }
    if (parsed.isNotEmpty) {
      localStore.upsertMessages(parsed);
      localStore.updateRoomAppliedSequence(
        roomId,
        page.headRoomSequence.toInt() > parsed.last.sequence
            ? page.headRoomSequence.toInt()
            : parsed.last.sequence,
      );
    }

    // Subscribe to live room events after loading the latest tail.
    if (beforeRoomSequence == 0 && !_subscribedRooms.contains(roomId.rawValue)) {
      _subscribedRooms.add(roomId.rawValue);
      unawaited(
        _subscribeRoom(roomId, afterSequence: page.headRoomSequence.toInt()),
      );
    }

    return LiveRoomTailResult(
      messages: parsed,
      hasOlder: page.hasOlder,
      oldestSequence: page.oldestReturnedSequence.toInt(),
      newestSequence: page.newestReturnedSequence.toInt(),
    );
  }

  /// Universal fallback using `GroupEventPull` when `GroupEventTailPull` is
  /// unavailable on the target server deployment.
  Future<LiveRoomTailResult> _loadRoomTailViaForwardPull(
    RoomId roomId, {
    required int beforeRoomSequence,
    required int pageSize,
    required LiveRoomTailResult Function() fallback,
  }) async {
    if (_realtime.connectionState != ImConnectionState.connected) {
      return fallback();
    }
    final clampedPageSize = pageSize.clamp(1, 200);
    final room = localStore.getRoom(roomId);
    final knownHead = room?.lastSequence ?? 0;
    final startAfter = beforeRoomSequence > 0
        ? (beforeRoomSequence > clampedPageSize + 1
              ? beforeRoomSequence - clampedPageSize - 1
              : 0)
        : (knownHead > clampedPageSize ? knownHead - clampedPageSize : 0);

    final parsed = <StoredMessageRecord>[];
    var cursor = startAfter;
    var highestSeenSeq = knownHead;
    final roomBytes = UuidBytesCodec.encode(roomId.rawValue);

    try {
      final maxRounds = beforeRoomSequence == 0 ? 6 : 2;
      for (var round = 0; round < maxRounds; round++) {
        final reply = await _realtime.sendRequest(
          FrameCommand.groupEventPull,
          (reqId, version) => proto.Envelope(
            requestId: Int64(reqId),
            protocolVersion: version,
            groupEventPull: proto.GroupEventPull(
              roomId: roomBytes,
              afterRoomSequence: Int64(cursor),
              pageSize: clampedPageSize,
            ),
          ),
        );
        if (reply.whichBody() != proto.Envelope_Body.groupEventPage) {
          break;
        }
        final page = reply.groupEventPage;
        final events = List<proto.GroupEvent>.of(page.events)
          ..sort((a, b) => a.roomSequence.compareTo(b.roomSequence));
        for (final ev in events) {
          final seq = ev.roomSequence.toInt();
          if (seq > highestSeenSeq) highestSeenSeq = seq;
          if (beforeRoomSequence > 0 && seq >= beforeRoomSequence) {
            continue;
          }
          final record = _decodeGroupEvent(roomId, ev);
          if (record != null) {
            parsed.add(record);
          }
        }
        final nextSeq = page.nextRoomSequence.toInt();
        if (nextSeq > cursor) {
          cursor = nextSeq;
          if (cursor > highestSeenSeq) highestSeenSeq = cursor;
        } else if (events.isNotEmpty) {
          final lastSeq = events.last.roomSequence.toInt();
          if (lastSeq > cursor) cursor = lastSeq;
        }
        if (!page.hasMore ||
            events.isEmpty ||
            (beforeRoomSequence > 0 && cursor >= beforeRoomSequence - 1)) {
          break;
        }
      }
    } catch (_) {
      if (parsed.isEmpty) {
        return fallback();
      }
    }

    // Keep at most the newest `clampedPageSize` records for this page.
    final window = parsed.length > clampedPageSize
        ? parsed.sublist(parsed.length - clampedPageSize)
        : parsed;

    if (window.isNotEmpty) {
      localStore.upsertMessages(window);
      localStore.updateRoomAppliedSequence(
        roomId,
        highestSeenSeq > window.last.sequence
            ? highestSeenSeq
            : window.last.sequence,
      );
    }

    if (beforeRoomSequence == 0 && !_subscribedRooms.contains(roomId.rawValue)) {
      _subscribedRooms.add(roomId.rawValue);
      unawaited(_subscribeRoom(roomId, afterSequence: highestSeenSeq));
    }

    final oldestSeq = window.isEmpty ? 0 : window.first.sequence;
    final newestSeq = window.isEmpty ? 0 : window.last.sequence;
    return LiveRoomTailResult(
      messages: window,
      hasOlder: oldestSeq > 1 && startAfter > 0,
      oldestSequence: oldestSeq,
      newestSequence: newestSeq,
    );
  }

  Future<void> _subscribeRoom(
    RoomId roomId, {
    required int afterSequence,
  }) async {
    try {
      final reply = await _realtime.sendRequest(
        FrameCommand.groupEventSubscribe,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          groupEventSubscribe: proto.GroupEventSubscribe(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            afterRoomSequence: Int64(afterSequence),
          ),
        ),
      );
      if (reply.whichBody() == proto.Envelope_Body.groupEventSubscribed) {
        final high = reply.groupEventSubscribed.highWatermark.toInt();
        if (high > afterSequence) {
          unawaited(_pullRoomEventsAfter(roomId, afterSequence: afterSequence));
        }
      } else {
        _subscribedRooms.remove(roomId.rawValue);
      }
    } catch (_) {
      _subscribedRooms.remove(roomId.rawValue);
    }
  }

  /// Incrementally pulls room events after [afterSequence] via `GroupEventPull`
  /// and delivers every decoded message to the UI in sequence order.
  Future<void> _pullRoomEventsAfter(
    RoomId roomId, {
    int? afterSequence,
  }) async {
    if (_pullingRooms.contains(roomId.rawValue)) return;
    if (_realtime.connectionState != ImConnectionState.connected) return;
    _pullingRooms.add(roomId.rawValue);
    try {
      final room = localStore.getRoom(roomId);
      var cursor = afterSequence ?? room?.appliedGroupSequence ?? 0;
      for (var round = 0; round < 10; round++) {
        final reply = await _realtime.sendRequest(
          FrameCommand.groupEventPull,
          (reqId, version) => proto.Envelope(
            requestId: Int64(reqId),
            protocolVersion: version,
            groupEventPull: proto.GroupEventPull(
              roomId: UuidBytesCodec.encode(roomId.rawValue),
              afterRoomSequence: Int64(cursor),
              pageSize: 50,
            ),
          ),
        );
        if (reply.whichBody() != proto.Envelope_Body.groupEventPage) {
          break;
        }
        final page = reply.groupEventPage;
        final events = List<proto.GroupEvent>.of(page.events)
          ..sort((a, b) => a.roomSequence.compareTo(b.roomSequence));
        _deliverLiveEvents(roomId, events);
        final nextSeq = page.nextRoomSequence.toInt();
        if (nextSeq > cursor) {
          cursor = nextSeq;
          localStore.updateRoomAppliedSequence(roomId, cursor);
        } else if (events.isNotEmpty) {
          final maxSeq = events.last.roomSequence.toInt();
          if (maxSeq > cursor) {
            cursor = maxSeq;
            localStore.updateRoomAppliedSequence(roomId, cursor);
          }
        }
        if (!page.hasMore || events.isEmpty) {
          break;
        }
      }
    } catch (_) {
      // Transient pull errors will recover on next SyncAvailable or reconnect.
    } finally {
      _pullingRooms.remove(roomId.rawValue);
    }
  }

  int _deliverLiveEvents(RoomId roomId, List<proto.GroupEvent> events) {
    var maxSeq = 0;
    final seenSeqs = <int>{};
    final decodedRecords = <StoredMessageRecord>[];
    for (final ev in events) {
      final seq = ev.roomSequence.toInt();
      if (seq > maxSeq) maxSeq = seq;
      if (!seenSeqs.add(seq)) continue;
      final mutated = _applyMutationEventIfAny(roomId, ev);
      if (mutated != null) {
        final slotId = localStore.slotForRoomId(roomId);
        if (slotId != null) {
          _emit(LiveMessageUpdatedEvent(slotId: slotId, message: mutated));
        }
        continue;
      }
      final record = _decodeGroupEvent(roomId, ev);
      if (record != null) {
        decodedRecords.add(record);
      }
    }
    if (decodedRecords.isEmpty) {
      if (maxSeq > 0) {
        localStore.updateRoomAppliedSequence(roomId, maxSeq);
      }
      return maxSeq;
    }

    localStore.upsertMessages(decodedRecords);
    final last = decodedRecords.last;
    final existing = localStore.getRoom(roomId);
    final slotId = localStore.upsertRoom(
      roomId: roomId,
      kind: existing?.kind ?? RoomKind.direct,
      title: existing?.title ?? _resolveRoomTitle(roomId, RoomKind.direct),
      lastSequence: maxSeq > (existing?.lastSequence ?? 0)
          ? maxSeq
          : (existing?.lastSequence ?? maxSeq),
      appliedGroupSequence: maxSeq > (existing?.appliedGroupSequence ?? 0)
          ? maxSeq
          : (existing?.appliedGroupSequence ?? maxSeq),
      lastPreview: last.textBody,
      updatedAtMs: last.createdAtMs,
    );
    if (existing == null) {
      _emit(LiveRoomsUpdatedEvent(localStore.listRooms()));
    }
    for (final record in decodedRecords) {
      _emit(LiveMessageReceivedEvent(slotId: slotId, message: record));
    }
    return maxSeq;
  }

  /// Sends a real text/media/reply message via `MessageSendOperation` with SHA-256 fingerprints.
  Future<StoredMessageRecord> sendMessage({
    required RoomId roomId,
    String text = '',
    List<MediaId> mediaIds = const <MediaId>[],
    List<UserId> mentionUserIds = const <UserId>[],
    bool mentionEveryone = false,
    MessageId? replyToMessageId,
    String? mediaJson,
    MessageKind kind = MessageKind.text,
    String? clientMessageId,
  }) async {
    final sender = _currentUserId;
    if (sender == null) {
      throw StateError('Not signed in');
    }
    final clientId = clientMessageId ?? UuidBytesCodec.generateV4();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final deadlineMs = nowMs + const Duration(hours: 12).inMilliseconds;

    localStore.enqueueOutbox(
      PendingOutboxOperation(
        clientMessageId: clientId,
        roomId: roomId,
        textBody: text,
        mediaIds: [for (final m in mediaIds) m.rawValue],
        replyToMessageId: replyToMessageId,
        createdAtMs: nowMs,
      ),
    );

    final domainDigest = SendMessageFingerprints.computeDomainDigest(
      roomId: roomId,
      senderUserId: sender,
      clientMessageId: clientId,
      text: text,
      mediaIds: mediaIds,
      mentionUserIds: mentionUserIds,
      mentionEveryone: mentionEveryone,
      replyToMessageId: replyToMessageId,
    );
    final opDigest = SendMessageFingerprints.computeOperationDigest(
      roomId: roomId,
      senderUserId: sender,
      clientMessageId: clientId,
      domainDigest: domainDigest,
      firstSubmissionDeadlineMs: deadlineMs,
    );

    final op = proto.MessageSendOperation(
      roomId: UuidBytesCodec.encode(roomId.rawValue),
      senderUserId: UuidBytesCodec.encode(sender.rawValue),
      clientMessageId: UuidBytesCodec.encode(clientId),
      text: text,
      mediaIds: [for (final m in mediaIds) UuidBytesCodec.encode(m.rawValue)],
      mentions: [
        for (final uid in mentionUserIds)
          proto.MessageSendMention(userId: UuidBytesCodec.encode(uid.rawValue)),
        if (mentionEveryone) proto.MessageSendMention(everyone: true),
      ],
      firstSubmissionDeadlineMs: Int64(deadlineMs),
      domainFingerprintVersion: SendMessageFingerprints.domainVersion,
      domainFingerprint: domainDigest,
      fingerprintVersion: SendMessageFingerprints.operationVersion,
      fingerprint: opDigest,
    );
    if (replyToMessageId != null) {
      op.replyToMessageId = UuidBytesCodec.encode(replyToMessageId.rawValue);
    }

    final reply = await _realtime.sendRequest(
      FrameCommand.messageSendOperation,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        messageSendOperation: op,
      ),
    );

    if (reply.whichBody() != proto.Envelope_Body.messageSendOperationResult) {
      throw StateError('Unexpected send reply: ${reply.whichBody()}');
    }
    final result = reply.messageSendOperationResult;
    if (result.whichResult() !=
        proto.MessageSendOperationResult_Result.receipt) {
      throw StateError('Message send deferred or conflicted: ${result.whichResult()}');
    }
    final receipt = result.receipt;
    if (receipt.whichOutcome() !=
        proto.MessageSendOperationReceipt_Outcome.accepted) {
      throw StateError('Message rejected: ${receipt.rejected.reason}');
    }
    final accepted = receipt.accepted;
    final record = StoredMessageRecord(
      messageId: MessageId(UuidBytesCodec.decode(accepted.messageId)),
      roomId: roomId,
      clientMessageId: clientId,
      sequence: accepted.roomSequence.toInt(),
      senderUserId: sender,
      kind: kind,
      textBody: text.isNotEmpty
          ? text
          : (kind == MessageKind.image
                ? '[图片]'
                : (kind == MessageKind.video ? '[视频]' : '[文件]')),
      mediaJson: mediaJson,
      replyToMessageId: replyToMessageId,
      isMine: true,
      createdAtMs: receipt.resolvedAtMs.toInt() > 0
          ? receipt.resolvedAtMs.toInt()
          : nowMs,
    );
    localStore.upsertMessages([record]);
    localStore.updateRoomAppliedSequence(roomId, record.sequence);
    return record;
  }

  /// Sends a real text message via `MessageSendOperation`.
  Future<StoredMessageRecord> sendTextMessage({
    required RoomId roomId,
    required String text,
    MessageId? replyToMessageId,
    List<UserId> mentionUserIds = const <UserId>[],
    String? clientMessageId,
  }) => sendMessage(
    roomId: roomId,
    text: text,
    replyToMessageId: replyToMessageId,
    mentionUserIds: mentionUserIds,
    clientMessageId: clientMessageId,
  );

  /// Records the local user's read watermark on `IMServer` (`RecordReadReceipt`).
  Future<void> recordReadReceipt({
    required RoomId roomId,
    required int readThroughRoomSequence,
  }) async {
    if (readThroughRoomSequence <= 0 ||
        _realtime.connectionState != ImConnectionState.connected) {
      return;
    }
    try {
      await _realtime.sendRequest(
        FrameCommand.recordReadReceipt,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          recordReadReceipt: proto.RecordReadReceipt(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            operationId: UuidBytesCodec.encode(UuidBytesCodec.generateV4()),
            readThroughRoomSequence: Int64(readThroughRoomSequence),
          ),
        ),
      );
    } catch (_) {
      // Best-effort read receipt reporting.
    }
  }

  /// Fetches a page of members for a group/direct room via TCP `ListRoomMembers`.
  Future<List<LiveRoomMemberInfo>> listRoomMembers(
    RoomId roomId, {
    String cursor = '',
    int pageSize = 50,
  }) async {
    if (_realtime.connectionState != ImConnectionState.connected) {
      return const <LiveRoomMemberInfo>[];
    }
    final reply = await _realtime.sendRequest(
      FrameCommand.listRoomMembers,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        listRoomMembers: proto.ListRoomMembers(
          roomId: UuidBytesCodec.encode(roomId.rawValue),
          cursor: cursor,
          pageSize: pageSize,
        ),
      ),
    );
    if (reply.whichBody() != proto.Envelope_Body.roomMembersPage) {
      return const <LiveRoomMemberInfo>[];
    }
    final page = reply.roomMembersPage;
    return [
      for (final m in page.members)
        if (m.userId.length == 16)
          LiveRoomMemberInfo(
            userId: UserId(UuidBytesCodec.decode(m.userId)),
            role: m.role.name.replaceFirst('ROOM_MEMBERSHIP_ROLE_', '').toLowerCase(),
          ),
    ];
  }

  /// Queries group members who have read [messageId] in [roomId] via TCP
  /// `ListReadReceiptReaders` (FrameCommand 78).
  Future<List<UserId>> listReadReceiptReaders({
    required RoomId roomId,
    required MessageId messageId,
    int pageSize = 50,
  }) async {
    if (_realtime.connectionState != ImConnectionState.connected) {
      return const <UserId>[];
    }
    final reply = await _realtime.sendRequest(
      FrameCommand.listReadReceiptReaders,
      (reqId, version) => proto.Envelope(
        requestId: Int64(reqId),
        protocolVersion: version,
        listReadReceiptReaders: proto.ListReadReceiptReaders(
          roomId: UuidBytesCodec.encode(roomId.rawValue),
          messageId: UuidBytesCodec.encode(messageId.rawValue),
          pageSize: pageSize.clamp(1, 100),
        ),
      ),
    );
    if (reply.whichBody() != proto.Envelope_Body.readReceiptReadersPage) {
      return const <UserId>[];
    }
    final out = <UserId>[];
    for (final reader in reply.readReceiptReadersPage.readers) {
      if (reader.userId.length == 16) {
        out.add(UserId(UuidBytesCodec.decode(reader.userId)));
      }
    }
    return out;
  }

  /// Syncs conversation pin/mute state to `IMServer` via TCP `SetConversationState`.
  Future<void> setConversationState(
    RoomId roomId, {
    required bool isPinned,
    required bool isMuted,
    int expectedRevision = 0,
  }) async {
    if (_realtime.connectionState != ImConnectionState.connected) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final muteUntilMs = isMuted
        ? nowMs + const Duration(days: 3650).inMilliseconds
        : 0;
    final deadlineMs = nowMs + const Duration(hours: 12).inMilliseconds;
    try {
      await _realtime.sendRequest(
        FrameCommand.setConversationState,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          setConversationState: proto.SetConversationState(
            operationId: UuidBytesCodec.encode(UuidBytesCodec.generateV4()),
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            isPinned: isPinned,
            isArchived: false,
            muteUntilMs: Int64(muteUntilMs),
            expectedRevision: Int64(expectedRevision),
            firstSubmissionDeadlineMs: Int64(deadlineMs),
          ),
        ),
      );
    } catch (_) {
      // Best-effort sync; local SQLite state remains updated.
    }
  }

  /// Subscribes to online presence for a direct room via TCP `SubscribePresence`.
  Future<void> subscribePresence(RoomId roomId) async {
    if (_realtime.connectionState != ImConnectionState.connected) return;
    try {
      final reply = await _realtime.sendRequest(
        FrameCommand.subscribePresence,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          subscribePresence: proto.SubscribePresence(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
          ),
        ),
      );
      if (reply.whichBody() == proto.Envelope_Body.presenceSubscribed) {
        final ps = reply.presenceSubscribed;
        if (ps.targetUserId.length == 16) {
          _emit(
            LivePresenceEvent(
              roomId: roomId,
              targetUserId: UserId(UuidBytesCodec.decode(ps.targetUserId)),
              isOnline: ps.isOnline,
              expiresAtMs: ps.expiresAtMs.toInt(),
            ),
          );
        }
      }
    } catch (_) {
      // Best-effort presence subscription.
    }
  }

  /// Unsubscribes from online presence for [roomId] via TCP `UnsubscribePresence`.
  Future<void> unsubscribePresence(RoomId roomId) async {
    if (_realtime.connectionState != ImConnectionState.connected) return;
    try {
      await _realtime.sendRequest(
        FrameCommand.unsubscribePresence,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          unsubscribePresence: proto.UnsubscribePresence(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
          ),
        ),
      );
    } catch (_) {
      // Best-effort unsubscribe.
    }
  }

  /// Subscribes to typing notifications for [roomId] via TCP `SubscribeTyping`.
  Future<void> subscribeTyping(RoomId roomId) async {
    if (_realtime.connectionState != ImConnectionState.connected) return;
    try {
      await _realtime.sendRequest(
        FrameCommand.subscribeTyping,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          subscribeTyping: proto.SubscribeTyping(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
          ),
        ),
      );
    } catch (_) {
      // Best-effort typing subscription.
    }
  }

  /// Unsubscribes from typing notifications for [roomId] via TCP `UnsubscribeTyping`.
  Future<void> unsubscribeTyping(RoomId roomId) async {
    if (_realtime.connectionState != ImConnectionState.connected) return;
    try {
      await _realtime.sendRequest(
        FrameCommand.unsubscribeTyping,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          unsubscribeTyping: proto.UnsubscribeTyping(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
          ),
        ),
      );
    } catch (_) {
      // Best-effort unsubscribe.
    }
  }

  /// Reports local typing state for [roomId] via TCP `SetTypingState`.
  Future<void> setTypingState(RoomId roomId, bool isTyping) async {
    if (_realtime.connectionState != ImConnectionState.connected) return;
    try {
      await _realtime.sendRequest(
        FrameCommand.setTypingState,
        (reqId, version) => proto.Envelope(
          requestId: Int64(reqId),
          protocolVersion: version,
          setTypingState: proto.SetTypingState(
            roomId: UuidBytesCodec.encode(roomId.rawValue),
            isTyping: isTyping,
          ),
        ),
      );
    } catch (_) {
      // Best-effort typing report.
    }
  }

  void _onServerPush(proto.Envelope envelope) {
    switch (envelope.whichBody()) {
      case proto.Envelope_Body.presenceChanged:
        final pc = envelope.presenceChanged;
        if (pc.roomId.length == 16 && pc.targetUserId.length == 16) {
          _emit(
            LivePresenceEvent(
              roomId: RoomId(UuidBytesCodec.decode(pc.roomId)),
              targetUserId: UserId(UuidBytesCodec.decode(pc.targetUserId)),
              isOnline: pc.isOnline,
              expiresAtMs: pc.expiresAtMs.toInt(),
            ),
          );
        }
      case proto.Envelope_Body.typingStateChanged:
        final tc = envelope.typingStateChanged;
        if (tc.roomId.length == 16 && tc.userId.length == 16) {
          _emit(
            LiveTypingEvent(
              roomId: RoomId(UuidBytesCodec.decode(tc.roomId)),
              userId: UserId(UuidBytesCodec.decode(tc.userId)),
              isTyping: tc.isTyping,
              expiresAtMs: tc.expiresAtMs.toInt(),
            ),
          );
        }
      case proto.Envelope_Body.syncAvailable:
        unawaited(_handleSyncAvailablePush());
      case proto.Envelope_Body.accountRoomResyncRequired:
        unawaited(_runFullSyncCycle());
      case proto.Envelope_Body.groupEventAvailable:
        final avail = envelope.groupEventAvailable;
        if (avail.roomId.length != 16) return;
        final roomId = RoomId(UuidBytesCodec.decode(avail.roomId));
        final inlineEvents = <proto.GroupEvent>[
          if (avail.liveEvents.isNotEmpty)
            ...avail.liveEvents
          else if (avail.hasSingleEvent())
            avail.singleEvent,
        ]..sort((a, b) => a.roomSequence.compareTo(b.roomSequence));

        final existingApplied =
            localStore.getRoom(roomId)?.appliedGroupSequence ?? 0;
        var deliveredMax = existingApplied;
        if (inlineEvents.isNotEmpty) {
          final firstSeq = inlineEvents.first.roomSequence.toInt();
          // If inline events are contiguous (or room had no applied cursor yet),
          // deliver immediately for sub-10ms latency.
          if (existingApplied == 0 || firstSeq <= existingApplied + 1) {
            final maxInline = _deliverLiveEvents(roomId, inlineEvents);
            if (maxInline > deliveredMax) deliveredMax = maxInline;
          }
        }
        final highWatermark = avail.highWatermark.toInt();
        if (inlineEvents.isEmpty || highWatermark > deliveredMax) {
          unawaited(
            _pullRoomEventsAfter(roomId, afterSequence: deliveredMax),
          );
        }
      default:
        break;
    }
  }

  Future<void> _handleSyncAvailablePush() async {
    if (!_running || _realtime.connectionState != ImConnectionState.connected) {
      return;
    }
    try {
      await _syncPersonalStream();
      if (!_running ||
          _realtime.connectionState != ImConnectionState.connected) {
        return;
      }
      // If any room_head referenced a room not yet in localStore, refresh directory first.
      final hasUnknownRoom = _pendingRoomHeads.keys.any(
        (id) => localStore.getRoom(RoomId(id)) == null,
      );
      if (hasUnknownRoom) {
        await _syncRoomDirectoryAndLatest();
        final rooms = localStore.listRooms();
        _emit(LiveRoomsUpdatedEvent(rooms));
        await _subscribeAllRooms(rooms);
      }
      await _drainPendingRoomHeads();
    } catch (_) {
      if (_running && _realtime.connectionState == ImConnectionState.connected) {
        unawaited(_runFullSyncCycle().catchError((_) {}));
      }
    }
  }

  StoredMessageRecord? _applyMutationEventIfAny(
    RoomId roomId,
    proto.GroupEvent ev,
  ) {
    if (!ev.hasPayload()) return null;
    final payload = ev.payload;
    switch (payload.whichKind()) {
      case proto.RoomEventPayload_Kind.messageEdited:
        final edited = payload.messageEdited;
        if (edited.messageId.length != 16) return null;
        final msgId = MessageId(UuidBytesCodec.decode(edited.messageId));
        return localStore.updateMessageText(
          messageId: msgId,
          newText: edited.text,
          editedAtMs: edited.serverCreatedAtMs.toInt() > 0
              ? edited.serverCreatedAtMs.toInt()
              : DateTime.now().millisecondsSinceEpoch,
        );
      case proto.RoomEventPayload_Kind.messageTombstone:
        final tomb = payload.messageTombstone;
        if (tomb.messageId.length != 16) return null;
        final msgId = MessageId(UuidBytesCodec.decode(tomb.messageId));
        return localStore.markMessageWithdrawn(
          messageId: msgId,
          withdrawnAtMs: tomb.serverCreatedAtMs.toInt() > 0
              ? tomb.serverCreatedAtMs.toInt()
              : DateTime.now().millisecondsSinceEpoch,
        );
      case proto.RoomEventPayload_Kind.announcementChanged:
        _emit(
          LiveRoomAnnouncementEvent(
            roomId: roomId,
            body: payload.announcementChanged.body,
          ),
        );
        return null;
      case proto.RoomEventPayload_Kind.pinnedMessageChanged:
        final pinned = payload.pinnedMessageChanged;
        if (pinned.messageId.length == 16) {
          _emit(
            LiveRoomPinnedMessageEvent(
              roomId: roomId,
              messageId: MessageId(UuidBytesCodec.decode(pinned.messageId)),
              isPinned: pinned.isPinned,
            ),
          );
        }
        return null;
      default:
        return null;
    }
  }

  StoredMessageRecord? _decodeGroupEvent(RoomId roomId, proto.GroupEvent ev) {
    if (!ev.hasPayload()) return null;
    final payload = ev.payload;
    if (payload.whichKind() != proto.RoomEventPayload_Kind.messageAccepted) {
      return null;
    }
    final msg = payload.messageAccepted;
    if (msg.messageId.length != 16 || msg.senderUserId.length != 16) {
      return null;
    }
    final sender = UserId(UuidBytesCodec.decode(msg.senderUserId));
    var text = msg.text;
    var kind = MessageKind.text;
    final attachments = <StoredMediaAttachment>[];

    if (msg.mediaPresentations.isNotEmpty) {
      for (final mp in msg.mediaPresentations) {
        if (mp.mediaId.length != 16) continue;
        final desc = mp.hasResourceDescriptor() ? mp.resourceDescriptor : null;
        final itemKind = switch (mp.kind) {
          wire.MediaKind.MEDIA_KIND_IMAGE ||
          wire.MediaKind.MEDIA_KIND_ANIMATED_IMAGE => MessageKind.image,
          wire.MediaKind.MEDIA_KIND_VIDEO => MessageKind.video,
          wire.MediaKind.MEDIA_KIND_AUDIO => MessageKind.voice,
          _ => MessageKind.file,
        };
        attachments.add(
          StoredMediaAttachment(
            mediaId: MediaId(UuidBytesCodec.decode(mp.mediaId)),
            kind: itemKind,
            contentType: mp.contentType.isNotEmpty
                ? mp.contentType
                : (desc?.contentType ?? 'application/octet-stream'),
            byteCount: mp.byteCount.toInt() > 0
                ? mp.byteCount.toInt()
                : (desc?.byteCount.toInt() ?? 0),
            displayName: desc?.displayName ?? '',
            pixelWidth: desc != null && desc.hasPixelWidth()
                ? desc.pixelWidth
                : null,
            pixelHeight: desc != null && desc.hasPixelHeight()
                ? desc.pixelHeight
                : null,
            durationMs: desc != null && desc.hasDurationMs()
                ? desc.durationMs.toInt()
                : null,
            thumbHashBase64: desc != null && desc.hasThumbHash() && desc.thumbHash.isNotEmpty
                ? base64Encode(desc.thumbHash)
                : null,
          ),
        );
      }
    } else if (msg.mediaIds.isNotEmpty) {
      for (final raw in msg.mediaIds) {
        if (raw.length != 16) continue;
        attachments.add(
          StoredMediaAttachment(
            mediaId: MediaId(UuidBytesCodec.decode(raw)),
            kind: MessageKind.image,
            contentType: 'image/jpeg',
            byteCount: 0,
          ),
        );
      }
    }

    if (msg.isWithdrawn) {
      text = '[消息已撤回]';
    } else if (msg.hasCallRecord()) {
      kind = MessageKind.callRecord;
      text = msg.callRecord.finalKind == wire.CallKind.CALL_KIND_VIDEO
          ? '[视频通话]'
          : '[语音通话]';
    } else if (attachments.isNotEmpty) {
      kind = attachments.first.kind;
      if (text.isEmpty) {
        text = switch (kind) {
          MessageKind.image => '[图片]',
          MessageKind.video => '[视频]',
          MessageKind.voice => '[语音]',
          _ => '[文件]',
        };
      }
    }

    return StoredMessageRecord(
      messageId: MessageId(UuidBytesCodec.decode(msg.messageId)),
      roomId: roomId,
      sequence: ev.roomSequence.toInt(),
      senderUserId: sender,
      kind: kind,
      textBody: text,
      mediaJson: attachments.isEmpty
          ? null
          : StoredMediaAttachment.encodeList(attachments),
      replyToMessageId: msg.hasReplyToMessageId() && msg.replyToMessageId.length == 16
          ? MessageId(UuidBytesCodec.decode(msg.replyToMessageId))
          : null,
      isMine: _currentUserId != null && sender == _currentUserId,
      isWithdrawn: msg.isWithdrawn,
      createdAtMs: msg.serverCreatedAtMs.toInt() > 0
          ? msg.serverCreatedAtMs.toInt()
          : DateTime.now().millisecondsSinceEpoch,
    );
  }

  String _resolveRoomTitle(RoomId roomId, RoomKind kind) {
    return _directPeerNames[roomId.rawValue] ??
        _groupTitles[roomId.rawValue] ??
        (kind == RoomKind.group
            ? '群聊 ${roomId.rawValue.substring(0, 6)}'
            : '联系人 ${roomId.rawValue.substring(0, 6)}');
  }

  void _emit(LiveSyncEvent event) {
    if (!_events.isClosed) {
      _events.add(event);
    }
  }

  Future<void> dispose() async {
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _pushSub?.cancel();
    await _connSub?.cancel();
    await _realtime.disconnect();
    await _events.close();
  }
}
