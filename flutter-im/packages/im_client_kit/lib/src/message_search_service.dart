import 'dart:async';

import 'package:im_message_search/im_message_search.dart';

import 'sqlite_local_store.dart';

/// Account-store search service facade aligned with iOS `IMClientFacade.SearchService`
/// and `IMClientKit.MessageSearchService`.
final class ImMessageSearchService {
  ImMessageSearchService(this._store);

  final SqliteImLocalStore _store;
  bool _closed = false;

  void _ensureOpen() {
    if (_closed) {
      throw const MessageSearchException(
        MessageSearchErrorCode.closed,
        message: 'ImMessageSearchService is closed',
      );
    }
  }

  /// Executes a paginated message search request.
  Future<MessageSearchPage> search(MessageSearchRequest request) async {
    _ensureOpen();
    return _store.searchMessagePage(request);
  }

  /// Current observable index snapshot.
  MessageSearchIndexSnapshot snapshot() {
    _ensureOpen();
    return _store.searchIndexSnapshot;
  }

  /// Current indexing progress.
  Future<MessageSearchIndexProgress> progress() async {
    _ensureOpen();
    return _store.searchIndexProgress;
  }

  /// Broadcast stream of index state/generation snapshots.
  Stream<MessageSearchIndexSnapshot> updates() {
    if (_closed) {
      return Stream<MessageSearchIndexSnapshot>.error(
        const MessageSearchException(MessageSearchErrorCode.closed),
      );
    }
    return _store.searchIndexUpdates;
  }

  /// Rebuilds the derived FTS5 index from the authoritative local message store.
  Future<void> rebuildIndex() async {
    _ensureOpen();
    _store.rebuildSearchIndex();
  }

  Future<void> close() async {
    _closed = true;
  }
}
