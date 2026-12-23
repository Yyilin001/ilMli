import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart'
    show MediaId, MessageId, MessageKind, RoomId, RoomKind, UserId;
import 'package:im_message_search/im_message_search.dart'
    show
        MessageSearchContentFilter,
        MessageSearchCursor,
        MessageSearchPage,
        MessageSearchRequest,
        MessageSearchScope,
        SearchHit;
import 'package:im_thumbhash/im_thumbhash.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../core/history.dart';
import '../core/models.dart';
import 'list_providers.dart';
import 'message_actions.dart';
import 'protocol_bridge.dart';
import 'resources.dart';
import 'selection.dart';
import 'session_cache.dart';

class LiveSyncUiState {
  const LiveSyncUiState({
    this.connectionState = ImConnectionState.disconnected,
    this.isSyncing = false,
    this.roomCount = 0,
    this.error,
  });

  final ImConnectionState connectionState;
  final bool isSyncing;
  final int roomCount;
  final String? error;
}

/// Increments whenever real synced rooms/contacts change so `ContactDirectory`
/// rebuilds with live server entries.
final liveDirectoryRevisionProvider =
    NotifierProvider<LiveDirectoryRevisionNotifier, int>(
      LiveDirectoryRevisionNotifier.new,
    );

class LiveDirectoryRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// Real SQLite + `IMServer` history repository for live server-synced rooms.
/// in live authenticated mode (zero fake seed messages).
final class LiveHistoryRepository extends HistoryRepository {
  LiveHistoryRepository({
    required this.syncServiceResolver,
    this.onSendersObserved,
  });

  final ImLiveSyncService? Function() syncServiceResolver;
  final void Function(RoomId roomId, List<UserId> senderIds)? onSendersObserved;
  final Map<int, List<ChatMessage>> _recorded = <int, List<ChatMessage>>{};
  final Map<int, int> _localSeq = <int, int>{};

  void _notifySenders(RoomId roomId, Iterable<StoredMessageRecord> rows) {
    final cb = onSendersObserved;
    if (cb == null) return;
    final unique = <String, UserId>{};
    for (final row in rows) {
      unique[row.senderUserId.rawValue.toUpperCase()] = row.senderUserId;
    }
    if (unique.isNotEmpty) {
      cb(roomId, unique.values.toList(growable: false));
    }
  }

  @override
  ChatMessage? latestAvailable(int conversationId) {
    final list = _recorded[conversationId];
    if (list != null && list.isNotEmpty) {
      return list.last;
    }
    final service = syncServiceResolver();
    if (service == null) return null;
    final roomId = service.localStore.roomIdForSlot(conversationId);
    if (roomId == null) return null;
    final stored = service.localStore.loadMessagesBefore(
      roomId: roomId,
      limit: 1,
    );
    if (stored.isEmpty) return null;
    return _toChatMessage(conversationId, stored.last);
  }

  @override
  ChatMessage record(ChatMessage message) {
    final id = message.conversationId;
    final currentSeq = _localSeq[id] ?? 0;
    final seq = message.historySequence ?? (currentSeq + 1);
    if (seq > currentSeq) {
      _localSeq[id] = seq;
    }
    final tagged = message.historySequence != null
        ? message
        : message.withHistorySequence(seq);
    final list = _recorded.putIfAbsent(id, () => <ChatMessage>[]);
    if (!list.any((m) => m.id == tagged.id)) {
      list.add(tagged);
    }
    return tagged;
  }

  @override
  Future<HistoryPage> load(
    int conversationId, {
    int? before,
    int limit = 30,
  }) async {
    final service = syncServiceResolver();
    if (service == null) {
      return const HistoryPage(messages: <ChatMessage>[], hasMore: false);
    }
    final roomId = service.localStore.roomIdForSlot(conversationId);
    if (roomId == null) {
      return const HistoryPage(messages: <ChatMessage>[], hasMore: false);
    }

    // Fast path (matching iOS): on initial open (`before == null`), serve
    // cached SQLite messages immediately (<1ms, zero "正在加载历史记录…" flash)
    // and refresh/subscribe in the background.
    if (before == null) {
      final cachedRows = service.localStore.loadMessagesBefore(
        roomId: roomId,
        beforeSequence: null,
        limit: limit,
      );
      if (cachedRows.isNotEmpty) {
        _notifySenders(roomId, cachedRows);
        final cachedMessages = [
          for (final r in cachedRows) _toChatMessage(conversationId, r),
        ];
        final maxSeq = cachedMessages.last.historySequence ?? 0;
        if (maxSeq > (_localSeq[conversationId] ?? 0)) {
          _localSeq[conversationId] = maxSeq;
        }
        _recorded[conversationId] = cachedMessages;
        final oldestSeq = cachedMessages.first.historySequence ?? 0;
        unawaited(
          service
              .loadRoomTail(roomId, beforeRoomSequence: 0, pageSize: limit)
              .then((tail) {
                if (tail.messages.isNotEmpty) {
                  _notifySenders(roomId, tail.messages);
                }
                return tail;
              })
              .catchError(
                (_) => const LiveRoomTailResult(
                  messages: <StoredMessageRecord>[],
                  hasOlder: false,
                  oldestSequence: 0,
                  newestSequence: 0,
                ),
              ),
        );
        return HistoryPage(
          messages: cachedMessages,
          hasMore: oldestSeq > 1,
          before: oldestSeq > 0 ? oldestSeq : null,
        );
      }
    }

    final tail = await service.loadRoomTail(
      roomId,
      beforeRoomSequence: before ?? 0,
      pageSize: limit,
    );
    if (tail.messages.isNotEmpty) {
      _notifySenders(roomId, tail.messages);
    }
    final messages = [
      for (final r in tail.messages) _toChatMessage(conversationId, r),
    ];
    if (messages.isNotEmpty) {
      final maxSeq = messages.last.historySequence ?? 0;
      if (maxSeq > (_localSeq[conversationId] ?? 0)) {
        _localSeq[conversationId] = maxSeq;
      }
      _recorded[conversationId] = messages;
    }
    return HistoryPage(
      messages: messages,
      hasMore: tail.hasOlder,
      before: tail.oldestSequence > 0 ? tail.oldestSequence : null,
    );
  }

  @override
  Future<HistoryPage> loadNewer(
    int conversationId, {
    required int after,
    int limit = 30,
  }) async {
    final list = _recorded[conversationId] ?? const <ChatMessage>[];
    final newer = list
        .where((m) => (m.historySequence ?? 0) > after)
        .take(limit)
        .toList();
    return HistoryPage(messages: newer, hasMore: false);
  }

  @override
  void dispose() {
    _recorded.clear();
  }

