import 'dart:async';
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'character_tokenizer.dart';
import 'search_models.dart';

/// Account-scoped SQLite WAL + FTS5 substring search index aligned with
/// iOS `MessageSubstringSearch` + `IMClientKit` (`MessageSearchReader` / `MessageSearchWriter`).
final class MessageSearchIndex {
  MessageSearchIndex._(
    this._db,
    this.scopeId,
    this.mode,
    this._instanceId,
  );

  static const int currentIndexVersion = 2;

  static const int _flagImage = 1 << 0;
  static const int _flagVideo = 1 << 1;
  static const int _flagFile = 1 << 2;
  static const int _flagAudio = 1 << 3;
  static const int _flagLink = 1 << 4;
  static const int _flagAnyMedia =
      _flagImage | _flagVideo | _flagFile | _flagAudio;
  static const int _flagVisualMedia = _flagImage | _flagVideo;

  static int _nextInstanceCounter = 0;

  factory MessageSearchIndex.open({
    required String path,
    required String scopeId,
    SearchTextMode mode = SearchTextMode.compatibilityCaseInsensitive,
  }) {
    if (scopeId.trim().isEmpty) {
      throw ArgumentError.value(scopeId, 'scopeId', 'Must not be empty');
    }
    final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
    if (path != ':memory:') {
      db.execute('PRAGMA journal_mode = WAL;');
      db.execute('PRAGMA synchronous = NORMAL;');
    }
    db.execute('''
      CREATE TABLE IF NOT EXISTS search_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS search_publication (
        singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
        generation INTEGER NOT NULL,
        commit_sequence INTEGER NOT NULL,
        state TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS search_docs (
        rowid INTEGER PRIMARY KEY AUTOINCREMENT,
        doc_id TEXT NOT NULL UNIQUE,
        group_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        version INTEGER NOT NULL,
        timestamp_ms INTEGER NOT NULL,
        raw_text TEXT NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        sender_id TEXT NOT NULL DEFAULT '',
        room_sequence INTEGER NOT NULL DEFAULT 0,
        attachments_json TEXT NOT NULL DEFAULT '[]',
        content_mask INTEGER NOT NULL DEFAULT 0,
        commit_sequence INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS group_clear_barriers (
        group_id TEXT PRIMARY KEY,
        cleared_version INTEGER NOT NULL
      );
      CREATE VIRTUAL TABLE IF NOT EXISTS search_fts USING fts5(
        encoded_text,
        tokenize = 'ascii'
      );
    ''');

    _migrateSchemaIfNeeded(db);

    db.execute('''
      CREATE INDEX IF NOT EXISTS idx_search_docs_group_time
        ON search_docs (group_id, timestamp_ms DESC);
      CREATE INDEX IF NOT EXISTS idx_search_docs_group_seq
        ON search_docs (group_id, room_sequence DESC, doc_id DESC);
      CREATE INDEX IF NOT EXISTS idx_search_docs_time_id
        ON search_docs (timestamp_ms DESC, doc_id DESC);
      CREATE INDEX IF NOT EXISTS idx_search_docs_sender_time
        ON search_docs (sender_id, timestamp_ms DESC, doc_id DESC);
    ''');

    final existingScope = db.select(
      "SELECT value FROM search_meta WHERE key = 'scope_id';",
    );
    if (existingScope.isEmpty) {
      db.execute(
        "INSERT INTO search_meta(key, value) VALUES ('scope_id', ?);",
        [scopeId],
      );
      db.execute(
        "INSERT OR REPLACE INTO search_meta(key, value) VALUES ('tokenizer', ?);",
        [CharacterTokenizer.version],
      );
      db.execute(
        "INSERT OR REPLACE INTO search_meta(key, value) VALUES ('index_version', ?);",
        ['$currentIndexVersion'],
      );
    } else if (existingScope.first['value'] != scopeId) {
      db.dispose();
      throw StateError(
        'Search index belongs to a different account scope.',
      );
    } else {
      db.execute(
        "INSERT OR REPLACE INTO search_meta(key, value) VALUES ('index_version', ?);",
        ['$currentIndexVersion'],
      );
    }

    final pub = db.select(
      'SELECT generation FROM search_publication WHERE singleton = 1;',
    );
    if (pub.isEmpty) {
      db.execute(
        "INSERT INTO search_publication (singleton, generation, commit_sequence, state) VALUES (1, 1, 0, 'ready');",
      );
    }

    final instanceId =
        'idx-${DateTime.now().microsecondsSinceEpoch}-${++_nextInstanceCounter}';
    return MessageSearchIndex._(db, scopeId, mode, instanceId);
  }

