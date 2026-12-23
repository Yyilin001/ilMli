import 'dart:convert';

import 'package:im_core/im_core.dart';
import 'package:im_message_search/im_message_search.dart';
import 'package:sqlite3/sqlite3.dart';

import 'background_transfer_coordinator.dart';
import 'group_avatar_service.dart';
import 'profile_models.dart';
import 'room_recovery_service.dart';

final class StoredRoomRecord {
  const StoredRoomRecord({
    required this.slotId,
    required this.roomId,
    required this.kind,
    required this.title,
    this.remark = '',
    this.pinned = false,
    this.muted = false,
    this.unreadCount = 0,
    this.lastSequence = 0,
    this.appliedGroupSequence = 0,
    this.lastPreview = '',
    this.peerUserId,
    required this.updatedAtMs,
  });

  final int slotId;
  final RoomId roomId;
  final RoomKind kind;
  final String title;
  final String remark;
  final bool pinned;
  final bool muted;
  final int unreadCount;
  final int lastSequence;
  final int appliedGroupSequence;
  final String lastPreview;
  final UserId? peerUserId;
  final int updatedAtMs;
}

final class StoredMessageRecord {
  const StoredMessageRecord({
    required this.messageId,
    required this.roomId,
    this.clientMessageId,
    required this.sequence,
    required this.senderUserId,
    required this.kind,
    required this.textBody,
    this.mediaJson,
    this.replyToMessageId,
    required this.isMine,
    this.isWithdrawn = false,
    required this.createdAtMs,
    this.editedAtMs,
  });

  final MessageId messageId;
  final RoomId roomId;
  final String? clientMessageId;
  final int sequence;
  final UserId senderUserId;
  final MessageKind kind;
  final String textBody;
  final String? mediaJson;
  final MessageId? replyToMessageId;
  final bool isMine;
  final bool isWithdrawn;
  final int createdAtMs;
  final int? editedAtMs;
}

enum OutboxStatus {
  queued,
  sending,
  failed,
}

final class PendingOutboxOperation {
  const PendingOutboxOperation({
    required this.clientMessageId,
    required this.roomId,
    required this.textBody,
    this.mediaIds = const <String>[],
    this.replyToMessageId,
    this.attemptCount = 0,
    this.status = OutboxStatus.queued,
    required this.createdAtMs,
    this.lastError,
  });

  final String clientMessageId;
  final RoomId roomId;
  final String textBody;
  final List<String> mediaIds;
  final MessageId? replyToMessageId;
  final int attemptCount;
  final OutboxStatus status;
  final int createdAtMs;
  final String? lastError;
}

final class StoredRelationshipRecord {
  const StoredRelationshipRecord({
    required this.targetUserId,
    required this.state,
    this.requestedByUserId,
    required this.updatedAtMs,
  });

  final UserId targetUserId;
  final String state; // 'none' | 'pending' | 'accepted'
  final UserId? requestedByUserId;
  final int updatedAtMs;
}

final class StoredFavoriteRecord {
  const StoredFavoriteRecord({
    required this.favoriteId,
    required this.sourceRoomId,
    required this.sourceMessageId,
    required this.previewText,
    required this.createdAtMs,
  });

  final String favoriteId;
  final RoomId sourceRoomId;
  final MessageId sourceMessageId;
  final String previewText;
  final int createdAtMs;
}

/// Scheme-A hand-written SQLite WAL DAO with account isolation, bidirectional
/// `int slotId <-> RoomId` mapping for `ChatEngine`, durable outbox, sync watermarks,
/// and integrated `MessageSearchIndex`.
final class SqliteImLocalStore {
  SqliteImLocalStore._(this._db, this.accountScopeId, this._searchIndex);