  static ChatMessage _toChatMessage(int slotId, StoredMessageRecord record) {
    final attachments = StoredMediaAttachment.decodeList(record.mediaJson);
    if (!record.isWithdrawn && attachments.isNotEmpty) {
      final imageAttachments = attachments
          .where((a) => a.kind == MessageKind.image)
          .toList(growable: false);
      if (imageAttachments.isNotEmpty &&
          attachments.first.kind == MessageKind.image) {
        final imageList = [
          for (final item in imageAttachments)
            ImageMessageData(
              width: (item.pixelWidth ?? 1200).clamp(1, 16384),
              height: (item.pixelHeight ?? 900).clamp(1, 16384),
              remoteMediaId: item.mediaId.rawValue,
              roomId: record.roomId.rawValue,
              messageId: record.messageId.rawValue,
              contentType: item.contentType,
              byteCount: item.byteCount,
              thumbHashBytes: item.thumbHashBytes,
            ),
        ];
        final rawText = record.textBody.trim();
        final isAutoSummary =
            rawText == '[图片]' ||
            rawText == '[图片×${imageList.length}]' ||
            rawText.isEmpty;
        return ChatMessage.image(
          id: record.messageId.rawValue,
          conversationId: slotId,
          timestamp: DateTime.fromMillisecondsSinceEpoch(record.createdAtMs),
          isMine: record.isMine,
          historySequence: record.sequence,
          replyToMessageId: record.replyToMessageId?.rawValue,
          isEdited: record.editedAtMs != null,
          isWithdrawn: record.isWithdrawn,
          senderUserId: record.senderUserId.rawValue.toUpperCase(),
          image: imageList.first,
          images: imageList,
          text: isAutoSummary ? '' : rawText,
        );
      }
      final first = attachments.first;
      if (first.kind == MessageKind.video) {
        return ChatMessage.video(
          id: record.messageId.rawValue,
          conversationId: slotId,
          timestamp: DateTime.fromMillisecondsSinceEpoch(record.createdAtMs),
          isMine: record.isMine,
          historySequence: record.sequence,
          replyToMessageId: record.replyToMessageId?.rawValue,
          isEdited: record.editedAtMs != null,
          isWithdrawn: record.isWithdrawn,
          senderUserId: record.senderUserId.rawValue.toUpperCase(),
          video: VideoMessageData(
            width: (first.pixelWidth ?? 1280).clamp(1, 16384),
            height: (first.pixelHeight ?? 720).clamp(1, 16384),
            remoteMediaId: first.mediaId.rawValue,
            roomId: record.roomId.rawValue,
            messageId: record.messageId.rawValue,
            contentType: first.contentType,
            byteCount: first.byteCount,
            durationMs: first.durationMs,
            thumbHashBytes: first.thumbHashBytes,
          ),
        );
      }
      if (first.kind == MessageKind.voice) {
        return ChatMessage.voice(
          id: record.messageId.rawValue,
          conversationId: slotId,
          timestamp: DateTime.fromMillisecondsSinceEpoch(record.createdAtMs),
          isMine: record.isMine,
          historySequence: record.sequence,
          replyToMessageId: record.replyToMessageId?.rawValue,
          isEdited: record.editedAtMs != null,
          isWithdrawn: record.isWithdrawn,
          senderUserId: record.senderUserId.rawValue.toUpperCase(),
          voice: VoiceMessageData(
            remoteMediaId: first.mediaId.rawValue,
            roomId: record.roomId.rawValue,
            messageId: record.messageId.rawValue,
            contentType: first.contentType,
            byteCount: first.byteCount,
            durationMs: first.durationMs,
          ),
        );
      }
      if (first.kind == MessageKind.file) {
        return ChatMessage.file(
          id: record.messageId.rawValue,
          conversationId: slotId,
          timestamp: DateTime.fromMillisecondsSinceEpoch(record.createdAtMs),
          isMine: record.isMine,
          historySequence: record.sequence,
          replyToMessageId: record.replyToMessageId?.rawValue,
          isEdited: record.editedAtMs != null,
          isWithdrawn: record.isWithdrawn,
          senderUserId: record.senderUserId.rawValue.toUpperCase(),
          file: FileMessageData(
            remoteMediaId: first.mediaId.rawValue,
            roomId: record.roomId.rawValue,
            messageId: record.messageId.rawValue,
            displayName: first.displayName.isNotEmpty ? first.displayName : '文件附件',
            contentType: first.contentType,
            byteCount: first.byteCount,
          ),
        );
      }
    }
    return ChatMessage(
      id: record.messageId.rawValue,
      conversationId: slotId,
      text: record.isWithdrawn ? '[消息已撤回]' : record.textBody,
      timestamp: DateTime.fromMillisecondsSinceEpoch(record.createdAtMs),
      isMine: record.isMine,
      historySequence: record.sequence,
      replyToMessageId: record.replyToMessageId?.rawValue,
      isEdited: record.editedAtMs != null && !record.isWithdrawn,
      isWithdrawn: record.isWithdrawn,
      senderUserId: record.senderUserId.rawValue.toUpperCase(),
    );
  }
}

final liveRuntimeProvider =
    NotifierProvider<LiveRuntimeNotifier, LiveSyncUiState>(
      LiveRuntimeNotifier.new,
    );

/// Drives real `IMServer` connection, SQLite WAL persistence, room hydration,
/// live incoming pushes, and real `MessageSendOperation` sends in authenticated mode.
class LiveRuntimeNotifier extends Notifier<LiveSyncUiState> {
  ImLiveSyncService? _service;
  SqliteImLocalStore? _localStore;
  ImMessageSearchService? _searchService;
  ImProfileService? _profileService;
  ImGroupAvatarService? _groupAvatarService;
  StreamSubscription<LocalProfileDisplaySnapshot>? _profileSub;
  StreamSubscription<LiveSyncEvent>? _eventSub;
  final Set<String> _deliveredMessageIds = <String>{};
  bool _starting = false;

  ImLiveSyncService? get service => _service;

  RoomId? roomIdForSlot(int slotId) => _localStore?.roomIdForSlot(slotId);

  int? slotForRoomId(RoomId roomId) => _localStore?.slotForRoomId(roomId);

  /// Queries the local SQLite FTS5 message index (global or room-scoped).
  List<SearchHit> searchMessages(
    String query, {
    int? slotId,
    MessageSearchContentFilter contentFilter = MessageSearchContentFilter.all,
    int limit = 50,
  }) {
    final store = _localStore;
    if (store == null) {
      return const <SearchHit>[];
    }
    final roomId = slotId != null ? store.roomIdForSlot(slotId) : null;
    return store.searchMessages(
      query.trim(),
      roomId: roomId,
      contentFilter: contentFilter,
      limit: limit,
    );
  }

  /// Paginated message search via [ImMessageSearchService] supporting scopes,
  /// content filters, filter-only queries, attachment filenames, and cursors.
  Future<MessageSearchPage> searchMessagePage({
    String query = '',
    int? slotId,
    MessageSearchContentFilter contentFilter = MessageSearchContentFilter.all,
    String? senderId,
    int limit = 30,
    MessageSearchCursor? cursor,
    bool previewHighlights = true,
  }) async {
    final searchService = _searchService;
    final store = _localStore;
    if (searchService == null || store == null) {
      return const MessageSearchPage(hits: <SearchHit>[]);
    }
    final trimmed = query.trim();
    if (trimmed.isEmpty &&
        contentFilter == MessageSearchContentFilter.all &&
        (senderId == null || senderId.isEmpty)) {
      return const MessageSearchPage(hits: <SearchHit>[]);
    }
    final MessageSearchScope scope;
    if (slotId != null) {
      final roomId = store.roomIdForSlot(slotId);
      if (roomId == null) {
        return const MessageSearchPage(hits: <SearchHit>[]);
      }
      scope = MessageSearchScope.room(roomId.rawValue);
    } else if (senderId != null && senderId.isNotEmpty) {
      scope = MessageSearchScope.sender(senderId);
    } else {
      scope = const MessageSearchScope.allMessages();
    }
    return searchService.search(
      MessageSearchRequest(
        query: trimmed,
        scope: scope,
        contentFilter: contentFilter,
        senderId: slotId != null ? senderId : null,
        limit: limit.clamp(1, 100),
        cursor: cursor,
        previewHighlights: previewHighlights,
      ),
    );
  }

  /// Rebuilds the local FTS5 search index from the authoritative SQLite store.
  Future<void> rebuildSearchIndex() async {
    await _searchService?.rebuildIndex();
  }

  String? peerUserIdForSlot(int slotId) {
    final service = _service;
    final roomId = _localStore?.roomIdForSlot(slotId);
    if (service == null || roomId == null) return null;
    return service.directPeerUserIds[roomId.rawValue]?.rawValue.toUpperCase();
  }

  /// Returns the direct-conversation slot ID for [userId] if one already exists locally.
  int? directSlotForUserId(String userId) {
    final store = _localStore;
    if (store == null || userId.isEmpty) return null;
    final targetUpper = userId.toUpperCase();
    for (final room in store.listRooms()) {
      if (room.kind != RoomKind.direct) continue;
      final peer =
          room.peerUserId ?? _service?.directPeerUserIds[room.roomId.rawValue];
      if (peer?.rawValue.toUpperCase() == targetUpper) {
        return room.slotId;
      }
    }
    return null;
  }

  /// Subscribes to online presence (direct rooms only) & typing events when opening a room,
  /// and prefetches group member & sender profiles/avatars for group chats.
  Future<void> subscribeRoomActivity(int slotId) async {
    final service = _service;
    final store = _localStore;
    final roomId = store?.roomIdForSlot(slotId);
    if (service == null || store == null || roomId == null) return;
    final isGroup = store
            .listRooms()
            .where((r) => r.slotId == slotId)
            .firstOrNull
            ?.kind ==
        RoomKind.group;
    if (isGroup) {
      unawaited(listRoomMembers(slotId));
      final recentRows = store.loadMessagesBefore(roomId: roomId, limit: 60);
      if (recentRows.isNotEmpty) {
        final senderIds = <String, UserId>{
          for (final r in recentRows)
            r.senderUserId.rawValue.toUpperCase(): r.senderUserId,
        }.values.toList(growable: false);
        unawaited(prefetchUserProfiles(senderIds, roomId: roomId));
      }
    }
    await Future.wait(<Future<void>>[
      if (!isGroup) service.subscribePresence(roomId),
      service.subscribeTyping(roomId),
    ]);
  }