  static void _migrateSchemaIfNeeded(Database db) {
    final columns = <String>{
      for (final row in db.select('PRAGMA table_info(search_docs);'))
        row['name'] as String,
    };
    if (!columns.contains('sender_id')) {
      db.execute(
        "ALTER TABLE search_docs ADD COLUMN sender_id TEXT NOT NULL DEFAULT '';",
      );
    }
    if (!columns.contains('room_sequence')) {
      db.execute(
        'ALTER TABLE search_docs ADD COLUMN room_sequence INTEGER NOT NULL DEFAULT 0;',
      );
    }
    if (!columns.contains('attachments_json')) {
      db.execute(
        "ALTER TABLE search_docs ADD COLUMN attachments_json TEXT NOT NULL DEFAULT '[]';",
      );
    }
    if (!columns.contains('content_mask')) {
      db.execute(
        'ALTER TABLE search_docs ADD COLUMN content_mask INTEGER NOT NULL DEFAULT 0;',
      );
    }
    if (!columns.contains('commit_sequence')) {
      db.execute(
        'ALTER TABLE search_docs ADD COLUMN commit_sequence INTEGER NOT NULL DEFAULT 0;',
      );
    }
  }

  final Database _db;
  final String scopeId;
  final SearchTextMode mode;
  final String _instanceId;
  final StreamController<MessageSearchIndexSnapshot> _updatesController =
      StreamController<MessageSearchIndexSnapshot>.broadcast();
  bool _closed = false;

  void _ensureOpen() {
    if (_closed) {
      throw const MessageSearchException(
        MessageSearchErrorCode.closed,
        message: 'MessageSearchIndex is closed',
      );
    }
  }

  MessageSearchIndexSnapshot get snapshot {
    _ensureOpen();
    final row = _db.select(
      'SELECT generation, state FROM search_publication WHERE singleton = 1;',
    ).first;
    return MessageSearchIndexSnapshot(
      state: _parseState(row['state'] as String),
      generation: row['generation'] as int,
      indexVersion: currentIndexVersion,
    );
  }

  MessageSearchIndexProgress get progress {
    final snap = snapshot;
    return MessageSearchIndexProgress(state: snap.state, pendingJobCount: 0);
  }

  Stream<MessageSearchIndexSnapshot> get updates => _updatesController.stream;

  void _emitSnapshot() {
    if (!_closed && !_updatesController.isClosed) {
      _updatesController.add(snapshot);
    }
  }

  static MessageSearchIndexState _parseState(String raw) {
    return switch (raw) {
      'building' => MessageSearchIndexState.building,
      'failed' => MessageSearchIndexState.failed,
      _ => MessageSearchIndexState.ready,
    };
  }

  int _nextCommitSequence() {
    _db.execute(
      'UPDATE search_publication SET commit_sequence = commit_sequence + 1 WHERE singleton = 1;',
    );
    final row = _db.select(
      'SELECT commit_sequence FROM search_publication WHERE singleton = 1;',
    ).first;
    return row['commit_sequence'] as int;
  }