  factory SqliteImLocalStore.open({
    required String databasePath,
    required String searchIndexPath,
    required String accountScopeId,
  }) {
    if (accountScopeId.trim().isEmpty) {
      throw ArgumentError.value(accountScopeId, 'accountScopeId', 'Required');
    }
    final db = databasePath == ':memory:'
        ? sqlite3.openInMemory()
        : sqlite3.open(databasePath);

    if (databasePath != ':memory:') {
      db.execute('PRAGMA journal_mode = WAL;');
      db.execute('PRAGMA synchronous = NORMAL;');
    }
    db.execute('PRAGMA foreign_keys = ON;');

    db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS rooms (
        slot_id INTEGER PRIMARY KEY AUTOINCREMENT,
        room_id TEXT NOT NULL UNIQUE,
        kind INTEGER NOT NULL,
        title TEXT NOT NULL,
        remark TEXT NOT NULL DEFAULT '',
        pinned INTEGER NOT NULL DEFAULT 0,
        muted INTEGER NOT NULL DEFAULT 0,
        unread_count INTEGER NOT NULL DEFAULT 0,
        last_sequence INTEGER NOT NULL DEFAULT 0,
        applied_group_sequence INTEGER NOT NULL DEFAULT 0,
        last_preview TEXT NOT NULL DEFAULT '',
        peer_user_id TEXT,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_rooms_sort
        ON rooms (pinned DESC, last_sequence DESC, slot_id ASC);

      CREATE TABLE IF NOT EXISTS messages (
        message_id TEXT PRIMARY KEY,
        room_id TEXT NOT NULL,
        client_message_id TEXT,
        sequence INTEGER NOT NULL,
        sender_user_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        text_body TEXT NOT NULL,
        media_json TEXT,
        reply_to_message_id TEXT,
        is_mine INTEGER NOT NULL,
        is_withdrawn INTEGER NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL,
        edited_at_ms INTEGER
      );

      CREATE INDEX IF NOT EXISTS idx_messages_room_seq
        ON messages (room_id, sequence DESC, created_at_ms DESC);

      CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_client_id
        ON messages (room_id, client_message_id)
        WHERE client_message_id IS NOT NULL;

      CREATE TABLE IF NOT EXISTS pending_outbox (
        client_message_id TEXT PRIMARY KEY,
        room_id TEXT NOT NULL,
        text_body TEXT NOT NULL,
        media_ids_json TEXT NOT NULL,
        reply_to_message_id TEXT,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL,
        last_error TEXT
      );

      CREATE TABLE IF NOT EXISTS profile_basics (
        user_id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        handle TEXT,
        avatar_media_id TEXT,
        profile_revision INTEGER NOT NULL DEFAULT 0,
        visibility_revision INTEGER NOT NULL DEFAULT 0,
        remark_name TEXT,
        remark_revision INTEGER NOT NULL DEFAULT 0,
        observed_at_ms INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS profile_context_displays (
        context_key TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        context_kind TEXT NOT NULL,
        room_id TEXT,
        display_name TEXT NOT NULL,
        handle TEXT,
        avatar_media_id TEXT,
        profile_revision INTEGER NOT NULL DEFAULT 0,
        visibility_revision INTEGER NOT NULL DEFAULT 0,
        context_revision INTEGER NOT NULL DEFAULT 0,
        remark_name TEXT,
        remark_revision INTEGER NOT NULL DEFAULT 0,
        group_nickname TEXT,
        group_nickname_revision INTEGER NOT NULL DEFAULT 0,
        observed_at_ms INTEGER NOT NULL DEFAULT 0
      );

      CREATE INDEX IF NOT EXISTS idx_profile_context_user
        ON profile_context_displays (user_id);

      CREATE TABLE IF NOT EXISTS group_avatar_displays (
        room_id TEXT PRIMARY KEY,
        avatar_media_id TEXT,
        revision INTEGER NOT NULL DEFAULT 0,
        observed_at_ms INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS push_intents (
        provider TEXT PRIMARY KEY,
        environment TEXT NOT NULL,
        desired_state TEXT NOT NULL,
        token_sha256 TEXT,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS operation_work (
        operation_id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL,
        next_retry_at_ms INTEGER NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL,
        last_error TEXT
      );

      CREATE INDEX IF NOT EXISTS idx_operation_work_due
        ON operation_work (status, next_retry_at_ms ASC);

      CREATE TABLE IF NOT EXISTS room_event_gaps (
        gap_id INTEGER PRIMARY KEY AUTOINCREMENT,
        room_id TEXT NOT NULL,
        start_seq INTEGER NOT NULL,
        end_seq INTEGER NOT NULL,
        created_at_ms INTEGER NOT NULL,
        UNIQUE (room_id, start_seq, end_seq)
      );

      CREATE TABLE IF NOT EXISTS background_transfers (
        transfer_id TEXT PRIMARY KEY,
        direction TEXT NOT NULL,
        media_id TEXT NOT NULL,
        room_id TEXT,
        message_id TEXT,
        local_path TEXT NOT NULL,
        content_type TEXT NOT NULL,
        total_bytes INTEGER NOT NULL DEFAULT 0,
        completed_bytes INTEGER NOT NULL DEFAULT 0,
        state TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS social_relationships (
        target_user_id TEXT PRIMARY KEY,
        state TEXT NOT NULL,
        requested_by_user_id TEXT,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS user_blocks (
        target_user_id TEXT PRIMARY KEY,
        is_blocked INTEGER NOT NULL DEFAULT 0,
        updated_at_ms INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS favorites (
        favorite_id TEXT PRIMARY KEY,
        source_room_id TEXT NOT NULL,
        source_message_id TEXT NOT NULL,
        preview_text TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL
      );
    ''');

    final scopeRows = db.select(
      "SELECT value FROM sync_meta WHERE key = 'account_scope_id';",
    );
    // Safe additive migration for existing SQLite installs without `peer_user_id`.
    try {
      db.execute('ALTER TABLE rooms ADD COLUMN peer_user_id TEXT;');
    } catch (_) {
      // Column already exists.
    }
    if (scopeRows.isEmpty) {
      db.execute(
        "INSERT INTO sync_meta (key, value) VALUES ('account_scope_id', ?);",
        [accountScopeId],
      );
    } else if (scopeRows.first['value'] != accountScopeId) {
      db.dispose();
      throw StateError('Local database belongs to another account scope');
    }

    final searchIndex = MessageSearchIndex.open(
      path: searchIndexPath,
      scopeId: accountScopeId,
    );
    return SqliteImLocalStore._(db, accountScopeId, searchIndex);
  }

  final Database _db;
  final String accountScopeId;
  final MessageSearchIndex _searchIndex;
  bool _closed = false;

  void _ensureOpen() {
    if (_closed) {
      throw StateError('SqliteImLocalStore is closed');
    }
  }

  int getPersonalSyncWatermark() {
    _ensureOpen();
    final rows = _db.select(
      "SELECT value FROM sync_meta WHERE key = 'personal_sync_watermark';",
    );
    if (rows.isEmpty) {
      return 0;
    }
    return int.tryParse(rows.first['value'] as String) ?? 0;
  }

  void setPersonalSyncWatermark(int sequence) {
    _ensureOpen();
    _db.execute(
      "INSERT OR REPLACE INTO sync_meta (key, value) VALUES ('personal_sync_watermark', ?);",
      [sequence.toString()],
    );
  }

  int getPersonalSyncGeneration() {
    _ensureOpen();
    final rows = _db.select(
      "SELECT value FROM sync_meta WHERE key = 'personal_sync_generation';",
    );
    if (rows.isEmpty) {
      return 1;
    }
    return int.tryParse(rows.first['value'] as String) ?? 1;
  }

  void setPersonalSyncGeneration(int generation) {
    _ensureOpen();
    _db.execute(
      "INSERT OR REPLACE INTO sync_meta (key, value) VALUES ('personal_sync_generation', ?);",
      [generation.toString()],
    );
  }

  String getPersonalSyncToken() {
    _ensureOpen();
    final rows = _db.select(
      "SELECT value FROM sync_meta WHERE key = 'personal_sync_token';",
    );
    if (rows.isEmpty) {
      return '';
    }
    return rows.first['value'] as String;
  }

  void setPersonalSyncToken(String token) {
    _ensureOpen();
    _db.execute(
      "INSERT OR REPLACE INTO sync_meta (key, value) VALUES ('personal_sync_token', ?);",
      [token],
    );
  }

  StoredRoomRecord? getRoom(RoomId roomId) {
    _ensureOpen();
    final rows = _db.select(
      '''
      SELECT slot_id, room_id, kind, title, remark, pinned, muted,
             unread_count, last_sequence, applied_group_sequence,
             last_preview, peer_user_id, updated_at_ms
      FROM rooms
      WHERE room_id = ?;
      ''',
      [roomId.rawValue],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final peerRaw = row['peer_user_id'] as String?;
    return StoredRoomRecord(
      slotId: row['slot_id'] as int,
      roomId: RoomId(row['room_id'] as String),
      kind: (row['kind'] as int) == RoomKind.group.wireValue
          ? RoomKind.group
          : RoomKind.direct,
      title: row['title'] as String,
      remark: row['remark'] as String,
      pinned: (row['pinned'] as int) != 0,
      muted: (row['muted'] as int) != 0,
      unreadCount: row['unread_count'] as int,
      lastSequence: row['last_sequence'] as int,
      appliedGroupSequence: row['applied_group_sequence'] as int,
      lastPreview: row['last_preview'] as String,
      peerUserId: peerRaw != null && peerRaw.isNotEmpty ? UserId(peerRaw) : null,
      updatedAtMs: row['updated_at_ms'] as int,
    );
  }

  void updateRoomAppliedSequence(RoomId roomId, int sequence) {
    _ensureOpen();
    _db.execute(
      '''
      UPDATE rooms
      SET applied_group_sequence = MAX(applied_group_sequence, ?),
          last_sequence = MAX(last_sequence, ?)
      WHERE room_id = ?;
      ''',
      [sequence, sequence, roomId.rawValue],
    );
  }

  /// Upserts a room and returns its stable integer `slotId` for `ChatEngine`.
  int upsertRoom({
    required RoomId roomId,
    required RoomKind kind,
    required String title,
    String? remark,
    bool? pinned,
    bool? muted,
    int? unreadCount,
    int? lastSequence,
    int? appliedGroupSequence,
    String? lastPreview,
    UserId? peerUserId,
    required int updatedAtMs,
  }) {
    _ensureOpen();
    final existing = _db.select(
      'SELECT slot_id, title, remark, pinned, muted, unread_count, last_sequence, applied_group_sequence, last_preview, peer_user_id FROM rooms WHERE room_id = ?;',
      [roomId.rawValue],
    );
    if (existing.isEmpty) {
      _db.execute(
        '''
        INSERT INTO rooms (
          room_id, kind, title, remark, pinned, muted, unread_count,
          last_sequence, applied_group_sequence, last_preview, peer_user_id, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          roomId.rawValue,
          kind.wireValue,
          title,
          remark ?? '',
          (pinned ?? false) ? 1 : 0,
          (muted ?? false) ? 1 : 0,
          unreadCount ?? 0,
          lastSequence ?? 0,
          appliedGroupSequence ?? 0,
          lastPreview ?? '',
          peerUserId?.rawValue,
          updatedAtMs,
        ],
      );
      return _db.lastInsertRowId;
    }

    final row = existing.first;
    final slotId = row['slot_id'] as int;
    final prevTitle = row['title'] as String;
    final isIncomingPlaceholder =
        title.startsWith('联系人 ') || title.startsWith('群聊 ');
    final isPrevPlaceholder =
        prevTitle.isEmpty ||
        prevTitle.startsWith('联系人 ') ||
        prevTitle.startsWith('群聊 ');
    final resolvedTitle =
        (isIncomingPlaceholder && !isPrevPlaceholder) ? prevTitle : title;
    final resolvedPeer =
        peerUserId?.rawValue ?? (row['peer_user_id'] as String?);
    _db.execute(
      '''
      UPDATE rooms
      SET kind = ?, title = ?, remark = ?, pinned = ?, muted = ?,
          unread_count = ?, last_sequence = ?, applied_group_sequence = ?,
          last_preview = ?, peer_user_id = ?, updated_at_ms = ?
      WHERE slot_id = ?;
      ''',
      [
        kind.wireValue,
        resolvedTitle,
        remark ?? (row['remark'] as String),
        pinned != null ? (pinned ? 1 : 0) : (row['pinned'] as int),
        muted != null ? (muted ? 1 : 0) : (row['muted'] as int),
        unreadCount ?? (row['unread_count'] as int),
        lastSequence ?? (row['last_sequence'] as int),
        appliedGroupSequence ?? (row['applied_group_sequence'] as int),
        lastPreview ?? (row['last_preview'] as String),
        resolvedPeer,
        updatedAtMs,
        slotId,
      ],
    );
    return slotId;
  }

  RoomId? roomIdForSlot(int slotId) {
    _ensureOpen();
    final rows = _db.select(
      'SELECT room_id FROM rooms WHERE slot_id = ?;',
      [slotId],
    );
    if (rows.isEmpty) {
      return null;
    }
    return RoomId(rows.first['room_id'] as String);
  }

  int? slotForRoomId(RoomId roomId) {
    _ensureOpen();
    final rows = _db.select(
      'SELECT slot_id FROM rooms WHERE room_id = ?;',
      [roomId.rawValue],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['slot_id'] as int;
  }

  List<StoredRoomRecord> listRooms() {
    _ensureOpen();
    final rows = _db.select(
      '''
      SELECT slot_id, room_id, kind, title, remark, pinned, muted,
             unread_count, last_sequence, applied_group_sequence,
             last_preview, peer_user_id, updated_at_ms
      FROM rooms
      ORDER BY pinned DESC, last_sequence DESC, slot_id ASC;
      ''',
    );
    return [
      for (final row in rows)
        StoredRoomRecord(
          slotId: row['slot_id'] as int,
          roomId: RoomId(row['room_id'] as String),
          kind: (row['kind'] as int) == RoomKind.group.wireValue
              ? RoomKind.group
              : RoomKind.direct,
          title: row['title'] as String,
          remark: row['remark'] as String,
          pinned: (row['pinned'] as int) != 0,
          muted: (row['muted'] as int) != 0,
          unreadCount: row['unread_count'] as int,
          lastSequence: row['last_sequence'] as int,
          appliedGroupSequence: row['applied_group_sequence'] as int,
          lastPreview: row['last_preview'] as String,
          peerUserId: (row['peer_user_id'] as String?) != null &&
                  (row['peer_user_id'] as String).isNotEmpty
              ? UserId(row['peer_user_id'] as String)
              : null,
          updatedAtMs: row['updated_at_ms'] as int,
        ),
    ];
  }

  /// Atomically upserts a batch of messages and updates the local FTS5 search index.
  void upsertMessages(List<StoredMessageRecord> messages) {
    _ensureOpen();
    if (messages.isEmpty) {
      return;
    }
    _db.execute('BEGIN IMMEDIATE;');
    try {
      for (final m in messages) {
        _db.execute(
          '''
          INSERT OR REPLACE INTO messages (
            message_id, room_id, client_message_id, sequence, sender_user_id,
            kind, text_body, media_json, reply_to_message_id, is_mine,
            is_withdrawn, created_at_ms, edited_at_ms
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            m.messageId.rawValue,
            m.roomId.rawValue,
            m.clientMessageId,
            m.sequence,
            m.senderUserId.rawValue,
            m.kind.name,
            m.textBody,
            m.mediaJson,
            m.replyToMessageId?.rawValue,
            m.isMine ? 1 : 0,
            m.isWithdrawn ? 1 : 0,
            m.createdAtMs,
            m.editedAtMs,
          ],
        );
        if (m.clientMessageId != null) {
          _db.execute(
            'DELETE FROM pending_outbox WHERE client_message_id = ?;',
            [m.clientMessageId],
          );
        }
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }

    final toUpsert = <SearchDocument>[];
    for (final m in messages) {
      final version = _searchVersionFor(m);
      if (m.isWithdrawn) {
        _searchIndex.deleteDocument(m.messageId.rawValue, version: version);
      } else {
        final doc = _toSearchDocument(m, version: version);
        if (doc != null) {
          toUpsert.add(doc);
        }
      }
    }
    if (toUpsert.isNotEmpty) {
      _searchIndex.upsertBatch(toUpsert);
    }
  }

  static int _searchVersionFor(StoredMessageRecord m) {
    final base = m.createdAtMs > 0 ? m.createdAtMs : m.sequence;
    final edited = m.editedAtMs;
    if (edited != null && edited > base) {
      return edited;
    }
    return base;
  }

  static List<SearchAttachmentMeta> _extractSearchAttachments(
    StoredMessageRecord m,
  ) {
    final raw = m.mediaJson;
    if (raw == null || raw.isEmpty) {
      return const <SearchAttachmentMeta>[];
    }
    try {
      final decoded = jsonDecode(raw);
      final items = decoded is List
          ? decoded
          : (decoded is Map ? <dynamic>[decoded] : const <dynamic>[]);
      final result = <SearchAttachmentMeta>[];
      for (final item in items) {
        if (item is! Map) continue;
        final mediaId =
            '${item['mediaId'] ?? item['media_id'] ?? item['id'] ?? ''}';
        final kind = '${item['kind'] ?? m.kind.name}';
        final name =
            '${item['displayName'] ?? item['display_name'] ?? item['fileName'] ?? item['file_name'] ?? item['name'] ?? ''}';
        if (mediaId.isNotEmpty || name.isNotEmpty || kind.isNotEmpty) {
          result.add(
            SearchAttachmentMeta(
              mediaId: mediaId,
              kind: kind,
              displayName: name,
            ),
          );
        }
      }
      return result;
    } catch (_) {
      return const <SearchAttachmentMeta>[];
    }
  }

  static SearchDocument? _toSearchDocument(
    StoredMessageRecord m, {
    required int version,
  }) {
    final attachments = _extractSearchAttachments(m);
    final isMediaKind =
        m.kind != MessageKind.text &&
        m.kind != MessageKind.systemNotice &&
        m.kind != MessageKind.callRecord;
    if (m.textBody.isEmpty && attachments.isEmpty && !isMediaKind) {
      return null;
    }
    return SearchDocument(
      id: m.messageId.rawValue,
      groupId: m.roomId.rawValue,
      version: version,
      timestampMs: m.createdAtMs,
      kind: m.kind.name,
      text: m.textBody,
      senderId: m.senderUserId.rawValue,
      roomSequence: m.sequence,
      attachments: attachments,
    );
  }

  List<StoredMessageRecord> loadMessagesBefore({
    required RoomId roomId,
    int? beforeSequence,
    int limit = 100,
  }) {
    _ensureOpen();
    final rows = beforeSequence == null
        ? _db.select(
            '''
            SELECT * FROM messages
            WHERE room_id = ?
            ORDER BY sequence DESC, created_at_ms DESC
            LIMIT ?;
            ''',
            [roomId.rawValue, limit],
          )
        : _db.select(
            '''
            SELECT * FROM messages
            WHERE room_id = ? AND sequence < ?
            ORDER BY sequence DESC, created_at_ms DESC
            LIMIT ?;
            ''',
            [roomId.rawValue, beforeSequence, limit],
          );

    return [
      for (final row in rows.reversed) _rowToMessage(row),
    ];
  }

  StoredMessageRecord? loadMessageById(MessageId messageId) {
    _ensureOpen();
    final rows = _db.select(
      'SELECT * FROM messages WHERE message_id = ? LIMIT 1;',
      [messageId.rawValue],
    );
    if (rows.isEmpty) return null;
    return _rowToMessage(rows.first);
  }

  StoredMessageRecord? updateMessageText({
    required MessageId messageId,
    required String newText,
    required int editedAtMs,
  }) {
    _ensureOpen();
    _db.execute(
      'UPDATE messages SET text_body = ?, edited_at_ms = ? WHERE message_id = ?;',
      [newText, editedAtMs, messageId.rawValue],
    );
    final updated = loadMessageById(messageId);
    if (updated != null && !updated.isWithdrawn) {
      final doc = _toSearchDocument(
        updated,
        version: _searchVersionFor(updated),
      );
      if (doc != null) {
        _searchIndex.upsert(doc);
      } else {
        _searchIndex.deleteDocument(
          updated.messageId.rawValue,
          version: _searchVersionFor(updated),
        );
      }
    }
    return updated;
  }

  StoredMessageRecord? markMessageWithdrawn({
    required MessageId messageId,
    required int withdrawnAtMs,
  }) {
    _ensureOpen();
    _db.execute(
      "UPDATE messages SET is_withdrawn = 1, text_body = '[消息已撤回]', edited_at_ms = ? WHERE message_id = ?;",
      [withdrawnAtMs, messageId.rawValue],
    );
    final updated = loadMessageById(messageId);
    if (updated != null) {
      final version = _searchVersionFor(updated);
      _searchIndex.deleteDocument(
        updated.messageId.rawValue,
        version: version > withdrawnAtMs ? version : withdrawnAtMs,
      );
    }
    return updated;
  }

  StoredMessageRecord _rowToMessage(Row row) {
    return StoredMessageRecord(
      messageId: MessageId(row['message_id'] as String),
      roomId: RoomId(row['room_id'] as String),
      clientMessageId: row['client_message_id'] as String?,
      sequence: row['sequence'] as int,
      senderUserId: UserId(row['sender_user_id'] as String),
      kind: MessageKind.values.firstWhere(
        (k) => k.name == row['kind'],
        orElse: () => MessageKind.text,
      ),
      textBody: row['text_body'] as String,
      mediaJson: row['media_json'] as String?,
      replyToMessageId: row['reply_to_message_id'] == null
          ? null
          : MessageId(row['reply_to_message_id'] as String),
      isMine: (row['is_mine'] as int) != 0,
      isWithdrawn: (row['is_withdrawn'] as int) != 0,
      createdAtMs: row['created_at_ms'] as int,
      editedAtMs: row['edited_at_ms'] as int?,
    );
  }

  /// Enqueues an idempotent outgoing message operation before network submission.
  void enqueueOutbox(PendingOutboxOperation op) {
    _ensureOpen();
    _db.execute(
      '''
      INSERT OR REPLACE INTO pending_outbox (
        client_message_id, room_id, text_body, media_ids_json,
        reply_to_message_id, attempt_count, status, created_at_ms, last_error
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        op.clientMessageId,
        op.roomId.rawValue,
        op.textBody,
        jsonEncode(op.mediaIds),
        op.replyToMessageId?.rawValue,
        op.attemptCount,
        op.status.name,
        op.createdAtMs,
        op.lastError,
      ],
    );
  }

  List<PendingOutboxOperation> listPendingOutbox() {
    _ensureOpen();
    final rows = _db.select(
      'SELECT * FROM pending_outbox ORDER BY created_at_ms ASC;',
    );
    return [
      for (final row in rows)
        PendingOutboxOperation(
          clientMessageId: row['client_message_id'] as String,
          roomId: RoomId(row['room_id'] as String),
          textBody: row['text_body'] as String,
          mediaIds: (jsonDecode(row['media_ids_json'] as String) as List<dynamic>)
              .cast<String>(),
          replyToMessageId: row['reply_to_message_id'] == null
              ? null
              : MessageId(row['reply_to_message_id'] as String),
          attemptCount: row['attempt_count'] as int,
          status: OutboxStatus.values.firstWhere(
            (s) => s.name == row['status'],
            orElse: () => OutboxStatus.queued,
          ),
          createdAtMs: row['created_at_ms'] as int,
          lastError: row['last_error'] as String?,
        ),
    ];
  }

  /// Clears local cached messages for a room up to [upToTimestampMs] (or all)
  /// and advances the search index clear barrier so stale syncs cannot resurrect them.
  void clearRoomMessages(RoomId roomId, {int? upToTimestampMs}) {
    _ensureOpen();
    final barrierVersion =
        upToTimestampMs ?? DateTime.now().millisecondsSinceEpoch;
    _db.execute('BEGIN IMMEDIATE;');
    try {
      if (upToTimestampMs != null) {
        _db.execute(
          'DELETE FROM messages WHERE room_id = ? AND created_at_ms <= ?;',
          [roomId.rawValue, upToTimestampMs],
        );
      } else {
        _db.execute(
          'DELETE FROM messages WHERE room_id = ?;',
          [roomId.rawValue],
        );
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
    _searchIndex.clearGroup(roomId.rawValue, version: barrierVersion);
  }

  /// Rebuilds the derived FTS5 search index from the authoritative `messages` table.
  void rebuildSearchIndex() {
    _ensureOpen();
    final rows = _db.select(
      'SELECT * FROM messages WHERE is_withdrawn = 0 ORDER BY rowid ASC;',
    );
    final docs = <SearchDocument>[];
    for (final row in rows) {
      final record = _rowToMessage(row);
      final doc = _toSearchDocument(record, version: _searchVersionFor(record));
      if (doc != null) {
        docs.add(doc);
      }
    }
    _searchIndex.rebuild(docs);
  }

  MessageSearchIndexSnapshot get searchIndexSnapshot {
    _ensureOpen();
    return _searchIndex.snapshot;
  }

  MessageSearchIndexProgress get searchIndexProgress {
    _ensureOpen();
    return _searchIndex.progress;
  }

  Stream<MessageSearchIndexSnapshot> get searchIndexUpdates {
    _ensureOpen();
    return _searchIndex.updates;
  }

  /// Full iOS-aligned paginated search with authoritative primary-store verification
  /// (never exposes withdrawn or deleted messages even if the derived index lags).
  MessageSearchPage searchMessagePage(MessageSearchRequest request) {
    _ensureOpen();
    return _searchIndex.searchPage(
      request,
      authoritativeFilter: _isMessageVisibleInPrimaryStore,
    );
  }

  bool _isMessageVisibleInPrimaryStore(String messageId) {
    final rows = _db.select(
      'SELECT is_withdrawn FROM messages WHERE message_id = ? LIMIT 1;',
      [messageId],
    );
    if (rows.isEmpty) return false;
    return (rows.first['is_withdrawn'] as int) == 0;
  }

  List<SearchHit> searchMessages(
    String query, {
    RoomId? roomId,
    MessageSearchContentFilter contentFilter = MessageSearchContentFilter.all,
    UserId? senderUserId,
    int limit = 50,
  }) {
    _ensureOpen();
    final trimmed = query.trim();
    if (trimmed.isEmpty &&
        contentFilter == MessageSearchContentFilter.all &&
        senderUserId == null) {
      return const <SearchHit>[];
    }
    final page = searchMessagePage(
      MessageSearchRequest(
        query: trimmed,
        scope: roomId != null
            ? MessageSearchScope.room(roomId.rawValue)
            : const MessageSearchScope.allMessages(),
        contentFilter: contentFilter,
        senderId: senderUserId?.rawValue,
        limit: limit.clamp(1, 100),
      ),
    );
    return page.hits;
  }

  /// Loads persisted account-local profile display facts (NO temporary download
  /// URLs or tokens) for immediate cold-start rendering.
  LocalProfileDisplaySnapshot loadProfileSnapshot() {
    _ensureOpen();
    final basics = <String, LocalProfileDisplayBasics>{};
    for (final row in _db.select('SELECT * FROM profile_basics;')) {
      final userIdRaw = row['user_id'] as String;
      final upper = userIdRaw.toUpperCase();
      basics[upper] = LocalProfileDisplayBasics(
        userId: UserId(userIdRaw),
        displayName: row['display_name'] as String,
        handle: row['handle'] as String?,
        avatarMediaId: row['avatar_media_id'] as String?,
        profileRevision: row['profile_revision'] as int,
        visibilityRevision: row['visibility_revision'] as int,
        remarkName: row['remark_name'] as String?,
        remarkRevision: row['remark_revision'] as int,
        observedAtMs: row['observed_at_ms'] as int,
      );
    }

    final records = <ProfileViewLookupKey, LocalProfileDisplay>{};
    for (final row in _db.select('SELECT * FROM profile_context_displays;')) {
      final userIdRaw = row['user_id'] as String;
      final context = ProfileViewContext.fromStorage(
        kind: row['context_kind'] as String,
        roomId: row['room_id'] as String?,
      );
      final key = ProfileViewLookupKey(
        userId: UserId(userIdRaw),
        context: context,
      );
      records[key] = LocalProfileDisplay(
        key: key,
        displayName: row['display_name'] as String,
        handle: row['handle'] as String?,
        avatarMediaId: row['avatar_media_id'] as String?,
        profileRevision: row['profile_revision'] as int,
        visibilityRevision: row['visibility_revision'] as int,
        contextRevision: row['context_revision'] as int,
        remarkName: row['remark_name'] as String?,
        remarkRevision: row['remark_revision'] as int,
        groupNickname: row['group_nickname'] as String?,
        groupNicknameRevision: row['group_nickname_revision'] as int,
        observedAtMs: row['observed_at_ms'] as int,
      );
    }

    return LocalProfileDisplaySnapshot(basics: basics, records: records);
  }

  /// Monotonically persists per-context [LocalProfileDisplay] records and merges
  /// cross-context [LocalProfileDisplayBasics] inside a single transaction.
  bool upsertProfileDisplays(Iterable<LocalProfileDisplay> displays) {
    _ensureOpen();
    final list = displays is List<LocalProfileDisplay>
        ? displays
        : displays.toList();
    if (list.isEmpty) return false;

    var changed = false;
    _db.execute('BEGIN IMMEDIATE;');
    try {
      for (final incoming in list) {
        final storageKey = incoming.key.storageKey;
        final existingCtx = _db.select(
          'SELECT * FROM profile_context_displays WHERE context_key = ? LIMIT 1;',
          [storageKey],
        );
        if (existingCtx.isNotEmpty) {
          final r = existingCtx.first;
          final prev = LocalProfileDisplay(
            key: incoming.key,
            displayName: r['display_name'] as String,
            handle: r['handle'] as String?,
            avatarMediaId: r['avatar_media_id'] as String?,
            profileRevision: r['profile_revision'] as int,
            visibilityRevision: r['visibility_revision'] as int,
            contextRevision: r['context_revision'] as int,
            remarkName: r['remark_name'] as String?,
            remarkRevision: r['remark_revision'] as int,
            groupNickname: r['group_nickname'] as String?,
            groupNicknameRevision: r['group_nickname_revision'] as int,
            observedAtMs: r['observed_at_ms'] as int,
          );
          if (!incoming.supersedes(prev)) {
            continue;
          }
        }

        _db.execute(
          '''
          INSERT OR REPLACE INTO profile_context_displays (
            context_key, user_id, context_kind, room_id, display_name, handle,
            avatar_media_id, profile_revision, visibility_revision,
            context_revision, remark_name, remark_revision,
            group_nickname, group_nickname_revision, observed_at_ms
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            storageKey,
            incoming.key.normalizedUserId,
            incoming.key.context.kindName,
            incoming.key.context.roomId?.rawValue.toUpperCase(),
            incoming.displayName,
            incoming.handle,
            incoming.avatarMediaId,
            incoming.profileRevision,
            incoming.visibilityRevision,
            incoming.contextRevision,
            incoming.remarkName,
            incoming.remarkRevision,
            incoming.groupNickname,
            incoming.groupNicknameRevision,
            incoming.observedAtMs,
          ],
        );
        changed = true;

        final upper = incoming.key.normalizedUserId;
        final existingBasicRows = _db.select(
          'SELECT * FROM profile_basics WHERE user_id = ? LIMIT 1;',
          [upper],
        );
        LocalProfileDisplayBasics? previousBasic;
        if (existingBasicRows.isNotEmpty) {
          final b = existingBasicRows.first;
          previousBasic = LocalProfileDisplayBasics(
            userId: incoming.key.userId,
            displayName: b['display_name'] as String,
            handle: b['handle'] as String?,
            avatarMediaId: b['avatar_media_id'] as String?,
            profileRevision: b['profile_revision'] as int,
            visibilityRevision: b['visibility_revision'] as int,
            remarkName: b['remark_name'] as String?,
            remarkRevision: b['remark_revision'] as int,
            observedAtMs: b['observed_at_ms'] as int,
          );
        }
        final merged = LocalProfileDisplayBasics.merge(
          incoming,
          previous: previousBasic,
        );
        _db.execute(
          '''
          INSERT OR REPLACE INTO profile_basics (
            user_id, display_name, handle, avatar_media_id,
            profile_revision, visibility_revision,
            remark_name, remark_revision, observed_at_ms
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            upper,
            merged.displayName,
            merged.handle,
            merged.avatarMediaId,
            merged.profileRevision,
            merged.visibilityRevision,
            merged.remarkName,
            merged.remarkRevision,
            merged.observedAtMs,
          ],
        );
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
    return changed;
  }

  /// Persists an optimistic/confirmed contact remark update in `profile_basics`.
  void updateLocalContactRemark(UserId userId, String? remarkName) {
    _ensureOpen();
    final upper = userId.rawValue.toUpperCase();
    final cleaned = remarkName?.trim();
    final effective = (cleaned == null || cleaned.isEmpty) ? null : cleaned;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rows = _db.select(
      'SELECT * FROM profile_basics WHERE user_id = ? LIMIT 1;',
      [upper],
    );
    if (rows.isEmpty) {
      _db.execute(
        '''
        INSERT INTO profile_basics (
          user_id, display_name, remark_name, remark_revision, observed_at_ms
        ) VALUES (?, '', ?, 1, ?);
        ''',
        [upper, effective, nowMs],
      );
    } else {
      final nextRev = (rows.first['remark_revision'] as int) + 1;
      _db.execute(
        '''
        UPDATE profile_basics
        SET remark_name = ?, remark_revision = ?, observed_at_ms = ?
        WHERE user_id = ?;
        ''',
        [effective, nextRev, nowMs, upper],
      );
    }
  }

  /// Persists a room-scoped group nickname update without polluting other rooms.
  void updateLocalGroupNickname({
    required RoomId roomId,
    required UserId userId,
    required String? groupNickname,
  }) {
    _ensureOpen();
    final key = ProfileViewLookupKey(
      userId: userId,
      context: ProfileViewContext.room(roomId),
    );
    final cleaned = groupNickname?.trim();
    final effective = (cleaned == null || cleaned.isEmpty) ? null : cleaned;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rows = _db.select(
      'SELECT * FROM profile_context_displays WHERE context_key = ? LIMIT 1;',
      [key.storageKey],
    );
    if (rows.isEmpty) {
      final basicRows = _db.select(
        'SELECT display_name, handle, avatar_media_id FROM profile_basics WHERE user_id = ? LIMIT 1;',
        [key.normalizedUserId],
      );
      final baseName = basicRows.isNotEmpty
          ? (basicRows.first['display_name'] as String)
          : '';
      final baseHandle = basicRows.isNotEmpty
          ? (basicRows.first['handle'] as String?)
          : null;
      final baseAvatar = basicRows.isNotEmpty
          ? (basicRows.first['avatar_media_id'] as String?)
          : null;
      _db.execute(
        '''
        INSERT INTO profile_context_displays (
          context_key, user_id, context_kind, room_id, display_name, handle,
          avatar_media_id, group_nickname, group_nickname_revision, observed_at_ms
        ) VALUES (?, ?, 'room', ?, ?, ?, ?, ?, 1, ?);
        ''',
        [
          key.storageKey,
          key.normalizedUserId,
          roomId.rawValue.toUpperCase(),
          baseName,
          baseHandle,
          baseAvatar,
          effective,
          nowMs,
        ],
      );
    } else {
      final nextRev = (rows.first['group_nickname_revision'] as int) + 1;
      _db.execute(
        '''
        UPDATE profile_context_displays
        SET group_nickname = ?, group_nickname_revision = ?, observed_at_ms = ?
        WHERE context_key = ?;
        ''',
        [effective, nextRev, nowMs, key.storageKey],
      );
    }
  }

  /// Persists the signed-in user's own profile update in `profile_basics`.
  void updateLocalOwnProfile(
    UserId selfUserId, {
    String? displayName,
    String? avatarMediaId,
    bool removeAvatar = false,
  }) {
    _ensureOpen();
    final upper = selfUserId.rawValue.toUpperCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final rows = _db.select(
      'SELECT * FROM profile_basics WHERE user_id = ? LIMIT 1;',
      [upper],
    );
    if (rows.isEmpty) {
      _db.execute(
        '''
        INSERT INTO profile_basics (
          user_id, display_name, avatar_media_id, profile_revision, observed_at_ms
        ) VALUES (?, ?, ?, 1, ?);
        ''',
        [upper, displayName?.trim() ?? '', removeAvatar ? null : avatarMediaId, nowMs],
      );
    } else {
      final row = rows.first;
      final nextRev = (row['profile_revision'] as int) + 1;
      final nextName = (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : (row['display_name'] as String);
      final nextAvatar = removeAvatar
          ? null
          : (avatarMediaId ?? row['avatar_media_id'] as String?);
      _db.execute(
        '''
        UPDATE profile_basics
        SET display_name = ?, avatar_media_id = ?, profile_revision = ?, observed_at_ms = ?
        WHERE user_id = ?;
        ''',
        [nextName, nextAvatar, nextRev, nowMs, upper],
      );
    }
  }

  Map<String, LocalGroupAvatarDisplay> loadGroupAvatarSnapshot() {
    _ensureOpen();
    final out = <String, LocalGroupAvatarDisplay>{};
    for (final row in _db.select('SELECT * FROM group_avatar_displays;')) {
      final raw = row['room_id'] as String;
      final upper = raw.toUpperCase();
      out[upper] = LocalGroupAvatarDisplay(
        roomId: RoomId(raw),
        avatarMediaId: row['avatar_media_id'] as String?,
        revision: row['revision'] as int,
        observedAtMs: row['observed_at_ms'] as int,
      );
    }
    return Map<String, LocalGroupAvatarDisplay>.unmodifiable(out);
  }

  bool upsertGroupAvatarDisplay(LocalGroupAvatarDisplay incoming) {
    _ensureOpen();
    final upper = incoming.normalizedRoomId;
    final rows = _db.select(
      'SELECT * FROM group_avatar_displays WHERE room_id = ? LIMIT 1;',
      [upper],
    );
    if (rows.isNotEmpty) {
      final r = rows.first;
      final prev = LocalGroupAvatarDisplay(
        roomId: incoming.roomId,
        avatarMediaId: r['avatar_media_id'] as String?,
        revision: r['revision'] as int,
        observedAtMs: r['observed_at_ms'] as int,
      );
      if (!incoming.supersedes(prev)) {
        return false;
      }
    }
    _db.execute(
      '''
      INSERT OR REPLACE INTO group_avatar_displays (
        room_id, avatar_media_id, revision, observed_at_ms
      ) VALUES (?, ?, ?, ?);
      ''',
      [upper, incoming.avatarMediaId, incoming.revision, incoming.observedAtMs],
    );
    return true;
  }

  void upsertPushIntent({
    required String provider,
    required String environment,
    required String desiredState,
    String? tokenSha256,
  }) {
    _ensureOpen();
    _db.execute(
      '''
      INSERT OR REPLACE INTO push_intents (
        provider, environment, desired_state, token_sha256, updated_at_ms
      ) VALUES (?, ?, ?, ?, ?);
      ''',
      [
        provider,
        environment,
        desiredState,
        tokenSha256,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  Map<String, ({String environment, String desiredState, String? tokenSha256})>
  loadPushIntents() {
    _ensureOpen();
    return {
      for (final row in _db.select('SELECT * FROM push_intents;'))
        row['provider'] as String: (
          environment: row['environment'] as String,
          desiredState: row['desired_state'] as String,
          tokenSha256: row['token_sha256'] as String?,
        ),
    };
  }

  void upsertOperationWork({
    required String operationId,
    required String kind,
    required String payloadJson,
    required int attemptCount,
    required String status,
    required int nextRetryAtMs,
    required int createdAtMs,
    String? lastError,
  }) {
    _ensureOpen();
    _db.execute(
      '''
      INSERT OR REPLACE INTO operation_work (
        operation_id, kind, payload_json, attempt_count, status,
        next_retry_at_ms, created_at_ms, last_error
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        operationId,
        kind,
        payloadJson,
        attemptCount,
        status,
        nextRetryAtMs,
        createdAtMs,
        lastError,
      ],
    );
  }

  List<
    ({
      String operationId,
      String kind,
      String payloadJson,
      int attemptCount,
      String status,
      int nextRetryAtMs,
      int createdAtMs,
      String? lastError,
    })
  >
  listOperationWork({int? dueBeforeMs}) {
    _ensureOpen();
    final rows = dueBeforeMs != null
        ? _db.select(
            'SELECT * FROM operation_work WHERE status = ? AND next_retry_at_ms <= ? ORDER BY created_at_ms ASC;',
            ['pending', dueBeforeMs],
          )
        : _db.select('SELECT * FROM operation_work ORDER BY created_at_ms ASC;');
    return [
      for (final row in rows)
        (
          operationId: row['operation_id'] as String,
          kind: row['kind'] as String,
          payloadJson: row['payload_json'] as String,
          attemptCount: row['attempt_count'] as int,
          status: row['status'] as String,
          nextRetryAtMs: row['next_retry_at_ms'] as int,
          createdAtMs: row['created_at_ms'] as int,
          lastError: row['last_error'] as String?,
        ),
    ];
  }

  void deleteOperationWork(String operationId) {
    _ensureOpen();
    _db.execute(
      'DELETE FROM operation_work WHERE operation_id = ?;',
      [operationId],
    );
  }

  void insertRoomEventGap({
    required RoomId roomId,
    required int startSeq,
    required int endSeq,
  }) {
    _ensureOpen();
    _db.execute(
      '''
      INSERT OR IGNORE INTO room_event_gaps (
        room_id, start_seq, end_seq, created_at_ms
      ) VALUES (?, ?, ?, ?);
      ''',
      [
        roomId.rawValue.toUpperCase(),
        startSeq,
        endSeq,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  List<RoomEventGap> listRoomEventGaps({RoomId? roomId}) {
    _ensureOpen();
    final rows = roomId != null
        ? _db.select(
            'SELECT * FROM room_event_gaps WHERE room_id = ? ORDER BY start_seq ASC;',
            [roomId.rawValue.toUpperCase()],
          )
        : _db.select('SELECT * FROM room_event_gaps ORDER BY start_seq ASC;');
    return [
      for (final row in rows)
        RoomEventGap(
          gapId: row['gap_id'] as int,
          roomId: RoomId(row['room_id'] as String),
          startSeq: row['start_seq'] as int,
          endSeq: row['end_seq'] as int,
          createdAtMs: row['created_at_ms'] as int,
        ),
    ];
  }

  void deleteRoomEventGap(int gapId) {
    _ensureOpen();
    _db.execute('DELETE FROM room_event_gaps WHERE gap_id = ?;', [gapId]);
  }

  void clearRoomEventGaps(RoomId roomId) {
    _ensureOpen();
    _db.execute(
      'DELETE FROM room_event_gaps WHERE room_id = ?;',
      [roomId.rawValue.toUpperCase()],
    );
  }

  void upsertBackgroundTransfer(BackgroundTransferRecord record) {
    _ensureOpen();
    _db.execute(
      '''
      INSERT OR REPLACE INTO background_transfers (
        transfer_id, direction, media_id, room_id, message_id, local_path,
        content_type, total_bytes, completed_bytes, state, updated_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        record.transferId,
        record.direction.name,
        record.mediaId,
        record.roomId,
        record.messageId,
        record.localPath,
        record.contentType,
        record.totalBytes,
        record.completedBytes,
        record.state.name,
        record.updatedAtMs,
      ],
    );
  }

  List<BackgroundTransferRecord> listBackgroundTransfers() {
    _ensureOpen();
    final rows = _db.select(
      'SELECT * FROM background_transfers ORDER BY updated_at_ms DESC;',
    );
    return [
      for (final row in rows)
        BackgroundTransferRecord(
          transferId: row['transfer_id'] as String,
          direction: BackgroundTransferDirection.values.firstWhere(
            (d) => d.name == row['direction'],
            orElse: () => BackgroundTransferDirection.download,
          ),
          mediaId: row['media_id'] as String,
          roomId: row['room_id'] as String?,
          messageId: row['message_id'] as String?,
          localPath: row['local_path'] as String,
          contentType: row['content_type'] as String,
          totalBytes: row['total_bytes'] as int,
          completedBytes: row['completed_bytes'] as int,
          state: BackgroundTransferState.values.firstWhere(
            (s) => s.name == row['state'],
            orElse: () => BackgroundTransferState.queued,
          ),
          updatedAtMs: row['updated_at_ms'] as int,
        ),
    ];
  }

  void deleteBackgroundTransfer(String transferId) {
    _ensureOpen();
    _db.execute(
      'DELETE FROM background_transfers WHERE transfer_id = ?;',
      [transferId],
    );
  }

  // ---------------------------------------------------------------------------
  // Social relationships, user blocks, and favorites persistence
  // ---------------------------------------------------------------------------

  void upsertRelationship({
    required UserId targetUserId,
    required String state,
    UserId? requestedByUserId,
    required int updatedAtMs,
  }) {
    _ensureOpen();
    final key = targetUserId.rawValue.toUpperCase();
    if (state == 'none') {
      _db.execute(
        'DELETE FROM social_relationships WHERE target_user_id = ?;',
        [key],
      );
      return;
    }
    _db.execute(
      '''
      INSERT INTO social_relationships
        (target_user_id, state, requested_by_user_id, updated_at_ms)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(target_user_id) DO UPDATE SET
        state = excluded.state,
        requested_by_user_id = excluded.requested_by_user_id,
        updated_at_ms = CASE
          WHEN excluded.updated_at_ms >= social_relationships.updated_at_ms
          THEN excluded.updated_at_ms
          ELSE social_relationships.updated_at_ms
        END;
      ''',
      [
        key,
        state,
        requestedByUserId?.rawValue.toUpperCase(),
        updatedAtMs,
      ],
    );
  }

  List<StoredRelationshipRecord> loadRelationships() {
    _ensureOpen();
    final rows = _db.select(
      'SELECT * FROM social_relationships ORDER BY updated_at_ms DESC;',
    );
    return [
      for (final row in rows)
        StoredRelationshipRecord(
          targetUserId: UserId(row['target_user_id'] as String),
          state: row['state'] as String,
          requestedByUserId: (row['requested_by_user_id'] as String?) != null
              ? UserId(row['requested_by_user_id'] as String)
              : null,
          updatedAtMs: row['updated_at_ms'] as int,
        ),
    ];
  }

  void upsertUserBlock({
    required UserId targetUserId,
    required bool isBlocked,
    required int updatedAtMs,
  }) {
    _ensureOpen();
    final key = targetUserId.rawValue.toUpperCase();
    if (!isBlocked) {
      _db.execute('DELETE FROM user_blocks WHERE target_user_id = ?;', [key]);
      return;
    }
    _db.execute(
      '''
      INSERT INTO user_blocks (target_user_id, is_blocked, updated_at_ms)
      VALUES (?, 1, ?)
      ON CONFLICT(target_user_id) DO UPDATE SET
        is_blocked = 1,
        updated_at_ms = excluded.updated_at_ms;
      ''',
      [key, updatedAtMs],
    );
  }

  Set<String> loadBlockedUserIds() {
    _ensureOpen();
    final rows = _db.select(
      'SELECT target_user_id FROM user_blocks WHERE is_blocked = 1;',
    );
    return {for (final row in rows) row['target_user_id'] as String};
  }

  void upsertFavorite(StoredFavoriteRecord record) {
    _ensureOpen();
    _db.execute(
      '''
      INSERT INTO favorites
        (favorite_id, source_room_id, source_message_id, preview_text, created_at_ms)
      VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(favorite_id) DO UPDATE SET
        source_room_id = excluded.source_room_id,
        source_message_id = excluded.source_message_id,
        preview_text = excluded.preview_text,
        created_at_ms = excluded.created_at_ms;
      ''',
      [
        record.favoriteId,
        record.sourceRoomId.rawValue.toUpperCase(),
        record.sourceMessageId.rawValue.toUpperCase(),
        record.previewText,
        record.createdAtMs,
      ],
    );
  }

  void deleteFavorite(String favoriteId) {
    _ensureOpen();
    _db.execute('DELETE FROM favorites WHERE favorite_id = ?;', [favoriteId]);
  }

  List<StoredFavoriteRecord> loadFavorites() {
    _ensureOpen();
    final rows = _db.select(
      'SELECT * FROM favorites ORDER BY created_at_ms DESC;',
    );
    return [
      for (final row in rows)
        StoredFavoriteRecord(
          favoriteId: row['favorite_id'] as String,
          sourceRoomId: RoomId(row['source_room_id'] as String),
          sourceMessageId: MessageId(row['source_message_id'] as String),
          previewText: row['preview_text'] as String,
          createdAtMs: row['created_at_ms'] as int,
        ),
    ];
  }

  void close() {
    if (!_closed) {
      _closed = true;
      _searchIndex.close();
      _db.dispose();
    }
  }
}