  /// Releases presence & typing subscriptions when leaving a room.
  Future<void> unsubscribeRoomActivity(int slotId) async {
    final service = _service;
    final store = _localStore;
    final roomId = store?.roomIdForSlot(slotId);
    if (ref.mounted) {
      ref.read(roomPresenceProvider.notifier).clearSlot(slotId);
      ref.read(roomTypingProvider.notifier).clearSlot(slotId);
    }
    if (service == null || store == null || roomId == null) return;
    final isGroup = store
            .listRooms()
            .where((r) => r.slotId == slotId)
            .firstOrNull
            ?.kind ==
        RoomKind.group;
    await Future.wait(<Future<void>>[
      if (!isGroup) service.unsubscribePresence(roomId),
      service.unsubscribeTyping(roomId),
    ]);
  }

  /// Reports local typing state for [slotId].
  Future<void> reportTyping(int slotId, bool isTyping) async {
    final service = _service;
    final roomId = _localStore?.roomIdForSlot(slotId);
    if (service == null || roomId == null) return;
    await service.setTypingState(roomId, isTyping);
  }

  /// Syncs pin/mute state to `IMServer` for [slotId].
  Future<void> syncConversationState(
    int slotId, {
    required bool isPinned,
    required bool isMuted,
  }) async {
    final service = _service;
    final roomId = _localStore?.roomIdForSlot(slotId);
    if (service == null || roomId == null) return;
    await service.setConversationState(
      roomId,
      isPinned: isPinned,
      isMuted: isMuted,
    );
  }

  /// Loads live room members and prefetches their profile presentations.
  Future<List<LiveRoomMemberInfo>> listRoomMembers(int slotId) async {
    final service = _service;
    final roomId = _localStore?.roomIdForSlot(slotId);
    if (service == null || roomId == null) return const <LiveRoomMemberInfo>[];
    final members = await service.listRoomMembers(roomId);
    if (members.isNotEmpty) {
      unawaited(
        prefetchUserProfiles(
          members.map((m) => m.userId).toList(),
          roomId: roomId,
        ),
      );
    }
    return members;
  }

  /// Queries group members who have read [messageId] in [slotId].
  Future<List<UserId>> listReadReceiptReaders(
    int slotId,
    MessageId messageId,
  ) async {
    final service = _service;
    final roomId = _localStore?.roomIdForSlot(slotId);
    if (service == null || roomId == null) return const <UserId>[];
    final readers = await service.listReadReceiptReaders(
      roomId: roomId,
      messageId: messageId,
    );
    if (readers.isNotEmpty) {
      unawaited(prefetchUserProfiles(readers, roomId: roomId));
    }
    return readers;
  }

  /// Immediately persists and projects a social relationship mutation locally
  /// (optimistic update after accept/reject/remove) so Contacts & FriendRequests
  /// reflect the change instantly without waiting for the next sync push.
  void applyLocalRelationshipState(
    UserId targetUserId, {
    required String state,
    UserId? requestedByUserId,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _localStore?.upsertRelationship(
      targetUserId: targetUserId,
      state: state,
      requestedByUserId: requestedByUserId,
      updatedAtMs: nowMs,
    );
    if (ref.mounted) {
      ref.read(relationshipsProvider.notifier).upsert(
            LiveRelationshipRecord(
              targetUserId: targetUserId,
              state: state,
              requestedByUserId: requestedByUserId,
              updatedAtMs: nowMs,
            ),
          );
      ref.read(liveDirectoryRevisionProvider.notifier).bump();
    }
    if (state == 'accepted' || state == 'pending') {
      unawaited(
        prefetchUserProfiles(
          [targetUserId],
          context: const ProfileViewContext.relationship(),
          forceRefresh: true,
        ),
      );
    }
    unawaited(retrySync());
  }

  /// Immediately persists and projects a user block/unblock mutation locally.
  void applyLocalUserBlock(UserId targetUserId, {required bool isBlocked}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _localStore?.upsertUserBlock(
      targetUserId: targetUserId,
      isBlocked: isBlocked,
      updatedAtMs: nowMs,
    );
    if (ref.mounted) {
      ref
          .read(blockedUserIdsProvider.notifier)
          .setBlocked(targetUserId, isBlocked: isBlocked);
      ref.read(liveDirectoryRevisionProvider.notifier).bump();
    }
  }

  /// Opens a direct room with [targetUserId], syncs rooms, and selects it.
  Future<int?> openDirectRoomAndSelect(UserId targetUserId) async {
    final store = _localStore;
    if (store != null) {
      final targetUpper = targetUserId.rawValue.toUpperCase();
      for (final room in store.listRooms()) {
        if (room.kind == RoomKind.direct &&
            room.peerUserId?.rawValue.toUpperCase() == targetUpper) {
          if (ref.mounted) {
            ref.read(selectedConversationProvider.notifier).select(room.slotId);
          }
          return room.slotId;
        }
      }
    }
    final social = ref.read(imSocialOperationClientProvider);
    if (social == null) return null;
    final roomId = await social.openDirectRoom(targetUserId);
    await retrySync();
    if (roomId == null) return null;
    final slotId = _localStore?.slotForRoomId(roomId);
    if (slotId != null && ref.mounted) {
      ref.read(selectedConversationProvider.notifier).select(slotId);
    }
    return slotId;
  }

  /// Creates a group room with [title] and [memberUserIds], syncs rooms, and selects it.
  Future<int?> createGroupAndSelect({
    required String title,
    List<UserId> memberUserIds = const <UserId>[],
  }) async {
    final groupClient = ref.read(imGroupOperationClientProvider);
    if (groupClient == null) return null;
    final roomId = await groupClient.createGroup(
      title: title,
      memberUserIds: memberUserIds,
    );
    await retrySync();
    final slotId = _localStore?.slotForRoomId(roomId);
    if (slotId != null && ref.mounted) {
      ref.read(selectedConversationProvider.notifier).select(slotId);
    }
    return slotId;
  }

  ImProfileService? get profileService => _profileService;

  void applyContactRemark(UserId userId, String? remarkName) {
    _profileService?.applyContactRemark(userId, remarkName);
  }

  void applyGroupNickname({
    required RoomId roomId,
    required UserId userId,
    required String? groupNickname,
  }) {
    _profileService?.applyGroupNickname(
      roomId: roomId,
      userId: userId,
      groupNickname: groupNickname,
    );
  }

  void applyGroupAvatar(RoomId roomId, String? mediaId, {File? localFile}) {
    _groupAvatarService?.applyGroupAvatar(roomId, mediaId);
    final upper = roomId.rawValue.toUpperCase();
    if (!ref.mounted) return;
    if (localFile != null) {
      ref.read(groupAvatarFileCacheProvider.notifier).put(upper, localFile);
    } else if (mediaId == null) {
      ref.read(groupAvatarFileCacheProvider.notifier).remove(upper);
    }
  }

  Future<void> _restoreDiskCachedGroupAvatars(
    Map<String, LocalGroupAvatarDisplay> snapshot,
  ) async {
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null || !ref.mounted) return;
    final cache = ref.read(groupAvatarFileCacheProvider.notifier);
    for (final entry in snapshot.entries) {
      final mediaId = entry.value.avatarMediaId;
      if (mediaId == null || mediaId.isEmpty) continue;
      final file = mediaService.lookupCachedAvatarFile(
        'group_${entry.key}_$mediaId',
      );
      if (file != null && ref.mounted) {
        cache.put(entry.key, file);
      }
    }
  }

  Future<void> _prefetchGroupAvatars({bool forceRefresh = false}) async {
    final store = _localStore;
    final groupAvatarService = _groupAvatarService;
    if (store == null || groupAvatarService == null) return;
    final groupIds = <RoomId>[
      for (final room in store.listRooms())
        if (room.kind == RoomKind.group) room.roomId,
    ];
    if (groupIds.isEmpty) return;
    try {
      await groupAvatarService.ensureLoaded(
        groupIds,
        forceRefresh: forceRefresh,
      );
      if (!ref.mounted) return;
      final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
      if (mediaService == null || !ref.mounted) return;
      final snap = groupAvatarService.snapshot;
      for (final roomId in groupIds) {
        final upper = roomId.rawValue.toUpperCase();
        final mediaId = snap[upper]?.avatarMediaId;
        if (mediaId == null || mediaId.isEmpty) {
          if (ref.mounted) {
            ref.read(groupAvatarFileCacheProvider.notifier).remove(upper);
          }
          continue;
        }
        final plan = groupAvatarService.avatarPlanFor(roomId);
        if (plan == null) continue;
        final file = await mediaService.downloadAvatarToCache(
          cacheKey: 'group_${upper}_${plan.avatarMediaId}',
          url: plan.downloadUrl,
          headers: plan.headers,
        );
        if (file != null && ref.mounted) {
          ref.read(groupAvatarFileCacheProvider.notifier).put(upper, file);
        }
      }
    } catch (_) {
      // Best-effort group avatar prefetch.
    }
  }