  static int _computeContentMask(SearchDocument doc) {
    var mask = 0;
    switch (doc.kind.toLowerCase()) {
      case 'image':
      case 'sticker':
        mask |= _flagImage;
      case 'video':
        mask |= _flagVideo;
      case 'file':
        mask |= _flagFile;
      case 'audio':
      case 'voice':
        mask |= _flagAudio;
    }
    for (final att in doc.attachments) {
      switch (att.kind.toLowerCase()) {
        case 'image':
        case 'gif':
        case 'sticker':
          mask |= _flagImage;
        case 'video':
          mask |= _flagVideo;
        case 'file':
          mask |= _flagFile;
        case 'audio':
        case 'voice':
          mask |= _flagAudio;
      }
    }
    if (doc.hasLink || _containsUrl(doc.text)) {
      mask |= _flagLink;
    }
    return mask;
  }

  static bool _containsUrl(String text) {
    if (text.isEmpty) return false;
    return text.contains('http://') ||
        text.contains('https://') ||
        text.contains('iim://');
  }

  static String _encodeAttachmentsJson(List<SearchAttachmentMeta> attachments) {
    if (attachments.isEmpty) return '[]';
    return jsonEncode([
      for (final a in attachments)
        {
          'id': a.mediaId,
          'kind': a.kind,
          'name': a.displayName,
        },
    ]);
  }

