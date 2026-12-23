import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_core/im_core.dart';
import 'package:im_message_search/im_message_search.dart' show MessageSearchContentFilter, MessageSearchCursor, SearchHit, TextRange;
import 'package:material_ui/material_ui.dart';
import '../../core/models.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../../state/resources.dart';
import '../../state/selection.dart';
import '../shared/ios_aligned_theme.dart';

/// Unified conversation + SQLite FTS5 message search page aligned with iOS
/// `ConversationUnifiedSearchView` & `MessageSearchHighlighting`:
/// - Global mode (`slotId == null`): simultaneously matches conversations and
///   aggregates FTS5 message hits by conversation (with real names, avatars,
///   keyword highlighting, and drill-down for multi-hit rooms).
/// - Single-room mode (`slotId != null`): searches inside one conversation with
///   highlighted excerpts and timestamps.
class GlobalMessageSearchPage extends ConsumerStatefulWidget {
  const GlobalMessageSearchPage({
    super.key,
    this.slotId,
    this.initialQuery = '',
    this.initialFilter = MessageSearchContentFilter.all,
    this.heroTag,
    this.embeddedInDirectoryRoute = false,
    this.onOpen,
  });

  final int? slotId;
  final String initialQuery;
  final MessageSearchContentFilter initialFilter;
  final Object? heroTag;
  final bool embeddedInDirectoryRoute;
  final ValueChanged<int>? onOpen;

  @override
  ConsumerState<GlobalMessageSearchPage> createState() =>
      _GlobalMessageSearchPageState();
}