  void applyOwnProfile({
    String? displayName,
    String? avatarMediaId,
    bool removeAvatar = false,
  }) {
    _profileService?.applyOwnProfile(
      displayName: displayName,
      avatarMediaId: avatarMediaId,
      removeAvatar: removeAvatar,
    );
  }

  Future<void> prefetchUserProfiles(
    List<UserId> userIds, {
    RoomId? roomId,
    ProfileViewContext? context,
    bool forceRefresh = false,
  }) async {
    final profileService = _profileService;
    if (profileService == null || userIds.isEmpty) return;
    final resolvedContext = context ??
        (roomId != null
            ? ProfileViewContext.room(roomId)
            : const ProfileViewContext.directConversation());
    final keys = <ProfileViewLookupKey>[
      for (final u in userIds)
        ProfileViewLookupKey(
          userId: u,
          context: resolvedContext,
        ),
    ];
    try {
      await profileService.ensureLoaded(keys, forceRefresh: forceRefresh);
      if (!ref.mounted) return;
      await _downloadAvatarPlansForUsers(userIds);
    } catch (_) {
      // Best-effort profile prefetch.
    }
  }

  Future<void> _downloadAvatarPlansForUsers(Iterable<UserId> userIds) async {
    final profileService = _profileService;
    if (profileService == null) return;
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null || !ref.mounted) return;
    final snap = profileService.snapshot;
    final currentCache = ref.read(avatarFileCacheProvider);
    for (final userId in userIds) {
      final upper = userId.rawValue.toUpperCase();
      final currentMediaId = snap.basics[upper]?.avatarMediaId;
      if (currentMediaId == null || currentMediaId.isEmpty) {
        if (ref.mounted) {
          ref.read(avatarFileCacheProvider.notifier).remove(upper);
        }
        continue;
      }
      final expectedKey = '${upper}_$currentMediaId';
      final existingFile = currentCache[upper];
      if (existingFile != null &&
          existingFile.path.endsWith('$expectedKey.jpg')) {
        continue;
      }
      final diskCached = mediaService.lookupCachedAvatarFile(expectedKey);
      if (diskCached != null) {
        if (ref.mounted) {
          ref.read(avatarFileCacheProvider.notifier).put(upper, diskCached);
        }
        continue;
      }
      final plan = profileService.avatarPlanFor(userId);
      if (plan == null) continue;
      final file = await mediaService.downloadAvatarToCache(
        cacheKey: '${upper}_${plan.avatarMediaId}',
        url: plan.downloadUrl,
        headers: plan.headers,
      );
      if (file != null && ref.mounted) {
        ref.read(avatarFileCacheProvider.notifier).put(upper, file);
      }
    }
  }

  /// Restores disk-cached avatars for all SQLite-persisted profiles on cold start.
  Future<void> _restoreDiskCachedAvatars(
    LocalProfileDisplaySnapshot snapshot,
  ) async {
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null || !ref.mounted) return;
    final cacheNotifier = ref.read(avatarFileCacheProvider.notifier);
    for (final entry in snapshot.basics.entries) {
      final mediaId = entry.value.avatarMediaId;
      if (mediaId == null || mediaId.isEmpty) continue;
      final file = mediaService.lookupCachedAvatarFile(
        '${entry.key}_$mediaId',
      );
      if (file != null && ref.mounted) {
        cacheNotifier.put(entry.key, file);
      }
    }
  }

  void _publishProfileSnapshot(LocalProfileDisplaySnapshot snapshot) {
    final profileService = _profileService;
    if (!ref.mounted || profileService == null) return;
    ref.read(profileSnapshotProvider.notifier).update(snapshot);
    ref
        .read(userPresentationCacheProvider.notifier)
        .syncFromProfileService(profileService);
    _projectDirectRoomTitlesFromProfileAuthority(snapshot);
  }

  /// Projects direct-room display titles into the in-memory `ChatEngine`
  /// directly from `LocalProfileDisplaySnapshot` (never copying strings back
  /// into SQLite `rooms.title`, keeping `ImProfileService` as Single Source of Truth).
  void _projectDirectRoomTitlesFromProfileAuthority(
    LocalProfileDisplaySnapshot snapshot,
  ) {
    final store = _localStore;
    final service = _service;
    if (store == null || !ref.mounted) return;
    final engine = ref.read(engineProvider);
    if (engine.conversationCount == 0) return;
    final existingById = <int, Conversation>{
      for (var i = 0; i < engine.conversationCount; i++)
        engine.conversationAt(i).id: engine.conversationAt(i),
    };
    var updatedAny = false;
    for (final room in store.listRooms()) {
      if (room.kind != RoomKind.direct) continue;
      final current = existingById[room.slotId];
      if (current == null) continue;
      final peerId =
          room.peerUserId ?? service?.directPeerUserIds[room.roomId.rawValue];
      if (peerId == null) continue;
      final key = ProfileViewLookupKey(
        userId: peerId,
        context: const ProfileViewContext.directConversation(),
      );
      final resolvedName = snapshot.displayNameFor(key)?.trim();
      if (resolvedName == null || resolvedName.isEmpty) continue;
      final basic = snapshot.basics[peerId.rawValue.toUpperCase()];
      final remark = basic?.remarkName ?? '';
      if (current.name == resolvedName && current.remark == remark) continue;
      engine.upsertExternalConversation(
        Conversation(
          id: room.slotId,
          name: resolvedName,
          remark: remark,
          preview: room.lastPreview.isEmpty ? '暂无消息' : room.lastPreview,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(room.updatedAtMs),
          unread: room.unreadCount,
          pinned: room.pinned,
          muted: room.muted,
          isGroup: false,
          sequence: room.lastSequence,
        ),
      );
      updatedAny = true;
    }
    if (updatedAny && ref.mounted) {
      final changed = engine.takeChangedConversationIds();
      if (changed.isNotEmpty) {
        ref.read(conversationListProvider.notifier).refresh(changed);
        ref.read(liveDirectoryRevisionProvider.notifier).bump();
      }
    }
  }

  @override
  LiveSyncUiState build() {
    ref.onDispose(() {
      unawaited(_teardown());
    });
    return const LiveSyncUiState();
  }

  Future<void> start() async {
    if (_starting || _service != null) {
      return;
    }
    final sessionController = ref.read(imSessionControllerProvider);
    final session = sessionController.state.session;
    if (session == null) {
      return;
    }
    final authRepo = ref.read(imAuthRepositoryProvider);
    if (authRepo is! HttpImAuthRepository) {
      return;
    }

    _starting = true;
    state = const LiveSyncUiState(
      connectionState: ImConnectionState.connecting,
      isSyncing: true,
    );

    try {
      final scopeId = session.identity.userId.rawValue;
      String dbPath = ':memory:';
      String searchPath = ':memory:';
      try {
        final dir = await getApplicationSupportDirectory();
        final dbDir = Directory('${dir.path}${Platform.pathSeparator}im_db');
        await dbDir.create(recursive: true);
        dbPath = '${dbDir.path}${Platform.pathSeparator}$scopeId.sqlite';
        searchPath =
            '${dbDir.path}${Platform.pathSeparator}${scopeId}_search.sqlite';
      } catch (_) {
        // Fallback to in-memory SQLite in headless tests.
      }

      final store = SqliteImLocalStore.open(
        databasePath: dbPath,
        searchIndexPath: searchPath,
        accountScopeId: scopeId,
      );
      _localStore = store;
      _searchService = ImMessageSearchService(store);
      final profileService = ImProfileService(
        selfUserId: session.identity.userId,
        store: store,
        client: ref.read(imProfilePresentationClientProvider),
      );
      _profileService = profileService;
      _profileSub = profileService.updates.listen(_publishProfileSnapshot);
      final groupAvatarService = ImGroupAvatarService(
        store: store,
        client: ref.read(imGroupAvatarClientProvider),
      );
      _groupAvatarService = groupAvatarService;
      // Immediately publish cold-start SQLite persisted profiles, social
      // relationships, blocks, favorites & disk avatars before network sync.
      _restorePersistedSocialState(store);
      _publishProfileSnapshot(profileService.snapshot);
      unawaited(_restoreDiskCachedAvatars(profileService.snapshot));
      unawaited(_restoreDiskCachedGroupAvatars(groupAvatarService.snapshot));

      final liveService = ImLiveSyncService(
        environment: session.environment,
        credentialStore: ref.read(imSecureCredentialStoreProvider),
        authRepository: authRepo,
        localStore: store,
        realtimeClient: ref.read(imRealtimeClientProvider),
      );
      _service = liveService;
      _eventSub = liveService.events.listen(_handleEvent);
      await liveService.start();
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: ImConnectionState.disconnected,
          isSyncing: false,
          error: error.toString(),
        );
      }
    } finally {
      _starting = false;
    }
  }

  Future<void> retrySync() async {
    if (_service == null) {
      await start();
    } else {
      await _service!.connectAndSync();
    }
  }

  Future<void> onAppResumed() async {
    if (!ref.mounted) return;
    final session = ref.read(imSessionControllerProvider).state.session;
    if (session == null) return;
    try {
      await retrySync();
    } catch (_) {
      // Still attempt foreground profile, room & call reconciliation below.
    }
    if (!ref.mounted) return;
    // 1. Force-refresh own profile, direct peer avatars, and group avatars
    //    (bypasses 5-min TTL so changes made on iOS/another device appear immediately).
    unawaited(_prefetchDirectAvatarsAndNames(forceRefresh: true));
    unawaited(_prefetchGroupAvatars(forceRefresh: true));
    // 2. Reconcile currently open conversation (presence, typing, tail messages, group member avatars).
    final activeSlot = ref.read(selectedConversationProvider);
    if (activeSlot != null) {
      unawaited(subscribeRoomActivity(activeSlot));
      final store = _localStore;
      final roomId = store?.roomIdForSlot(activeSlot);
      if (roomId != null && store != null) {
        unawaited(_service?.loadRoomTail(roomId));
        final roomRecord = store
            .listRooms()
            .where((r) => r.slotId == activeSlot)
            .firstOrNull;
        if (roomRecord?.kind == RoomKind.group) {
          unawaited(() async {
            final members = await listRoomMembers(activeSlot);
            if (!ref.mounted || members.isEmpty) return;
            await prefetchUserProfiles(
              [for (final m in members) m.userId],
              roomId: roomId,
              forceRefresh: true,
            );
          }());
        }
      }
    }
    // 3. Reconcile active WebRTC call state in case peer answered/rejected while backgrounded.
    try {
      await ref.read(imCallStateMachineProvider).syncActiveCallAfterReconnect();
    } catch (_) {
      // Non-fatal if call sync fails while reconnecting.
    }
  }

  void _restorePersistedSocialState(SqliteImLocalStore store) {
    if (!ref.mounted) return;
    final storedRels = store.loadRelationships();
    final relNotifier = ref.read(relationshipsProvider.notifier);
    final userIdsToPrefetch = <UserId>[];
    for (final rel in storedRels) {
      relNotifier.upsert(
        LiveRelationshipRecord(
          targetUserId: rel.targetUserId,
          state: rel.state,
          requestedByUserId: rel.requestedByUserId,
          updatedAtMs: rel.updatedAtMs,
        ),
      );
      if (rel.state == 'accepted' || rel.state == 'pending') {
        userIdsToPrefetch.add(rel.targetUserId);
      }
    }

    final blockedNotifier = ref.read(blockedUserIdsProvider.notifier);
    for (final blockedId in store.loadBlockedUserIds()) {
      blockedNotifier.setBlocked(UserId(blockedId), isBlocked: true);
    }

    final favNotifier = ref.read(favoritesProvider.notifier);
    for (final fav in store.loadFavorites()) {
      favNotifier.apply(
        fav.favoriteId,
        LiveFavoriteRecord(
          favoriteId: fav.favoriteId,
          sourceRoomId: fav.sourceRoomId,
          sourceMessageId: fav.sourceMessageId,
          senderName: '',
          sourceName: '',
          text: fav.previewText,
          attachmentCount: 0,
          savedAtMs: fav.createdAtMs,
        ),
      );
    }

    if (storedRels.isNotEmpty) {
      ref.read(liveDirectoryRevisionProvider.notifier).bump();
    }
    if (userIdsToPrefetch.isNotEmpty) {
      unawaited(
        prefetchUserProfiles(
          userIdsToPrefetch,
          context: const ProfileViewContext.relationship(),
        ),
      );
    }
  }

  Future<void> stop() async {
    await _teardown();
    _deliveredMessageIds.clear();
    if (ref.mounted) {
      ref.read(roomReadReceiptProvider.notifier).clear();
      ref.read(relationshipsProvider.notifier).clear();
      ref.read(blockedUserIdsProvider.notifier).clear();
      ref.read(favoritesProvider.notifier).clear();
      ref.read(profileSnapshotProvider.notifier).clear();
      ref.read(userPresentationCacheProvider.notifier).clear();
      ref.read(avatarFileCacheProvider.notifier).clear();
      ref.read(groupAvatarFileCacheProvider.notifier).clear();
      state = const LiveSyncUiState();
    }
  }

  Future<void> sendText(
    int slotId,
    String text, {
    String? replyToMessageId,
    List<UserId> mentionUserIds = const <UserId>[],
  }) async {
    final service = _service;
    final store = _localStore;
    if (service == null || store == null) {
      return;
    }
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) {
      return;
    }
    try {
      final confirmed = await service.sendTextMessage(
        roomId: roomId,
        text: text,
        mentionUserIds: mentionUserIds,
        replyToMessageId: replyToMessageId != null
            ? MessageId(replyToMessageId)
            : null,
      );
      if (!ref.mounted) return;
      if (_deliveredMessageIds.add(confirmed.messageId.rawValue)) {
        ref.read(messageActionsProvider).receive(
          LiveHistoryRepository._toChatMessage(slotId, confirmed),
        );
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '发送失败：$error',
        );
      }
    }
  }

  /// Uploads a single local photo and sends it as a media `MessageSendOperation`.
  Future<void> sendImageFile({
    required int slotId,
    required File file,
    required int width,
    required int height,
    String text = '',
    String? replyToMessageId,
    List<UserId> mentionUserIds = const <UserId>[],
  }) => sendImageFiles(
    slotId: slotId,
    items: [(file: file, width: width, height: height)],
    text: text,
    replyToMessageId: replyToMessageId,
    mentionUserIds: mentionUserIds,
  );

  /// Uploads 1..10 local photos (computing ThumbHash + 320px/1280px previews
  /// for each with bounded concurrency) and sends them packed inside ONE single
  /// `MessageSendOperation` aligned with iOS (`MessageCommandLimits.maxMediaAttachments`).
  Future<void> sendImageFiles({
    required int slotId,
    required List<({File file, int width, int height})> items,
    String text = '',
    String? replyToMessageId,
    List<UserId> mentionUserIds = const <UserId>[],
  }) async {
    if (items.isEmpty) return;
    final service = _service;
    final store = _localStore;
    if (service == null || store == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null) return;

    final capped = items.length > 10 ? items.sublist(0, 10) : items;
    try {
      // Upload with bounded concurrency (max 3 in flight) while preserving exact selection order.
      final results = List<({MediaId mediaId, StoredMediaAttachment attachment})?>.filled(
        capped.length,
        null,
      );
      var nextIndex = 0;
      Future<void> worker() async {
        while (true) {
          final index = nextIndex++;
          if (index >= capped.length) return;
          final entry = capped[index];
          final file = entry.file;
          final bytes = await file.readAsBytes();
          final lowerPath = file.path.toLowerCase();
          final contentType = lowerPath.endsWith('.gif')
              ? 'image/gif'
              : (lowerPath.endsWith('.png')
                    ? 'image/png'
                    : (lowerPath.endsWith('.webp') ? 'image/webp' : 'image/jpeg'));
          final fileName = file.uri.pathSegments.isNotEmpty
              ? file.uri.pathSegments.last
              : 'photo_${index + 1}.jpg';
          final thumbHash = await _computeThumbHash(bytes);
          final previews = await Isolate.run(() => _generateImagePreviews(bytes));
          final resolvedWidth = previews?.originalWidth ?? entry.width;
          final resolvedHeight = previews?.originalHeight ?? entry.height;

          final mediaId = await mediaService.uploadAttachment(
            roomId: roomId,
            bytes: bytes,
            contentType: contentType,
            displayName: fileName,
            pixelWidth: resolvedWidth,
            pixelHeight: resolvedHeight,
            thumbHash: thumbHash,
            previewThumbnailJpeg: previews?.thumbnail320,
            previewPosterJpeg: previews?.poster1280,
          );
          results[index] = (
            mediaId: mediaId,
            attachment: StoredMediaAttachment(
              mediaId: mediaId,
              kind: MessageKind.image,
              contentType: contentType,
              byteCount: bytes.length,
              displayName: fileName,
              pixelWidth: resolvedWidth,
              pixelHeight: resolvedHeight,
              thumbHashBase64:
                  thumbHash != null ? base64Encode(thumbHash) : null,
            ),
          );
        }
      }

      final workerCount = capped.length < 3 ? capped.length : 3;
      await Future.wait([for (var w = 0; w < workerCount; w++) worker()]);

      final uploaded = results
          .whereType<({MediaId mediaId, StoredMediaAttachment attachment})>()
          .toList(growable: false);
      if (uploaded.isEmpty) return;

      final confirmed = await service.sendMessage(
        roomId: roomId,
        text: text.trim(),
        mediaIds: [for (final u in uploaded) u.mediaId],
        replyToMessageId: replyToMessageId != null
            ? MessageId(replyToMessageId)
            : null,
        mentionUserIds: mentionUserIds,
        mediaJson: StoredMediaAttachment.encodeList([
          for (final u in uploaded) u.attachment,
        ]),
        kind: MessageKind.image,
      );
      if (!ref.mounted) return;
      if (_deliveredMessageIds.add(confirmed.messageId.rawValue)) {
        ref.read(messageActionsProvider).receive(
          LiveHistoryRepository._toChatMessage(slotId, confirmed),
        );
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '图片发送失败：$error',
        );
      }
    }
  }

  /// Uploads a real video file via `/api/resource-uploads` and sends it as a
  /// `MessageSendOperation` with `mediaIds`.
  Future<void> sendVideoFile({
    required int slotId,
    required String filePath,
    String? replyToMessageId,
  }) async {
    final service = _service;
    final store = _localStore;
    if (service == null || store == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null) return;

    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();
      final fileName = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : 'video.mp4';
      final lower = fileName.toLowerCase();
      final contentType =
          lower.endsWith('.mov') ? 'video/quicktime' : 'video/mp4';
      final mediaId = await mediaService.uploadAttachment(
        roomId: roomId,
        bytes: bytes,
        contentType: contentType,
        displayName: fileName,
      );
      final sent = await service.sendMessage(
        roomId: roomId,
        text: '',
        mediaIds: <MediaId>[mediaId],
        replyToMessageId: replyToMessageId != null
            ? MessageId(replyToMessageId)
            : null,
      );
      if (_deliveredMessageIds.add(sent.messageId.rawValue)) {
        final stored = StoredMessageRecord(
          messageId: sent.messageId,
          roomId: sent.roomId,
          sequence: sent.sequence,
          senderUserId: sent.senderUserId,
          kind: MessageKind.video,
          textBody: '[视频]',
          mediaJson: StoredMediaAttachment.encodeList([
            StoredMediaAttachment(
              mediaId: mediaId,
              kind: MessageKind.video,
              contentType: contentType,
              byteCount: bytes.length,
              displayName: fileName,
            ),
          ]),
          replyToMessageId: sent.replyToMessageId,
          isMine: true,
          createdAtMs: sent.createdAtMs,
        );
        store.upsertMessages(<StoredMessageRecord>[stored]);
        ref
            .read(messageActionsProvider)
            .receive(LiveHistoryRepository._toChatMessage(slotId, stored));
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '视频发送失败：$error',
        );
      }
    }
  }

  /// Uploads a document/file attachment and sends it as a `MessageSendOperation`.
  Future<void> sendDocumentFile({
    required int slotId,
    required String filePath,
    required String fileName,
    String? replyToMessageId,
  }) async {
    final service = _service;
    final store = _localStore;
    if (service == null || store == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null) return;

    try {
      final bytes = await File(filePath).readAsBytes();
      final lower = fileName.toLowerCase();
      final contentType = lower.endsWith('.pdf')
          ? 'application/pdf'
          : lower.endsWith('.txt')
          ? 'text/plain'
          : lower.endsWith('.zip')
          ? 'application/zip'
          : 'application/octet-stream';
      final mediaId = await mediaService.uploadAttachment(
        roomId: roomId,
        bytes: bytes,
        contentType: contentType,
        displayName: fileName,
      );
      final sent = await service.sendMessage(
        roomId: roomId,
        text: '[文件] $fileName',
        mediaIds: <MediaId>[mediaId],
        kind: MessageKind.file,
        replyToMessageId: replyToMessageId != null
            ? MessageId(replyToMessageId)
            : null,
      );
      if (ref.mounted && _deliveredMessageIds.add(sent.messageId.rawValue)) {
        final stored = StoredMessageRecord(
          messageId: sent.messageId,
          roomId: sent.roomId,
          sequence: sent.sequence,
          senderUserId: sent.senderUserId,
          kind: MessageKind.file,
          textBody: '[文件] $fileName',
          mediaJson: StoredMediaAttachment.encodeList([
            StoredMediaAttachment(
              mediaId: mediaId,
              kind: MessageKind.file,
              contentType: contentType,
              byteCount: bytes.length,
              displayName: fileName,
            ),
          ]),
          replyToMessageId: sent.replyToMessageId,
          isMine: true,
          createdAtMs: sent.createdAtMs,
        );
        store.upsertMessages(<StoredMessageRecord>[stored]);
        ref
            .read(messageActionsProvider)
            .receive(LiveHistoryRepository._toChatMessage(slotId, stored));
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '文件发送失败：$error',
        );
      }
    }
  }

  /// Uploads an AAC/M4A voice recording and sends it as a `MessageSendOperation`.
  Future<void> sendVoiceFile({
    required int slotId,
    required String filePath,
    required int durationMs,
    String? replyToMessageId,
  }) async {
    final service = _service;
    final store = _localStore;
    if (service == null || store == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
    if (mediaService == null) return;

    try {
      final bytes = await File(filePath).readAsBytes();
      final mediaId = await mediaService.uploadAttachment(
        roomId: roomId,
        bytes: bytes,
        contentType: 'audio/mp4',
        displayName: 'voice.m4a',
        durationMs: durationMs,
      );
      final sent = await service.sendMessage(
        roomId: roomId,
        text: '',
        mediaIds: <MediaId>[mediaId],
        replyToMessageId: replyToMessageId != null
            ? MessageId(replyToMessageId)
            : null,
      );
      if (_deliveredMessageIds.add(sent.messageId.rawValue)) {
        final stored = StoredMessageRecord(
          messageId: sent.messageId,
          roomId: sent.roomId,
          sequence: sent.sequence,
          senderUserId: sent.senderUserId,
          kind: MessageKind.voice,
          textBody: '[语音]',
          mediaJson: StoredMediaAttachment.encodeList([
            StoredMediaAttachment(
              mediaId: mediaId,
              kind: MessageKind.voice,
              contentType: 'audio/mp4',
              byteCount: bytes.length,
              displayName: 'voice.m4a',
              durationMs: durationMs,
            ),
          ]),
          replyToMessageId: sent.replyToMessageId,
          isMine: true,
          createdAtMs: sent.createdAtMs,
        );
        store.upsertMessages(<StoredMessageRecord>[stored]);
        ref
            .read(messageActionsProvider)
            .receive(LiveHistoryRepository._toChatMessage(slotId, stored));
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '语音发送失败：$error',
        );
      }
    }
  }

  Future<void> editMessage({
    required int slotId,
    required ChatMessage target,
    required String newText,
  }) async {
    final store = _localStore;
    final client = ref.read(imMessageMutationClientProvider);
    if (store == null || client == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    final trimmed = newText.trim();
    if (trimmed.isEmpty || trimmed == target.text) return;
    try {
      await client.editMessage(
        roomId: roomId,
        messageId: MessageId(target.id),
        expectedMessageRevision: 1,
        text: trimmed,
      );
      final updated = store.updateMessageText(
        messageId: MessageId(target.id),
        newText: trimmed,
        editedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      if (updated != null && ref.mounted) {
        ref
            .read(chatSessionsProvider)
            .lookup(slotId)
            ?.replaceMessage(LiveHistoryRepository._toChatMessage(slotId, updated));
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '编辑失败：$error',
        );
      }
    }
  }

  Future<void> withdrawMessage({
    required int slotId,
    required ChatMessage target,
  }) async {
    final store = _localStore;
    final client = ref.read(imMessageMutationClientProvider);
    if (store == null || client == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    try {
      await client.withdrawMessage(
        roomId: roomId,
        messageId: MessageId(target.id),
        expectedMessageRevision: 1,
      );
      final updated = store.markMessageWithdrawn(
        messageId: MessageId(target.id),
        withdrawnAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      if (updated != null && ref.mounted) {
        ref
            .read(chatSessionsProvider)
            .lookup(slotId)
            ?.replaceMessage(LiveHistoryRepository._toChatMessage(slotId, updated));
      }
    } catch (error) {
      if (ref.mounted) {
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: state.roomCount,
          error: '撤回失败：$error',
        );
      }
    }
  }

  Future<void> markRoomRead(int slotId) async {
    final service = _service;
    final store = _localStore;
    if (service == null || store == null) return;
    final roomId = store.roomIdForSlot(slotId);
    if (roomId == null) return;
    final room = store.getRoom(roomId);
    final seq = room?.lastSequence ?? 0;
    if (seq > 0) {
      await service.recordReadReceipt(
        roomId: roomId,
        readThroughRoomSequence: seq,
      );
    }
  }

  Future<void> _prefetchDirectAvatarsAndNames({bool forceRefresh = false}) async {
    final service = _service;
    final profileService = _profileService;
    if (service == null || profileService == null) return;
    final myUserId = ref
        .read(imSessionControllerProvider)
        .state
        .session
        ?.identity
        .userId;
    final myUpper = myUserId?.rawValue.toUpperCase();
    final peerIds = <UserId>[
      for (final u in service.directPeerUserIds.values)
        if (u.rawValue.toUpperCase() != myUpper) u,
    ];
    final keys = <ProfileViewLookupKey>[
      if (myUserId != null)
        ProfileViewLookupKey(
          userId: myUserId,
          context: const ProfileViewContext.relationship(),
        ),
      for (final peerId in peerIds)
        ProfileViewLookupKey(
          userId: peerId,
          context: const ProfileViewContext.directConversation(),
        ),
    ];
    if (keys.isEmpty) return;
    try {
      await profileService.ensureLoaded(keys, forceRefresh: forceRefresh);
      if (!ref.mounted) return;
      _projectDirectRoomTitlesFromProfileAuthority(profileService.snapshot);
      await _downloadAvatarPlansForUsers([
        ?myUserId,
        ...peerIds,
      ]);
    } catch (_) {
      // Best-effort avatar/name prefetch.
    }
  }

  static ({
    Uint8List thumbnail320,
    Uint8List poster1280,
    int originalWidth,
    int originalHeight,
  })? _generateImagePreviews(Uint8List sourceBytes) {
    try {
      final decoded = img.decodeImage(sourceBytes);
      if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
        return null;
      }
      final oriented = img.bakeOrientation(decoded);
      final origW = oriented.width;
      final origH = oriented.height;
      final origEdge = origW > origH ? origW : origH;

      img.Image scaleToMaxEdge(img.Image src, int maxEdge) {
        final edge = src.width > src.height ? src.width : src.height;
        if (edge <= maxEdge) return src;
        if (src.width >= src.height) {
          final targetH = ((src.height * maxEdge) / src.width).round().clamp(
            1,
            maxEdge,
          );
          return img.copyResize(
            src,
            width: maxEdge,
            height: targetH,
            interpolation: img.Interpolation.average,
          );
        } else {
          final targetW = ((src.width * maxEdge) / src.height).round().clamp(
            1,
            maxEdge,
          );
          return img.copyResize(
            src,
            width: targetW,
            height: maxEdge,
            interpolation: img.Interpolation.average,
          );
        }
      }

      Uint8List encodeBoundedJpeg(img.Image image, int maxBytes, int startQ) {
        final first = Uint8List.fromList(img.encodeJpg(image, quality: startQ));
        if (first.length <= maxBytes) return first;
        final candidates = <int>[
          for (var q = 25; q < startQ; q += 10) q,
        ];
        if (candidates.isEmpty) return first;
        var low = 0;
        var high = candidates.length - 1;
        Uint8List? best;
        while (low <= high) {
          final mid = (low + high) ~/ 2;
          final encoded = Uint8List.fromList(
            img.encodeJpg(image, quality: candidates[mid]),
          );
          if (encoded.length <= maxBytes) {
            best = encoded;
            low = mid + 1;
          } else {
            high = mid - 1;
          }
        }
        return best ?? Uint8List.fromList(img.encodeJpg(image, quality: 25));
      }

      final posterImg = scaleToMaxEdge(oriented, 1280);
      final thumbImg = scaleToMaxEdge(posterImg, 320);
      final poster1280 = encodeBoundedJpeg(posterImg, 256 * 1024, 84);
      final thumbnail320 = encodeBoundedJpeg(thumbImg, 64 * 1024, 80);
      if (poster1280.length > 256 * 1024 ||
          thumbnail320.length > 64 * 1024 ||
          origEdge <= 0) {
        return null;
      }
      return (
        thumbnail320: thumbnail320,
        poster1280: poster1280,
        originalWidth: origW,
        originalHeight: origH,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _computeThumbHash(Uint8List imageBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        imageBytes,
        targetWidth: 64,
      );
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final byteData = await img.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final w = img.width;
      final h = img.height;
      img.dispose();
      codec.dispose();
      if (byteData == null || w <= 0 || h <= 0 || w > 100 || h > 100) {
        return null;
      }
      final composited = ThumbHash.compositeOverWhite(
        byteData.buffer.asUint8List(),
      );
      return ThumbHash.rgbaToThumbHash(w, h, composited);
    } catch (_) {
      return null;
    }
  }

  void _handleEvent(LiveSyncEvent event) {
    if (!ref.mounted) return;
    switch (event) {
      case LiveRoomsUpdatedEvent(:final rooms):
        final engine = ref.read(engineProvider);
        final profileSnap = _profileService?.snapshot;
        for (final room in rooms) {
          var displayName = room.title;
          var remark = room.remark;
          if (room.kind == RoomKind.direct && profileSnap != null) {
            final peerId =
                room.peerUserId ??
                _service?.directPeerUserIds[room.roomId.rawValue];
            if (peerId != null) {
              final resolved = profileSnap
                  .displayNameFor(
                    ProfileViewLookupKey(
                      userId: peerId,
                      context: const ProfileViewContext.directConversation(),
                    ),
                  )
                  ?.trim();
              if (resolved != null && resolved.isNotEmpty) {
                displayName = resolved;
              }
              final persistedRemark =
                  profileSnap.basics[peerId.rawValue.toUpperCase()]?.remarkName;
              if (persistedRemark != null) {
                remark = persistedRemark;
              }
            }
          }
          engine.upsertExternalConversation(
            Conversation(
              id: room.slotId,
              name: displayName,
              remark: remark,
              preview: room.lastPreview.isEmpty ? '暂无消息' : room.lastPreview,
              updatedAt: DateTime.fromMillisecondsSinceEpoch(room.updatedAtMs),
              unread: room.unreadCount,
              pinned: room.pinned,
              muted: room.muted,
              isGroup: room.kind.name == 'group',
              sequence: room.lastSequence,
            ),
          );
        }
        final changed = engine.takeChangedConversationIds();
        if (changed.isNotEmpty) {
          ref.read(conversationListProvider.notifier).refresh(changed);
          ref.invalidate(totalConversationCountProvider);
          ref.read(liveDirectoryRevisionProvider.notifier).bump();
        }
        state = LiveSyncUiState(
          connectionState: state.connectionState,
          isSyncing: false,
          roomCount: rooms.length,
          error: state.error,
        );
        unawaited(_prefetchDirectAvatarsAndNames());
        unawaited(_prefetchGroupAvatars());
      case LiveMessageReceivedEvent(:final slotId, :final message):
        if (_deliveredMessageIds.add(message.messageId.rawValue)) {
          ref.read(messageActionsProvider).receive(
            LiveHistoryRepository._toChatMessage(slotId, message),
          );
          unawaited(
            prefetchUserProfiles(
              [message.senderUserId],
              roomId: message.roomId,
            ),
          );
          if (ref.read(selectedConversationProvider) == slotId &&
              !message.isMine) {
            unawaited(markRoomRead(slotId));
          }
        }
      case LiveMessageUpdatedEvent(:final slotId, :final message):
        ref
            .read(chatSessionsProvider)
            .lookup(slotId)
            ?.replaceMessage(LiveHistoryRepository._toChatMessage(slotId, message));
        unawaited(
          prefetchUserProfiles(
            [message.senderUserId],
            roomId: message.roomId,
          ),
        );
      case LiveReadReceiptEvent(:final roomId, :final readThroughSequence):
        final slotId = _localStore?.slotForRoomId(roomId);
        if (slotId != null) {
          ref
              .read(roomReadReceiptProvider.notifier)
              .recordPeerRead(slotId, readThroughSequence);
        }
      case LiveRelationshipEvent(:final record):
        ref.read(relationshipsProvider.notifier).upsert(record);
        ref.read(liveDirectoryRevisionProvider.notifier).bump();
        if (record.state == 'accepted' || record.state == 'pending') {
          unawaited(
            prefetchUserProfiles(
              [record.targetUserId],
              context: const ProfileViewContext.relationship(),
              forceRefresh: true,
            ),
          );
        }
      case LiveUserBlockEvent(:final targetUserId, :final isBlocked):
        ref
            .read(blockedUserIdsProvider.notifier)
            .setBlocked(targetUserId, isBlocked: isBlocked);
        ref.read(liveDirectoryRevisionProvider.notifier).bump();
      case LiveFavoriteEvent(:final favoriteId, :final record):
        ref.read(favoritesProvider.notifier).apply(favoriteId, record);
      case LiveContactAliasInvalidatedEvent(:final targetUserId):
        unawaited(
          prefetchUserProfiles(
            [targetUserId],
            context: const ProfileViewContext.relationship(),
            forceRefresh: true,
          ),
        );
      case LiveRoomAnnouncementEvent(:final roomId, :final body):
        final slotId = _localStore?.slotForRoomId(roomId);
        if (slotId != null) {
          ref
              .read(roomAnnouncementProvider.notifier)
              .setAnnouncement(slotId, body);
        }
      case LiveRoomPinnedMessageEvent(
        :final roomId,
        :final messageId,
        :final isPinned,
      ):
        final slotId = _localStore?.slotForRoomId(roomId);
        if (slotId != null) {
          ref
              .read(roomPinnedMessageProvider.notifier)
              .setPinned(slotId, messageId.rawValue, isPinned: isPinned);
        }
      case LivePresenceEvent(
        :final roomId,
        :final isOnline,
        :final expiresAtMs,
      ):
        final slotId = _localStore?.slotForRoomId(roomId);
        if (slotId != null) {
          ref
              .read(roomPresenceProvider.notifier)
              .setOnline(slotId, isOnline, expiresAtMs: expiresAtMs);
        }
      case LiveTypingEvent(
        :final roomId,
        :final userId,
        :final isTyping,
        :final expiresAtMs,
      ):
        final myId = ref
            .read(imSessionControllerProvider)
            .state
            .session
            ?.identity
            .userId;
        if (myId != null && userId == myId) return;
        final slotId = _localStore?.slotForRoomId(roomId);
        if (slotId != null) {
          ref
              .read(roomTypingProvider.notifier)
              .applyTyping(
                slotId,
                userId.rawValue,
                isTyping: isTyping,
                expiresAtMs: expiresAtMs,
              );
        }
      case LiveSyncStatusEvent(
        :final connectionState,
        :final isSyncing,
        :final errorMessage,
      ):
        final previousState = state.connectionState;
        state = LiveSyncUiState(
          connectionState: connectionState,
          isSyncing: isSyncing,
          roomCount: state.roomCount,
          error: errorMessage,
        );
        if (connectionState == ImConnectionState.disconnected) {
          ref.read(roomPresenceProvider.notifier).clear();
          ref.read(roomTypingProvider.notifier).clear();
        } else if (connectionState == ImConnectionState.connected &&
            previousState != ImConnectionState.connected) {
          final activeSlot = ref.read(selectedConversationProvider);
          if (activeSlot != null) {
            unawaited(subscribeRoomActivity(activeSlot));
          }
        }
    }
  }

  Future<void> _teardown() async {
    await _eventSub?.cancel();
    _eventSub = null;
    await _profileSub?.cancel();
    _profileSub = null;
    await _service?.dispose();
    _service = null;
    await _profileService?.close();
    _profileService = null;
    await _groupAvatarService?.close();
    _groupAvatarService = null;
    await _searchService?.close();
    _searchService = null;
    _localStore?.close();
    _localStore = null;
  }
}

/// Prepared staged photo payload holding both the untouched raw file (for
/// live `原图` toggle) and a fast standard-quality derivative (<= 2560px JPEG)
/// plus an in-memory thumbnail so the 76x76 preview strip renders on frame 0
/// with zero disk re-decode or grey flash.
class PreparedStagedPhoto {
  const PreparedStagedPhoto({
    required this.rawFile,
    required this.standardFile,
    required this.ownsStandardFile,
    required this.rawByteCount,
    required this.standardByteCount,
    required this.width,
    required this.height,
    required this.isGif,
    this.thumbnailBytes,
  });

  final File rawFile;
  final File standardFile;
  final bool ownsStandardFile;
  final int rawByteCount;
  final int standardByteCount;
  final int width;
  final int height;
  final bool isGif;
  final Uint8List? thumbnailBytes;

  Future<void> disposeTempFiles() async {
    if (!ownsStandardFile) return;
    try {
      if (await standardFile.exists()) {
        await standardFile.delete();
      }
    } catch (_) {}
  }
}

({
  int width,
  int height,
  bool isGif,
  Uint8List? thumbnailBytes,
  Uint8List? standardJpegBytes,
}) _prepareStagedPhotoIsolate((Uint8List bytes, String lowerPath) payload) {
  final bytes = payload.$1;
  final lowerPath = payload.$2;
  final isGifPath = lowerPath.endsWith('.gif');
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      return (
        width: 0,
        height: 0,
        isGif: isGifPath,
        thumbnailBytes: null,
        standardJpegBytes: null,
      );
    }
    final isAnimatedGif = isGifPath || decoded.numFrames > 1;
    final oriented = isAnimatedGif ? decoded : img.bakeOrientation(decoded);
    final origW = oriented.width;
    final origH = oriented.height;
    final maxEdge = origW > origH ? origW : origH;

    img.Image resizeMaxEdge(img.Image src, int limit) {
      final edge = src.width > src.height ? src.width : src.height;
      if (edge <= limit) return src;
      if (src.width >= src.height) {
        final h = ((src.height * limit) / src.width).round().clamp(1, limit);
        return img.copyResize(
          src,
          width: limit,
          height: h,
          interpolation: img.Interpolation.average,
        );
      } else {
        final w = ((src.width * limit) / src.height).round().clamp(1, limit);
        return img.copyResize(
          src,
          width: w,
          height: limit,
          interpolation: img.Interpolation.average,
        );
      }
    }

    final thumbImg = resizeMaxEdge(oriented, 240);
    final thumbnailBytes = Uint8List.fromList(
      img.encodeJpg(thumbImg, quality: 80),
    );

    if (isAnimatedGif) {
      return (
        width: origW,
        height: origH,
        isGif: true,
        thumbnailBytes: thumbnailBytes,
        standardJpegBytes: null,
      );
    }

    final isJpeg = lowerPath.endsWith('.jpg') || lowerPath.endsWith('.jpeg');
    final needsCompress = maxEdge > 2560 || !isJpeg || bytes.length > 900 * 1024;
    Uint8List? standardJpegBytes;
    if (needsCompress) {
      final resized = resizeMaxEdge(oriented, 2560);
      final encoded = Uint8List.fromList(img.encodeJpg(resized, quality: 88));
      if (encoded.length < bytes.length || maxEdge > 2560) {
        standardJpegBytes = encoded;
      }
    }

    return (
      width: origW,
      height: origH,
      isGif: false,
      thumbnailBytes: thumbnailBytes,
      standardJpegBytes: standardJpegBytes,
    );
  } catch (_) {
    return (
      width: 0,
      height: 0,
      isGif: isGifPath,
      thumbnailBytes: null,
      standardJpegBytes: null,
    );
  }
}