  static List<SearchAttachmentMeta> _decodeAttachmentsJson(String raw) {
    if (raw.isEmpty || raw == '[]') return const <SearchAttachmentMeta>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <SearchAttachmentMeta>[];
      return [
        for (final item in decoded)
          if (item is Map)
            SearchAttachmentMeta(
              mediaId: '${item['id'] ?? ''}',
              kind: '${item['kind'] ?? ''}',
              displayName: '${item['name'] ?? ''}',
            ),
      ];
    } catch (_) {
      return const <SearchAttachmentMeta>[];
    }
  }

  String _encodeDocumentForFts(SearchDocument doc) {
    final segments = <String>[];
    if (doc.text.isNotEmpty) {
      final encodedText = CharacterTokenizer.encodeForIndex(
        doc.text,
        mode: mode,
      );
      if (encodedText.isNotEmpty) {
        segments.add(encodedText);
      }
    }
    for (final att in doc.attachments) {
      if (att.displayName.isEmpty) continue;
      final encodedName = CharacterTokenizer.encodeForIndex(
        att.displayName,
        mode: mode,
      );
      if (encodedName.isNotEmpty) {
        segments.add(encodedName);
      }
    }
    // Use an impossible boundary token `z0` so phrase queries never bridge across
    // message text and attachment filenames.
    return segments.join(' z0 ');
  }

  /// Upserts a single document if its [SearchDocument.version] beats any stored
  /// version and any group clear barrier.
  void upsert(SearchDocument doc) {
    upsertBatch([doc]);
  }

  /// Upserts a batch of documents inside a single SQLite write transaction.
  void upsertBatch(Iterable<SearchDocument> docs) {
    _ensureOpen();
    final list = docs is List<SearchDocument> ? docs : docs.toList();
    if (list.isEmpty) return;

    _db.execute('BEGIN IMMEDIATE;');
    try {
      final commitSeq = _nextCommitSequence();
      for (final doc in list) {
        _upsertInTransaction(doc, commitSeq);
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void _upsertInTransaction(SearchDocument doc, int commitSeq) {
    final barrier = _db.select(
      'SELECT cleared_version FROM group_clear_barriers WHERE group_id = ?;',
      [doc.groupId],
    );
    if (barrier.isNotEmpty &&
        (barrier.first['cleared_version'] as int) >= doc.version) {
      return;
    }

    final existing = _db.select(
      'SELECT rowid, version FROM search_docs WHERE doc_id = ?;',
      [doc.id],
    );
    if (existing.isNotEmpty && (existing.first['version'] as int) >= doc.version) {
      return;
    }

    final encoded = _encodeDocumentForFts(doc);
    final mask = _computeContentMask(doc);
    final attachmentsJson = _encodeAttachmentsJson(doc.attachments);

    if (existing.isEmpty) {
      _db.execute(
        '''
        INSERT INTO search_docs (
          doc_id, group_id, kind, version, timestamp_ms, raw_text, deleted,
          sender_id, room_sequence, attachments_json, content_mask, commit_sequence
        )
        VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?);
        ''',
        [
          doc.id,
          doc.groupId,
          doc.kind,
          doc.version,
          doc.timestampMs,
          doc.text,
          doc.senderId,
          doc.roomSequence,
          attachmentsJson,
          mask,
          commitSeq,
        ],
      );
      final rowId = _db.lastInsertRowId;
      if (encoded.isNotEmpty) {
        _db.execute(
          'INSERT INTO search_fts (rowid, encoded_text) VALUES (?, ?);',
          [rowId, encoded],
        );
      }
    } else {
      final rowId = existing.first['rowid'] as int;
      _db.execute(
        '''
        UPDATE search_docs
        SET group_id = ?, kind = ?, version = ?, timestamp_ms = ?, raw_text = ?,
            deleted = 0, sender_id = ?, room_sequence = ?, attachments_json = ?,
            content_mask = ?, commit_sequence = ?
        WHERE rowid = ?;
        ''',
        [
          doc.groupId,
          doc.kind,
          doc.version,
          doc.timestampMs,
          doc.text,
          doc.senderId,
          doc.roomSequence,
          attachmentsJson,
          mask,
          commitSeq,
          rowId,
        ],
      );
      _db.execute('DELETE FROM search_fts WHERE rowid = ?;', [rowId]);
      if (encoded.isNotEmpty) {
        _db.execute(
          'INSERT INTO search_fts (rowid, encoded_text) VALUES (?, ?);',
          [rowId, encoded],
        );
      }
    }
  }

  /// Marks a document deleted (tombstone version prevents stale upserts from resurrecting it).
  void deleteDocument(String documentId, {required int version}) {
    _ensureOpen();
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final commitSeq = _nextCommitSequence();
      final existing = _db.select(
        'SELECT rowid, version FROM search_docs WHERE doc_id = ?;',
        [documentId],
      );
      if (existing.isNotEmpty) {
        final storedVersion = existing.first['version'] as int;
        if (storedVersion >= version) {
          _db.execute('COMMIT;');
          return;
        }
        final rowId = existing.first['rowid'] as int;
        _db.execute(
          '''
          UPDATE search_docs
          SET version = ?, deleted = 1, raw_text = '', attachments_json = '[]',
              content_mask = 0, commit_sequence = ?
          WHERE rowid = ?;
          ''',
          [version, commitSeq, rowId],
        );
        _db.execute('DELETE FROM search_fts WHERE rowid = ?;', [rowId]);
      } else {
        _db.execute(
          '''
          INSERT INTO search_docs (
            doc_id, group_id, kind, version, timestamp_ms, raw_text, deleted, commit_sequence
          )
          VALUES (?, '', '', ?, 0, '', 1, ?);
          ''',
          [documentId, version, commitSeq],
        );
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Applies a group-level clear barrier; messages with `version <= version`
  /// are purged and prevented from resurrecting.
  void clearGroup(String groupId, {required int version}) {
    _ensureOpen();
    _db.execute('BEGIN IMMEDIATE;');
    try {
      _nextCommitSequence();
      final current = _db.select(
        'SELECT cleared_version FROM group_clear_barriers WHERE group_id = ?;',
        [groupId],
      );
      if (current.isEmpty || (current.first['cleared_version'] as int) < version) {
        _db.execute(
          'INSERT OR REPLACE INTO group_clear_barriers (group_id, cleared_version) VALUES (?, ?);',
          [groupId, version],
        );
      }
      final victims = _db.select(
        'SELECT rowid FROM search_docs WHERE group_id = ? AND version <= ?;',
        [groupId, version],
      );
      for (final row in victims) {
        final rowId = row['rowid'] as int;
        _db.execute('DELETE FROM search_fts WHERE rowid = ?;', [rowId]);
        _db.execute('DELETE FROM search_docs WHERE rowid = ?;', [rowId]);
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Rebuilds the entire derived search index in a new generation,
  /// invalidating all older pagination cursors (aligned with iOS `rebuildMessageSearchIndex`).
  void rebuild(Iterable<SearchDocument> documents) {
    _ensureOpen();
    _db.execute('BEGIN IMMEDIATE;');
    try {
      _db.execute(
        "UPDATE search_publication SET generation = generation + 1, commit_sequence = 0, state = 'building' WHERE singleton = 1;",
      );
      _db.execute('DELETE FROM search_docs;');
      _db.execute('DELETE FROM search_fts;');
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
    _emitSnapshot();

    try {
      const chunkSize = 250;
      final buffer = <SearchDocument>[];
      for (final doc in documents) {
        buffer.add(doc);
        if (buffer.length >= chunkSize) {
          upsertBatch(buffer);
          buffer.clear();
        }
      }
      if (buffer.isNotEmpty) {
        upsertBatch(buffer);
      }
      _db.execute(
        "UPDATE search_publication SET state = 'ready' WHERE singleton = 1;",
      );
      _emitSnapshot();
    } catch (_) {
      _db.execute(
        "UPDATE search_publication SET state = 'failed' WHERE singleton = 1;",
      );
      _emitSnapshot();
      rethrow;
    }
  }

  /// Simple list search helper (kept for backward compatibility).
  List<SearchHit> search(
    String query, {
    String? groupId,
    String? kind,
    int limit = 50,
  }) {
    _ensureOpen();
    final pattern = SubstringSearchPattern(query, mode: mode);
    if (pattern.isEmpty || limit <= 0) {
      return const <SearchHit>[];
    }

    final filter = switch (kind?.toLowerCase()) {
      'image' => MessageSearchContentFilter.image,
      'video' => MessageSearchContentFilter.video,
      'file' => MessageSearchContentFilter.file,
      'audio' || 'voice' => MessageSearchContentFilter.audio,
      _ => MessageSearchContentFilter.all,
    };

    final page = searchPage(
      MessageSearchRequest(
        query: query,
        scope: groupId != null
            ? MessageSearchScope.room(groupId)
            : const MessageSearchScope.allMessages(),
        contentFilter: filter,
        limit: limit.clamp(1, 100),
      ),
    );
    return page.hits;
  }

  /// Full iOS-aligned paginated search supporting scopes, content filters,
  /// sender filtering, attachment filename matching, cursor watermark stability,
  /// and optional authoritative primary-store verification.
  MessageSearchPage searchPage(
    MessageSearchRequest request, {
    bool Function(String documentId)? authoritativeFilter,
  }) {
    _ensureOpen();
    if (request.limit < 1 || request.limit > 100) {
      throw const MessageSearchException(
        MessageSearchErrorCode.invalidPageSize,
        message: 'limit must be between 1 and 100',
      );
    }

    final pattern = SubstringSearchPattern(request.query, mode: mode);
    final hasSenderFilter = request.scope is SenderSearchScope ||
        (request.senderId != null && request.senderId!.isNotEmpty);
    if (pattern.isEmpty &&
        request.contentFilter == MessageSearchContentFilter.all &&
        !hasSenderFilter) {
      throw const MessageSearchException(
        MessageSearchErrorCode.emptyQuery,
        message: 'Query, content filter, and sender filter cannot all be empty',
      );
    }

    final pubRow = _db.select(
      'SELECT generation, commit_sequence, state FROM search_publication WHERE singleton = 1;',
    ).first;
    final state = _parseState(pubRow['state'] as String);
    if (state != MessageSearchIndexState.ready) {
      throw MessageSearchException(
        MessageSearchErrorCode.indexUnavailable,
        indexState: state,
      );
    }
    final generation = pubRow['generation'] as int;
    final currentCommit = pubRow['commit_sequence'] as int;
    final encodedTokens = pattern.isEmpty ? '' : pattern.encodedFtsPhrase;

    final initialCursor = request.cursor;
    if (initialCursor != null) {
      if (!initialCursor.matchesContext(
            instanceId: _instanceId,
            generation: generation,
            scope: request.scope,
            contentFilter: request.contentFilter,
            senderId: request.senderId,
            encodedTokens: encodedTokens,
          ) ||
          initialCursor.watermark < 0 ||
          initialCursor.watermark > currentCommit) {
        throw const MessageSearchException(
          MessageSearchErrorCode.cursorDoesNotMatchScope,
          message: 'Cursor does not match current query scope or generation',
        );
      }
    }

    final watermark = initialCursor?.watermark ?? currentCommit;
    final isRoomOrder = request.scope is RoomSearchScope;
    final hits = <SearchHit>[];
    var cursor = initialCursor;
    final batchSize = request.limit * 2 < 64 ? 64 : request.limit * 2;
    final budget = (request.limit * 20).clamp(256, 2000);
    var scanned = 0;

    while (scanned < budget) {
      final fetchLimit =
          batchSize < (budget - scanned) ? batchSize : (budget - scanned);
      final rows = _queryCandidateRows(
        request: request,
        pattern: pattern,
        watermark: watermark,
        cursor: cursor,
        isRoomOrder: isRoomOrder,
        limit: fetchLimit,
      );
      scanned += rows.length;

      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final docId = row['doc_id'] as String;
        final groupId = row['group_id'] as String;
        final kind = row['kind'] as String;
        final timestampMs = row['timestamp_ms'] as int;
        final rawText = row['raw_text'] as String;
        final senderId = row['sender_id'] as String;
        final roomSequence = row['room_sequence'] as int;
        final attachments = _decodeAttachmentsJson(
          row['attachments_json'] as String,
        );

        cursor = MessageSearchCursor(
          instanceId: _instanceId,
          generation: generation,
          watermark: watermark,
          scope: request.scope,
          contentFilter: request.contentFilter,
          senderId: request.senderId,
          encodedTokens: encodedTokens,
          isRoomOrder: isRoomOrder,
          lastRoomSequence: roomSequence,
          lastTimestampMs: timestampMs,
          lastDocumentId: docId,
        );

        if (authoritativeFilter != null && !authoritativeFilter(docId)) {
          continue;
        }

        var ranges = const <TextRange>[];
        final matchedAttachments = <String>{};

        if (!pattern.isEmpty) {
          ranges = request.previewHighlights
              ? pattern.previewRanges(
                  rawText,
                  characterCount: MessageSearchRequest.previewCharacterCount,
                )
              : pattern.matchingRanges(rawText);

          if (ranges.isEmpty) {
            for (final att in attachments) {
              if (att.displayName.isEmpty) continue;
              if (!_attachmentMatchesFilter(att.kind, request.contentFilter)) {
                continue;
              }
              if (pattern.matchingRanges(att.displayName).isNotEmpty) {
                matchedAttachments.add(att.mediaId);
              }
            }
            if (matchedAttachments.isEmpty) {
              continue;
            }
          }
        }

        hits.add(
          SearchHit(
            documentId: docId,
            groupId: groupId,
            kind: kind,
            timestampMs: timestampMs,
            text: rawText,
            ranges: ranges,
            senderId: senderId,
            roomSequence: roomSequence,
            matchedAttachmentIds: matchedAttachments,
          ),
        );

        if (hits.length == request.limit) {
          final hasMore = i + 1 < rows.length || rows.length == fetchLimit;
          return MessageSearchPage(
            hits: hits,
            nextCursor: hasMore ? cursor : null,
          );
        }
      }

      if (rows.length < fetchLimit) {
        break;
      }
    }

    return MessageSearchPage(
      hits: hits,
      nextCursor: scanned == budget ? cursor : null,
    );
  }

  ResultSet _queryCandidateRows({
    required MessageSearchRequest request,
    required SubstringSearchPattern pattern,
    required int watermark,
    required MessageSearchCursor? cursor,
    required bool isRoomOrder,
    required int limit,
  }) {
    final args = <Object?>[];
    final where = StringBuffer('d.deleted = 0 AND d.commit_sequence <= ?');
    args.add(watermark);

    final fromClause = StringBuffer();
    if (!pattern.isEmpty) {
      fromClause.write(
        'FROM search_fts JOIN search_docs d ON d.rowid = search_fts.rowid',
      );
      where.write(' AND search_fts MATCH ?');
      args.add(pattern.encodedFtsPhrase);
    } else {
      fromClause.write('FROM search_docs d');
    }

    switch (request.scope) {
      case AllMessagesScope():
        break;
      case RoomSearchScope(:final roomId):
        where.write(' AND d.group_id = ?');
        args.add(roomId);
      case SenderSearchScope(:final senderId):
        where.write(' AND d.sender_id = ?');
        args.add(senderId);
    }

    if (request.senderId != null && request.senderId!.isNotEmpty) {
      where.write(' AND d.sender_id = ?');
      args.add(request.senderId);
    }

    final maskSql = _contentFilterSql(request.contentFilter);
    if (maskSql != null) {
      where.write(' AND $maskSql');
    }

    if (cursor != null) {
      if (isRoomOrder) {
        where.write(
          ' AND (d.room_sequence < ? OR (d.room_sequence = ? AND d.doc_id < ?))',
        );
        args.addAll([
          cursor.lastRoomSequence,
          cursor.lastRoomSequence,
          cursor.lastDocumentId,
        ]);
      } else {
        where.write(
          ' AND (d.timestamp_ms < ? OR (d.timestamp_ms = ? AND d.doc_id < ?))',
        );
        args.addAll([
          cursor.lastTimestampMs,
          cursor.lastTimestampMs,
          cursor.lastDocumentId,
        ]);
      }
    }

    final orderBy = isRoomOrder
        ? 'ORDER BY d.room_sequence DESC, d.doc_id DESC'
        : 'ORDER BY d.timestamp_ms DESC, d.doc_id DESC';
    args.add(limit);

    return _db.select(
      '''
      SELECT d.doc_id, d.group_id, d.kind, d.timestamp_ms, d.raw_text,
             d.sender_id, d.room_sequence, d.attachments_json
      $fromClause
      WHERE $where
      $orderBy
      LIMIT ?;
      ''',
      args,
    );
  }

  static String? _contentFilterSql(MessageSearchContentFilter filter) {
    return switch (filter) {
      MessageSearchContentFilter.all => null,
      MessageSearchContentFilter.media => '(d.content_mask & $_flagAnyMedia) != 0',
      MessageSearchContentFilter.visualMedia =>
        '(d.content_mask & $_flagVisualMedia) != 0',
      MessageSearchContentFilter.image => '(d.content_mask & $_flagImage) != 0',
      MessageSearchContentFilter.video => '(d.content_mask & $_flagVideo) != 0',
      MessageSearchContentFilter.file => '(d.content_mask & $_flagFile) != 0',
      MessageSearchContentFilter.audio => '(d.content_mask & $_flagAudio) != 0',
      MessageSearchContentFilter.link => '(d.content_mask & $_flagLink) != 0',
    };
  }

  static bool _attachmentMatchesFilter(
    String kind,
    MessageSearchContentFilter filter,
  ) {
    final normalized = kind.toLowerCase();
    return switch (filter) {
      MessageSearchContentFilter.all || MessageSearchContentFilter.media => true,
      MessageSearchContentFilter.visualMedia =>
        normalized == 'image' || normalized == 'gif' || normalized == 'video',
      MessageSearchContentFilter.image =>
        normalized == 'image' || normalized == 'gif',
      MessageSearchContentFilter.video => normalized == 'video',
      MessageSearchContentFilter.file => normalized == 'file',
      MessageSearchContentFilter.audio =>
        normalized == 'audio' || normalized == 'voice',
      MessageSearchContentFilter.link => false,
    };
  }

  void close() {
    if (!_closed) {
      _closed = true;
      unawaited(_updatesController.close());
      _db.dispose();
    }
  }
}