class _GlobalMessageSearchPageState
    extends ConsumerState<GlobalMessageSearchPage> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialQuery,
  );
  late final MessageSearchContentFilter _contentFilter = widget.initialFilter;
  final FocusNode _focusNode = FocusNode();
  final GlobalKey _heroContentKey = GlobalKey();
  Timer? _debounce;
  List<SearchHit> _hits = const <SearchHit>[];
  List<Conversation> _matchedConversations = const <Conversation>[];
  MessageSearchCursor? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty ||
        _contentFilter != MessageSearchContentFilter.all) {
      Future.microtask(() {
        if (mounted) unawaited(_executeSearch(widget.initialQuery));
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool get _hasActiveQueryOrFilter =>
      _controller.text.trim().isNotEmpty ||
      _contentFilter != MessageSearchContentFilter.all;

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty &&
        _contentFilter == MessageSearchContentFilter.all) {
      _requestToken++;
      setState(() {
        _hits = const <SearchHit>[];
        _matchedConversations = const <Conversation>[];
        _nextCursor = null;
        _loading = false;
        _loadingMore = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 120), () {
      if (mounted) unawaited(_executeSearch(query));
    });
  }

  Future<void> _executeSearch(String rawQuery) async {
    final trimmed = rawQuery.trim();
    final filter = _contentFilter;
    if (trimmed.isEmpty && filter == MessageSearchContentFilter.all) {
      _requestToken++;
      setState(() {
        _hits = const <SearchHit>[];
        _matchedConversations = const <Conversation>[];
        _nextCursor = null;
        _loading = false;
        _loadingMore = false;
      });
      return;
    }

    final token = ++_requestToken;
    setState(() {
      _loading = true;
      _loadingMore = false;
    });

    final matchedConvs = <Conversation>[];
    if (widget.slotId == null &&
        trimmed.isNotEmpty &&
        filter == MessageSearchContentFilter.all) {
      final lower = trimmed.toLowerCase();
      final engine = ref.read(engineProvider);
      for (var i = 0; i < engine.conversationCount; i++) {
        final conv = engine.conversationAt(i);
        if (conv.displayName.toLowerCase().contains(lower) ||
            conv.preview.toLowerCase().contains(lower)) {
          matchedConvs.add(conv);
        }
      }
    }

    final runtime = ref.read(liveRuntimeProvider.notifier);
    final page = await runtime.searchMessagePage(
      query: trimmed,
      slotId: widget.slotId,
      contentFilter: filter,
      limit: 30,
      previewHighlights: true,
    );
    if (!mounted || token != _requestToken) return;

    setState(() {
      _hits = page.hits;
      _nextCursor = page.nextCursor;
      _matchedConversations = matchedConvs;
      _loading = false;
    });
    _prefetchHitSenderAvatars(page.hits);
  }

  void _prefetchHitSenderAvatars(List<SearchHit> hits) {
    if (hits.isEmpty) return;
    final avatarFiles = ref.read(avatarFileCacheProvider);
    final missing = <UserId>[];
    final seen = <String>{};
    for (final hit in hits) {
      final raw = hit.senderId.trim();
      if (raw.isEmpty) continue;
      final upper = raw.toUpperCase();
      if (avatarFiles.containsKey(upper) || !seen.add(upper)) continue;
      try {
        missing.add(UserId(raw));
      } catch (_) {
        // Ignore non-UUID test IDs.
      }
    }
    if (missing.isNotEmpty) {
      final roomId = widget.slotId != null
          ? ref.read(liveRuntimeProvider.notifier).roomIdForSlot(widget.slotId!)
          : null;
      unawaited(
        ref
            .read(liveRuntimeProvider.notifier)
            .prefetchUserProfiles(missing, roomId: roomId),
      );
    }
  }

  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (cursor == null || _loading || _loadingMore) return;
    final token = _requestToken;
    setState(() => _loadingMore = true);

    final runtime = ref.read(liveRuntimeProvider.notifier);
    final page = await runtime.searchMessagePage(
      query: _controller.text.trim(),
      slotId: widget.slotId,
      contentFilter: _contentFilter,
      limit: 30,
      cursor: cursor,
      previewHighlights: true,
    );
    if (!mounted || token != _requestToken) return;

    setState(() {
      _hits = [..._hits, ...page.hits];
      _nextCursor = page.nextCursor;
      _loadingMore = false;
    });
    _prefetchHitSenderAvatars(page.hits);
  }

  void _openSlot(
    int slotId, {
    String? serverMessageId,
    int? sequence,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    final open = widget.onOpen;
    if (open != null) {
      // Keep the search page alive underneath so Back returns directly to the
      // preserved search query and results.
      ref
          .read(pendingChatNavigationProvider.notifier)
          .navigateTo(
            slotId: slotId,
            targetServerMessageId: serverMessageId,
            targetSequence: sequence,
            openRoute: false,
          );
      open(slotId);
      return;
    }
    ref
        .read(pendingChatNavigationProvider.notifier)
        .navigateTo(
          slotId: slotId,
          targetServerMessageId: serverMessageId,
          targetSequence: sequence,
          openRoute: true,
        );
    final nav = Navigator.of(context);
    nav.popUntil((route) {
      if (route.settings.name == '/conversation/$slotId') {
        return true;
      }
      return route.isFirst;
    });
  }

  Widget _buildSearchAvatar({
    required String title,
    String? userId,
    int? slotId,
    bool isGroup = false,
    double radius = 20,
  }) {
    ref.watch(liveDirectoryRevisionProvider);
    final avatarFiles = ref.watch(avatarFileCacheProvider);
    final groupAvatarFiles = ref.watch(groupAvatarFileCacheProvider);
    final targetSlotId = slotId;
    if (isGroup && targetSlotId != null) {
      final roomId = ref
          .read(liveRuntimeProvider.notifier)
          .roomIdForSlot(targetSlotId);
      final groupFile = roomId != null
          ? groupAvatarFiles[roomId.rawValue.toUpperCase()]
          : null;
      if (groupFile != null) {
        return ClipOval(
          child: Image.file(
            groupFile,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        );
      }
    }
    final resolvedUserId =
        (userId != null && userId.isNotEmpty)
            ? userId.toUpperCase()
            : (!isGroup && slotId != null
                ? ref
                      .read(liveRuntimeProvider.notifier)
                      .peerUserIdForSlot(slotId)
                : null);
    final file = resolvedUserId != null ? avatarFiles[resolvedUserId] : null;
    if (file != null) {
      return ClipOval(
        child: Image.file(
          file,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    if (isGroup) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: kImGreen.withValues(alpha: 0.14),
        foregroundColor: kImGreen,
        child: const Icon(Icons.groups_rounded, size: 20),
      );
    }
    const palette = <Color>[
      Color(0xFF147D64),
      Color(0xFF2B6CB0),
      Color(0xFF5A67D8),
      Color(0xFFD69E2E),
      Color(0xFFDD6B20),
      Color(0xFF319795),
    ];
    final trimmed = title.trim();
    final initial = trimmed.isNotEmpty ? trimmed.substring(0, 1).toUpperCase() : '?';
    final seed = ((slotId ?? 0).abs() + title.hashCode.abs()) % palette.length;
    return CircleAvatar(
      radius: radius,
      backgroundColor: palette[seed],
      foregroundColor: Colors.white,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _roomTitleFor(String rawRoomId) {
    final runtime = ref.read(liveRuntimeProvider.notifier);
    final slot = runtime.slotForRoomId(RoomId(rawRoomId));
    if (slot != null) {
      final engine = ref.read(engineProvider);
      return engine.conversation(slot).displayName;
    }
    return rawRoomId.length >= 6 ? '会话 ${rawRoomId.substring(0, 6)}' : rawRoomId;
  }

  String _senderNameFor(String senderId) {
    if (senderId.isEmpty) return '';
    final presentations = ref.read(userPresentationCacheProvider);
    final p = presentations[senderId.toUpperCase()];
    if (p != null && p.preferredName.isNotEmpty) {
      return p.preferredName;
    }
    return '';
  }

  String _formatTime(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.month}/${dt.day} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _kindPlaceholder(SearchHit hit) {
    final base = switch (hit.kind.toLowerCase()) {
      'image' => '[图片]',
      'video' => '[视频]',
      'file' => '[文件]',
      'voice' || 'audio' => '[语音]',
      'sticker' => '[表情]',
      _ => '[消息]',
    };
    if (hit.matchedAttachmentIds.isNotEmpty) {
      return '$base · 命中附件文件名';
    }
    return base;
  }

  Widget _highlightedHitText(SearchHit hit, TextStyle baseStyle) {
    final text = hit.text;
    if (text.isEmpty) {
      return Text(
        _kindPlaceholder(hit),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: baseStyle.copyWith(color: kImGreen),
      );
    }
    final ranges = hit.ranges;
    if (ranges.isEmpty) {
      final suffix =
          hit.matchedAttachmentIds.isNotEmpty ? ' · [命中附件名]' : '';
      return Text(
        '$text$suffix',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final TextRange r in ranges) {
      final start = r.location.clamp(0, text.length);
      final end = r.end.clamp(start, text.length);
      if (start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, start)));
      }
      if (end > start) {
        spans.add(
          TextSpan(
            text: text.substring(start, end),
            style: baseStyle.copyWith(
              color: kImGreen,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      }
      cursor = end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _highlightedText(String text, String query, TextStyle baseStyle) {
    final q = query.trim();
    if (q.isEmpty) {
      return Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final lowerText = text.toLowerCase();
    final lowerQ = q.toLowerCase();
    final spans = <InlineSpan>[];
    var start = 0;
    while (true) {
      final idx = lowerText.indexOf(lowerQ, start);
      if (idx < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start)));
        }
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + q.length),
          style: baseStyle.copyWith(
            color: kImGreen,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      start = idx + q.length;
    }
    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildSearchInputField(String hint) {
    final field = Container(
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6F5),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, size: 19, color: kImMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('global-search-input'),
              controller: _controller,
              focusNode: _focusNode,
              autofocus:
                  widget.initialQuery.isEmpty &&
                  widget.initialFilter == MessageSearchContentFilter.all,
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              style: const TextStyle(fontSize: 16, color: kImInk),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(fontSize: 16, color: kImMuted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (_, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : GestureDetector(
                    onTap: () {
                      _controller.clear();
                      _onQueryChanged('');
                      _focusNode.requestFocus();
                    },
                    child: const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.cancel_rounded,
                        size: 18,
                        color: kImMuted,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
    final tag = widget.heroTag;
    if (tag == null || MediaQuery.disableAnimationsOf(context)) {
      return field;
    }
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      placeholderBuilder: (_, size, child) => SizedBox.fromSize(
        size: size,
        child: Opacity(opacity: 0, child: child),
      ),
      flightShuttleBuilder: (_, _, _, _, _) => Material(
        color: Colors.transparent,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6F5),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, size: 19, color: kImMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _controller.text.isEmpty ? hint : _controller.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, color: kImMuted),
                ),
              ),
            ],
          ),
        ),
      ),
      child: KeyedSubtree(key: _heroContentKey, child: field),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    final isSingleRoom = widget.slotId != null;
    final roomHint = isSingleRoom
        ? '搜索「${ref.read(engineProvider).conversation(widget.slotId!).displayName}」的聊天记录'
        : '搜索会话或聊天记录';

    // Aggregate hits by room in global mode when filter is `all`,
    // or show flat paginated hits when filtering by content type.
    final aggregateByRoom =
        !isSingleRoom && _contentFilter == MessageSearchContentFilter.all;
    final groupedHits = <String, List<SearchHit>>{};
    if (aggregateByRoom) {
      for (final hit in _hits) {
        groupedHits.putIfAbsent(hit.groupId, () => <SearchHit>[]).add(hit);
      }
    }
    final roomEntries = groupedHits.entries.toList();
    final hasAnyResult =
        _matchedConversations.isNotEmpty ||
        (aggregateByRoom ? roomEntries.isNotEmpty : _hits.isNotEmpty);

    final resultsBody = !_hasActiveQueryOrFilter
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 44,
                  color: kImMuted.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 10),
                Text(
                  isSingleRoom ? '输入关键词检索本会话的聊天记录' : '可搜索联系人、群聊与本地聊天记录',
                  style: const TextStyle(fontSize: 13, color: kImMuted),
                ),
              ],
            ),
          )
        : _loading && _hits.isEmpty && _matchedConversations.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : !hasAnyResult
        ? Center(
            child: Text(
              query.isNotEmpty ? '未找到与「$query」相关的结果' : '暂无匹配的聊天记录',
              style: const TextStyle(fontSize: 14, color: kImMuted),
            ),
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
                      if (!isSingleRoom && _matchedConversations.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
                          child: Text(
                            '会话',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: kImMuted,
                            ),
                          ),
                        ),
                        IosAlignedCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (
                                var i = 0;
                                i < _matchedConversations.length;
                                i++
                              ) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    indent: 64,
                                    endIndent: 16,
                                  ),
                                ListTile(
                                  leading: _buildSearchAvatar(
                                    title: _matchedConversations[i].displayName,
                                    slotId: _matchedConversations[i].id,
                                    isGroup: _matchedConversations[i].isGroup,
                                  ),
                                  title: _highlightedText(
                                    _matchedConversations[i].displayName,
                                    query,
                                    const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: kImInk,
                                    ),
                                  ),
                                  subtitle:
                                      _matchedConversations[i].preview.isNotEmpty
                                      ? Text(
                                          _matchedConversations[i].preview,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: kImMuted,
                                          ),
                                        )
                                      : null,
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    color: kImMuted,
                                  ),
                                  onTap: () =>
                                      _openSlot(_matchedConversations[i].id),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (aggregateByRoom && roomEntries.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
                          child: Text(
                            '聊天记录',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: kImMuted,
                            ),
                          ),
                        ),
                        IosAlignedCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < roomEntries.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    indent: 64,
                                    endIndent: 16,
                                  ),
                                Builder(
                                  builder: (context) {
                                    final entry = roomEntries[i];
                                    final roomHits = entry.value;
                                    final title = _roomTitleFor(entry.key);
                                    final slot = ref
                                        .read(liveRuntimeProvider.notifier)
                                        .slotForRoomId(RoomId(entry.key));
                                    final isSingleHit = roomHits.length == 1;
                                    final isGroup = slot != null &&
                                        ref
                                            .read(engineProvider)
                                            .conversation(slot)
                                            .isGroup;
                                    return ListTile(
                                      leading: _buildSearchAvatar(
                                        title: title,
                                        slotId: slot,
                                        isGroup: isGroup,
                                      ),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: kImInk,
                                              ),
                                            ),
                                          ),
                                          if (isSingleHit)
                                            Text(
                                              _formatTime(
                                                roomHits.first.timestampMs,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: kImMuted,
                                              ),
                                            ),
                                        ],
                                      ),
                                      subtitle: isSingleHit
                                          ? _highlightedHitText(
                                              roomHits.first,
                                              const TextStyle(
                                                fontSize: 13,
                                                color: kImMuted,
                                              ),
                                            )
                                          : Text(
                                              '共 ${roomHits.length} 条相关聊天记录',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: kImMuted,
                                              ),
                                            ),
                                      trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        color: kImMuted,
                                      ),
                                      onTap: () {
                                        if (slot == null) return;
                                        if (isSingleHit) {
                                          final hit = roomHits.first;
                                          _openSlot(
                                            slot,
                                            serverMessageId: hit.documentId,
                                            sequence: hit.roomSequence > 0
                                                ? hit.roomSequence
                                                : null,
                                          );
                                        } else {
                                          unawaited(
                                            Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    GlobalMessageSearchPage(
                                                      slotId: slot,
                                                      initialQuery: query,
                                                      initialFilter:
                                                          _contentFilter,
                                                      onOpen: widget.onOpen,
                                                    ),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (!aggregateByRoom && _hits.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                          child: Text(
                            '已加载 ${_hits.length} 条聊天记录${_nextCursor != null ? '（可继续加载）' : ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: kImMuted,
                            ),
                          ),
                        ),
                        IosAlignedCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < _hits.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    indent: 16,
                                    endIndent: 16,
                                  ),
                                Builder(
                                  builder: (context) {
                                    final hit = _hits[i];
                                    final sender = _senderNameFor(hit.senderId);
                                    final roomLabel = isSingleRoom
                                        ? ''
                                        : _roomTitleFor(hit.groupId);
                                    final metaParts = <String>[
                                      if (roomLabel.isNotEmpty) roomLabel,
                                      if (sender.isNotEmpty) sender,
                                      _formatTime(hit.timestampMs),
                                    ];
                                    return ListTile(
                                      leading: _buildSearchAvatar(
                                        title: sender.isNotEmpty
                                            ? sender
                                            : (roomLabel.isNotEmpty
                                                  ? roomLabel
                                                  : '聊'),
                                        userId: hit.senderId,
                                        slotId: widget.slotId,
                                      ),
                                      title: _highlightedHitText(
                                        hit,
                                        const TextStyle(
                                          fontSize: 14,
                                          color: kImInk,
                                        ),
                                      ),
                                      subtitle: Text(
                                        metaParts.join(' · '),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: kImMuted,
                                        ),
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_right_rounded,
                                        color: kImMuted,
                                      ),
                                      onTap: () {
                                        final slot =
                                            widget.slotId ??
                                            ref
                                                .read(
                                                  liveRuntimeProvider.notifier,
                                                )
                                                .slotForRoomId(
                                                  RoomId(hit.groupId),
                                                );
                                        if (slot != null) {
                                          _openSlot(
                                            slot,
                                            serverMessageId: hit.documentId,
                                            sequence: hit.roomSequence > 0
                                                ? hit.roomSequence
                                                : null,
                                          );
                                        }
                                      },
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (_nextCursor != null) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: TextButton(
                            key: const Key('search-load-more'),
                            onPressed: _loadingMore ? null : _loadMore,
                            child: _loadingMore
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    '加载更多记录',
                                    style: TextStyle(color: kImGreen),
                                  ),
                          ),
                        ),
                      ],
            ],
          );

    if (widget.embeddedInDirectoryRoute) {
      return Column(
        key: const Key('global-message-search-page'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 8, 10),
            child: Row(
              children: [
                Expanded(child: _buildSearchInputField(roomHint)),
                TextFieldTapRegion(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      '取消',
                      style: TextStyle(fontSize: 15, color: kImGreen),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ColoredBox(color: kImBg, child: resultsBody),
          ),
        ],
      );
    }

    return Scaffold(
      key: const Key('global-message-search-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        automaticallyImplyLeading: isSingleRoom,
        titleSpacing: isSingleRoom ? 0 : 16,
        title: _buildSearchInputField(roomHint),
        actions: [
          if (!isSingleRoom)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                '取消',
                style: TextStyle(fontSize: 15, color: kImGreen),
              ),
            ),
        ],
      ),
      body: resultsBody,
    );
  }
}