/// Runs photo decoding, thumbnail generation, and standard-quality compression
/// off the UI isolate, returning both raw and standard files for instant
/// staged preview and live `原图` switching.
Future<PreparedStagedPhoto> prepareStagedPhotoForComposer(
  File rawFile, {
  Directory? tempDirectory,
}) async {
  final bytes = await rawFile.readAsBytes();
  final rawByteCount = bytes.length;
  final lowerPath = rawFile.path.toLowerCase();
  final prepared = await Isolate.run(
    () => _prepareStagedPhotoIsolate((bytes, lowerPath)),
  );

  File standardFile = rawFile;
  var ownsStandardFile = false;
  var standardByteCount = rawByteCount;

  final standardBytes = prepared.standardJpegBytes;
  if (standardBytes != null && standardBytes.isNotEmpty) {
    final tempDir = tempDirectory ?? await getTemporaryDirectory();
    final outFile = File(
      '${tempDir.path}/im_staged_std_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await outFile.writeAsBytes(standardBytes, flush: true);
    standardFile = outFile;
    ownsStandardFile = true;
    standardByteCount = standardBytes.length;
  }

  return PreparedStagedPhoto(
    rawFile: rawFile,
    standardFile: standardFile,
    ownsStandardFile: ownsStandardFile,
    rawByteCount: rawByteCount,
    standardByteCount: standardByteCount,
    width: prepared.width,
    height: prepared.height,
    isGif: prepared.isGif,
    thumbnailBytes: prepared.thumbnailBytes,
  );
}
