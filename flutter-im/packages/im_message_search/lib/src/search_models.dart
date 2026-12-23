import 'character_tokenizer.dart';

/// Search scope aligned with iOS `MessageSearchScope`.
sealed class MessageSearchScope {
  const MessageSearchScope();

  const factory MessageSearchScope.allMessages() = AllMessagesScope;
  const factory MessageSearchScope.room(String roomId) = RoomSearchScope;
  const factory MessageSearchScope.sender(String senderId) = SenderSearchScope;
}

final class AllMessagesScope extends MessageSearchScope {
  const AllMessagesScope();

  @override
  bool operator ==(Object other) => other is AllMessagesScope;

  @override
  int get hashCode => 1;
}

final class RoomSearchScope extends MessageSearchScope {
  const RoomSearchScope(this.roomId);

  final String roomId;

  @override
  bool operator ==(Object other) =>
      other is RoomSearchScope && other.roomId == roomId;

  @override
  int get hashCode => Object.hash(2, roomId);
}

final class SenderSearchScope extends MessageSearchScope {
  const SenderSearchScope(this.senderId);

  final String senderId;

  @override
  bool operator ==(Object other) =>
      other is SenderSearchScope && other.senderId == senderId;

  @override
  int get hashCode => Object.hash(3, senderId);
}

/// Content filter aligned with iOS `MessageSearchContentFilter`.
enum MessageSearchContentFilter {
  all,
  media,
  visualMedia,
  image,
  video,
  file,
  audio,
  link,
}

/// Index lifecycle state aligned with iOS `MessageSearchIndexState`.
enum MessageSearchIndexState {
  building,
  ready,
  failed,
}

/// Observable index snapshot aligned with iOS `MessageSearchIndexSnapshot`.
final class MessageSearchIndexSnapshot {
  const MessageSearchIndexSnapshot({
    required this.state,
    required this.generation,
    required this.indexVersion,
  });

  final MessageSearchIndexState state;
  final int generation;
  final int indexVersion;

  @override
  bool operator ==(Object other) =>
      other is MessageSearchIndexSnapshot &&
      other.state == state &&
      other.generation == generation &&
      other.indexVersion == indexVersion;

  @override
  int get hashCode => Object.hash(state, generation, indexVersion);
}

/// Index progress aligned with iOS `MessageSearchIndexProgress`.
final class MessageSearchIndexProgress {
  const MessageSearchIndexProgress({
    required this.state,
    required this.pendingJobCount,
  });

  final MessageSearchIndexState state;
  final int pendingJobCount;

  bool get isCatchingUp => pendingJobCount > 0;
}

enum MessageSearchErrorCode {
  emptyQuery,
  invalidPageSize,
  cursorDoesNotMatchScope,
  indexUnavailable,
  closed,
  readOnly,
}

/// Search error aligned with iOS `MessageSearchError`.
final class MessageSearchException implements Exception {
  const MessageSearchException(
    this.code, {
    this.indexState,
    this.message,
  });

  final MessageSearchErrorCode code;
  final MessageSearchIndexState? indexState;
  final String? message;

  @override
  String toString() =>
      'MessageSearchException($code${indexState != null ? ', state=$indexState' : ''}${message != null ? ': $message' : ''})';
}

/// Attachment metadata indexed alongside message text for filename matching.
final class SearchAttachmentMeta {
  const SearchAttachmentMeta({
    required this.mediaId,
    required this.kind,
    this.displayName = '',
  });

  final String mediaId;

  /// Normalized kind: `image`, `video`, `file`, `audio`.
  final String kind;
  final String displayName;
}

/// Cursor carrying scope/filter/generation/watermark context for stable pagination,
/// aligned with iOS `MessageSearchCursor`.
final class MessageSearchCursor {
  const MessageSearchCursor({
    required this.instanceId,
    required this.generation,
    required this.watermark,
    required this.scope,
    required this.contentFilter,
    required this.senderId,
    required this.encodedTokens,
    required this.isRoomOrder,
    required this.lastRoomSequence,
    required this.lastTimestampMs,
    required this.lastDocumentId,
  });

  final String instanceId;
  final int generation;
  final int watermark;
  final MessageSearchScope scope;
  final MessageSearchContentFilter contentFilter;
  final String? senderId;
  final String encodedTokens;
  final bool isRoomOrder;
  final int lastRoomSequence;
  final int lastTimestampMs;
  final String lastDocumentId;

  bool matchesContext({
    required String instanceId,
    required int generation,
    required MessageSearchScope scope,
    required MessageSearchContentFilter contentFilter,
    required String? senderId,
    required String encodedTokens,
  }) {
    return this.instanceId == instanceId &&
        this.generation == generation &&
        this.scope == scope &&
        this.contentFilter == contentFilter &&
        this.senderId == senderId &&
        this.encodedTokens == encodedTokens;
  }
}

/// Search request aligned with iOS `MessageSearchRequest`.
final class MessageSearchRequest {
  const MessageSearchRequest({
    this.query = '',
    this.scope = const MessageSearchScope.allMessages(),
    this.contentFilter = MessageSearchContentFilter.all,
    this.senderId,
    this.limit = 50,
    this.cursor,
    this.previewHighlights = false,
  });

  static const int previewCharacterCount = 120;

  final String query;
  final MessageSearchScope scope;
  final MessageSearchContentFilter contentFilter;
  final String? senderId;
  final int limit;
  final MessageSearchCursor? cursor;
  final bool previewHighlights;
}

/// Document upserted into [MessageSearchIndex].
final class SearchDocument {
  const SearchDocument({
    required this.id,
    required this.groupId,
    required this.version,
    required this.timestampMs,
    required this.text,
    this.kind = 'text',
    this.senderId = '',
    this.roomSequence = 0,
    this.attachments = const <SearchAttachmentMeta>[],
    this.hasLink = false,
  });

  final String id;
  final String groupId;
  final int version;
  final int timestampMs;
  final String text;
  final String kind;
  final String senderId;
  final int roomSequence;
  final List<SearchAttachmentMeta> attachments;
  final bool hasLink;
}

/// Single search hit aligned with iOS `MessageSearchHit`.
final class SearchHit {
  const SearchHit({
    required this.documentId,
    required this.groupId,
    required this.kind,
    required this.timestampMs,
    required this.text,
    required this.ranges,
    this.senderId = '',
    this.roomSequence = 0,
    this.matchedAttachmentIds = const <String>{},
  });

  final String documentId;
  final String groupId;
  final String kind;
  final int timestampMs;
  final String text;
  final List<TextRange> ranges;
  final String senderId;
  final int roomSequence;
  final Set<String> matchedAttachmentIds;
}

/// Paginated search response aligned with iOS `MessageSearchPage`.
final class MessageSearchPage {
  const MessageSearchPage({
    required this.hits,
    this.nextCursor,
  });

  final List<SearchHit> hits;
  final MessageSearchCursor? nextCursor;
}
