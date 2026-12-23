part of '../workspace.dart';

class _HistoryBoundary extends ConsumerWidget {
  const _HistoryBoundary({super.key, required this.conversationId});
  final int conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Consumer(
    builder: (_, ref, _) {
      final state = ref
          .watch(
            chatSessionProvider(conversationId)
                .select((s) => HistoryPresentation(s.history)),
          )
          .value;
      return SizedBox(
        height: state.hasExpiredGap ? 120 : 96,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (state.loading) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(height: 9),
              const Text(
                '正在加载历史记录…',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ] else if (state.error != null) ...[
              Text(
                state.error!,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: Color(0xFFAC6046)),
              ),
              TextButton.icon(
                key: const Key('history-retry'),
                onPressed: () => unawaited(
                  ref
                      .read(chatSessionProvider(conversationId).notifier)
                      .loadOlder(),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('重试加载'),
              ),
            ] else if (state.atWindowLimit) ...[
              const Text(
                '当前已展开 2,000 条历史记录',
                style: TextStyle(fontSize: 11, color: muted),
              ),
              const Text(
                '回到最新消息后可重新浏览',
                style: TextStyle(fontSize: 10, color: muted),
              ),
            ] else if (state.hasMore) ...[
              TextButton.icon(
                key: const Key('load-history'),
                onPressed: () {
                  ref
                      .read(chatSessionProvider(conversationId).notifier)
                      .freeze(true);
                  unawaited(
                    ref
                        .read(chatSessionProvider(conversationId).notifier)
                        .loadOlder(),
                  );
                },
                icon: const Icon(Icons.history_rounded, size: 16),
                label: const Text('加载更早记录'),
              ),
              Text(
                '已展开 ${state.loaded} 条 · 每页 30 条',
                style: const TextStyle(fontSize: 9, color: muted),
              ),
            ] else ...[
              Text(
                state.loaded == 0 ? '暂无消息，发送一条开始对话' : '没有更早的消息了',
                key: const Key('history-end'),
                style: const TextStyle(fontSize: 11, color: muted),
              ),
            ],
            if (state.hasExpiredGap)
              const Text(
                '部分实时记录已超过本次模拟的保留范围',
                style: TextStyle(fontSize: 9, color: Color(0xFFAC6046)),
              ),
          ],
        ),
      );
    },
  );
}

class _ConversationSlot extends ConsumerStatefulWidget {
  const _ConversationSlot({
    super.key,
    required this.index,
    this.mobile = false,
    this.onOpen,
  });
  final int index;
  final bool mobile;
  final ValueChanged<int>? onOpen;

  @override
  ConsumerState<_ConversationSlot> createState() => _ConversationSlotState();
}

class _ConversationSlotState extends ConsumerState<_ConversationSlot> {
  int? _pressedPointer;
  int? _pressedId;
  int? _confirmedTapId;
  Conversation? _longPressTarget;
  Offset? _pressPosition;
  ListProviderRegistry? _registry;
  ConversationSlotValueNotifier? _slotNotifier;
  ConversationRowState? _lastState;
  bool _tickerEnabled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled == _tickerEnabled) return;
    _tickerEnabled = enabled;
    if (enabled) {
      _attachSlot(widget.index);
    } else {
      _detachSlot(widget.index);
    }
  }

  @override
  void didUpdateWidget(covariant _ConversationSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && _tickerEnabled) {
      _detachSlot(oldWidget.index);
      _attachSlot(widget.index);
    }
  }

  @override
  void dispose() {
    _detachSlot(widget.index);
    super.dispose();
  }

  void _attachSlot(int index) {
    final registry = ref.read(listProviderRegistryProvider);
    final store = ref.read(conversationStoreProvider);
    _registry = registry;
    final notifier = registry.acquireRow(index, () => store.rowAt(index));
    _slotNotifier = notifier;
    _lastState = notifier.value;
  }

  void _detachSlot(int index) {
    final notifier = _slotNotifier;
    final registry = _registry;
    if (notifier != null) _lastState = notifier.value;
    _slotNotifier = null;
    if (notifier != null && registry != null) {
      registry.releaseRow(index, notifier);
    }
  }

  void _open(int displayedId) {
    // Accessibility/keyboard activation has no pointer down/up sequence.
    final id = _confirmedTapId ?? displayedId;
    _confirmedTapId = null;
    _pressedId = null;
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.onOpen != null) {
      widget.onOpen!(id);
    } else {
      ref.read(selectedConversationProvider.notifier).select(id);
    }
  }

  Widget _buildRow(BuildContext context, ConversationRowState? state) {
    if (state == null) return const SizedBox.shrink();
    _lastState = state;
    final item = state.item;
    final selected = !widget.mobile && state.selected;
    // Keep the recognizer attached to the slot, outside the keyed row content.
    // Capture the displayed identity on raw down: onTapDown can arrive only
    // after another message has already rebuilt this slot. Never read the live
    // index to decide which conversation the user pressed.
    return Listener(
      onPointerDown: (event) {
        if ((event.buttons == kPrimaryButton ||
                event.buttons == kSecondaryButton) &&
            _pressedPointer == null) {
          _pressedPointer = event.pointer;
          _pressedId = item.id;
          _longPressTarget = item;
          _pressPosition = event.position;
        }
      },
      onPointerUp: (event) {
        if (event.pointer == _pressedPointer) _pressedPointer = null;
      },
      onPointerCancel: (event) {
        if (event.pointer == _pressedPointer) {
          _pressedPointer = null;
          _pressedId = null;
          _longPressTarget = null;
          _pressPosition = null;
        }
      },
      child: Material(
        color: selected
            ? mint
            : widget.mobile && item.pinned
            ? const Color(0xFFF7F9F8)
            : Colors.white,
        child: InkWell(
          onLongPress: () => _showConversationMenu(
            context,
            ref,
            _pressedPointer == null ? item : _longPressTarget ?? item,
            _pressPosition ??
                (context.findRenderObject() as RenderBox).localToGlobal(
                  Offset.zero,
                ),
          ),
          onSecondaryTapUp: (details) => _showConversationMenu(
            context,
            ref,
            _longPressTarget ?? item,
            details.globalPosition,
          ),
          onTapUp: (_) => _confirmedTapId = _pressedId ?? item.id,
          onTap: () => _open(item.id),
          onTapCancel: () {
            _pressedId = null;
            _confirmedTapId = null;
          },
          child: RepaintBoundary(
            child: _ConversationRow(
              key: ValueKey(item.id),
              item: item,
              selected: selected,
              mobile: widget.mobile,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slotNotifier = _slotNotifier;
    if (slotNotifier == null) return _buildRow(context, _lastState);
    return ValueListenableBuilder<ConversationRowState?>(
      valueListenable: slotNotifier,
      builder: (context, state, _) => _buildRow(context, state),
    );
  }
}

class _MessageList extends ConsumerStatefulWidget {
  const _MessageList({
    super.key,
    required this.scroll,
    required this.conversation,
    this.onDragStart,
  });
  final ScrollController scroll;
  final Conversation conversation;
  final VoidCallback? onDragStart;
  @override
  ConsumerState<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends ConsumerState<_MessageList> {
  int get conversationId => widget.conversation.id;
  final Map<String, Widget> _items = {};
  final Map<String, _MessageEntranceTicket> _entrances = {};
  static const _centerKey = ValueKey('history-scroll-center');
  int? _builtNewestSequence;
  int? _builtOldestSequence;
  int? _laidOutOldestSequence;
  bool _seekingHistoryTop = false;
  int _historySeekGeneration = 0;
  late final Widget _boundary = _HistoryBoundary(
    key: const ValueKey<int>(-1),
    conversationId: conversationId,
  );

  @override
  void initState() {
    super.initState();
    ref.listenManual(appSettingsProvider.select((s) => s.messageAnimations), (
      _,
      enabled,
    ) {
      if (!enabled) _finishEntrances();
    });
    ref.listenManual(timelineStructureProvider(conversationId), (_, _) {
      final id = ref
          .read(timelineStructureProvider(conversationId).notifier)
          .lastLiveMessageId;
      if (id == null ||
          _items.containsKey(id) ||
          _entrances.length >= 4 ||
          !ref.read(appSettingsProvider).messageAnimations ||
          MediaQuery.disableAnimationsOf(context) ||
          ModalRoute.of(context)?.isCurrent != true ||
          !widget.scroll.hasClients ||
          widget.scroll.position.isScrollingNotifier.value ||
          ref.read(chatSessionProvider(conversationId)).frozen ||
          widget.scroll.offset > widget.scroll.position.minScrollExtent + .5) {
        return;
      }
      final message = ref
          .read(timelineStoreProvider(conversationId))
          .message(id);
      if (message == null) return;
      late final _MessageEntranceTicket ticket;
      ticket = _MessageEntranceTicket(() {
        if (identical(_entrances[id], ticket)) _entrances.remove(id);
      });
      _entrances[id] = ticket;
    });
  }

  void _finishEntrances() {
    for (final ticket in _entrances.values.toList()) {
      ticket.finish();
    }
  }

  String? _highlightedLocalId;
  Timer? _highlightTimer;
  final GlobalKey _locatedItemKey = GlobalKey();

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _finishEntrances();
    super.dispose();
  }

  /// Locates a specific historical message (e.g. from search results), loading
  /// older history pages if necessary, scrolling it into view, and briefly
  /// highlighting it with a subtle green tint.
  Future<void> locateMessage({
    String? serverMessageId,
    int? sequence,
  }) async {
    if (serverMessageId == null && sequence == null) return;
    _finishEntrances();
    final generation = ++_historySeekGeneration;
    _seekingHistoryTop = false;
    final session = ref.read(chatSessionProvider(conversationId).notifier);

    int findIndex(List<ChatMessage> list) {
      return list.indexWhere((m) {
        if (serverMessageId != null &&
            m.id.toUpperCase() == serverMessageId.toUpperCase()) {
          return true;
        }
        if (sequence != null && m.historySequence == sequence) {
          return true;
        }
        return false;
      });
    }

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || generation != _historySeekGeneration) return;

    var messages = ref.read(timelineStoreProvider(conversationId)).value;
    var targetIndex = findIndex(messages);

    // Load older pages until target message appears or history is exhausted.
    for (var pageAttempt = 0; targetIndex < 0 && pageAttempt < 20; pageAttempt++) {
      final hist = ref.read(chatSessionProvider(conversationId)).history;
      if (!hist.hasMore) break;
      await session.loadOlder();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || generation != _historySeekGeneration) return;
      messages = ref.read(timelineStoreProvider(conversationId)).value;
      targetIndex = findIndex(messages);
    }

    if (targetIndex < 0 || !mounted || generation != _historySeekGeneration) {
      return;
    }

    final targetId = messages[targetIndex].id;
    session.freeze(true);
    setState(() => _highlightedLocalId = targetId);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted && _highlightedLocalId == targetId) {
        setState(() => _highlightedLocalId = null);
      }
    });

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        generation != _historySeekGeneration ||
        !widget.scroll.hasClients) {
      return;
    }

    if (targetIndex == 0) {
      final minExtent = widget.scroll.position.minScrollExtent;
      widget.scroll.jumpTo(minExtent.isFinite ? minExtent : 0);
    } else {
      final maxExtent = widget.scroll.position.maxScrollExtent;
      final ratio = targetIndex / (messages.length - 1).clamp(1, 1 << 30);
      var estimate = (ratio * maxExtent).clamp(0.0, maxExtent);
      widget.scroll.jumpTo(estimate);
      for (var attempt = 0; attempt < 8; attempt++) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted ||
            generation != _historySeekGeneration ||
            !widget.scroll.hasClients) {
          return;
        }
        final ctx = _locatedItemKey.currentContext;
        if (ctx != null && ctx.mounted) {
          await Scrollable.ensureVisible(
            ctx,
            alignment: 0.45,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
          break;
        }
        // Refine estimate if lazy sliver heights shifted maxScrollExtent.
        final updatedMax = widget.scroll.position.maxScrollExtent;
        estimate = (ratio * updatedMax).clamp(0.0, updatedMax);
        widget.scroll.jumpTo(estimate);
      }
    }
    if (mounted && widget.scroll.hasClients) {
      session.saveScrollOffset(widget.scroll.offset);
    }
  }

  void showLatest() {
    _finishEntrances();
    final generation = ++_historySeekGeneration;
    _seekingHistoryTop = false;
    ref.read(chatSessionProvider(conversationId).notifier).returnToLatest();
    if (widget.scroll.hasClients) {
      final minExtent = widget.scroll.position.minScrollExtent;
      widget.scroll.jumpTo(minExtent.isFinite ? minExtent : 0);
    }
    // Changing the reading origin can correct pixels during sliver layout.
    // Finish this explicit navigation against the new coordinates, without
    // delaying any message publication or overriding a subsequent user drag.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _historySeekGeneration ||
          !widget.scroll.hasClients ||
          ref.read(chatSessionProvider(conversationId)).frozen) {
        return;
      }
      final minExtent = widget.scroll.position.minScrollExtent;
      widget.scroll.jumpTo(minExtent.isFinite ? minExtent : 0);
    });
  }

  Future<void> openHistory() async {
    if (_seekingHistoryTop) return;
    _finishEntrances();
    final generation = ++_historySeekGeneration;
    final session = ref.read(chatSessionProvider(conversationId).notifier);
    session.freeze(true);
    _seekingHistoryTop = true;
    try {
      // Mixed text/image heights make the lazy list's extent an estimate.
      // Resolve the existing history edge before appending a new older page.
      // These layout passes move only this explicit navigation; ingestion and
      // provider publication remain synchronous for every incoming message.
      for (var attempt = 0; attempt < 16; attempt++) {
        if (!mounted ||
            generation != _historySeekGeneration ||
            !widget.scroll.hasClients) {
          return;
        }
        widget.scroll.jumpTo(widget.scroll.position.maxScrollExtent);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted ||
            generation != _historySeekGeneration ||
            !widget.scroll.hasClients) {
          return;
        }
        if ((widget.scroll.offset - widget.scroll.position.maxScrollExtent)
                .abs() <=
            .5) {
          break;
        }
      }
      session.saveScrollOffset(widget.scroll.offset);
    } finally {
      if (generation == _historySeekGeneration) _seekingHistoryTop = false;
    }
    if (mounted && generation == _historySeekGeneration) {
      await session.loadOlder();
    }
  }

  void _rebaseAtEdge(ChatSessionNotifier session) {
    // Both origins describe the same visible newest edge. Rebase coordinates
    // before the next layout, without jumping to a different message.
    final position = widget.scroll.position;
    if (position is ScrollPositionWithSingleContext) position.goIdle();
    position.correctPixels(0);
    session.anchorAtNewerEdge();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _finishEntrances();
      _historySeekGeneration++;
      _seekingHistoryTop = false;
      widget.onDragStart?.call();
    }
    final session = ref.read(chatSessionProvider(conversationId).notifier);
    if (n is ScrollUpdateNotification) {
      session.saveScrollOffset(n.metrics.pixels);
      final current = ref.read(chatSessionProvider(conversationId));
      if (!current.frozen &&
          (n.scrollDelta ?? 0) > 0 &&
          n.metrics.pixels > n.metrics.minScrollExtent + 0.5) {
        _finishEntrances();
        session.freeze(true);
      }
      // Keep roughly three viewports ahead of fast scrolling through history.
      // Distance-based prefetch is immediate; the session guards in-flight,
      // exhausted and bounded-window requests without timers or batching.
      final prefetchDistance = (n.metrics.viewportDimension * 3).clamp(
        1200.0,
        3600.0,
      );
      if ((n.scrollDelta ?? 0) > 0 &&
          !_seekingHistoryTop &&
          n.metrics.extentAfter <= prefetchDistance &&
          // A page may finish before this frame lays out its new extent. Do not
          // request another page using the previous page's scroll metrics.
          current.history.before == _laidOutOldestSequence &&
          current.history.error == null) {
        unawaited(session.loadOlder());
      }
    }
    final movingNewer =
        n is ScrollUpdateNotification && (n.scrollDelta ?? 0) < 0 ||
        n is OverscrollNotification && n.overscroll < 0;
    if (movingNewer && n.metrics.pixels <= n.metrics.minScrollExtent + 0.5) {
      // Input can arrive after synchronous publication but before the next
      // layout. Old metrics cannot prove the user reached the new latest edge.
      final messages = ref.read(timelineStoreProvider(conversationId)).value;
      final latest = messages.isEmpty ? null : messages.first.historySequence;
      if (latest != _builtNewestSequence) return false;
      final current = ref.read(chatSessionProvider(conversationId));
      if (current.frozen &&
          !current.newer.loading &&
          !current.history.loading) {
        if (current.unloadedNewer > 0 && current.newer.error == null) {
          if (session.needsNewerRebase) _rebaseAtEdge(session);
          unawaited(session.loadNewer());
        } else if (current.unloadedNewer == 0) {
          _rebaseAtEdge(session);
          session.followFromNewerEdge();
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Consumer(
    builder: (_, ref, _) {
      ref.watch(timelineStructureProvider(conversationId));
      final anchor = ref.watch(
        chatSessionProvider(conversationId).select((s) => s.readingAnchor),
      );
      final feed = ref.read(timelineStoreProvider(conversationId));
      final messages = feed.value;
      _builtNewestSequence = messages.isEmpty
          ? null
          : messages.first.historySequence;
      _builtOldestSequence = messages.isEmpty
          ? null
          : messages.last.historySequence;
      final newerCount = anchor == null
          ? 0
          : messages.takeWhile((m) => m.historySequence! > anchor).length;
      _items.removeWhere((id, _) => feed.positionOf(id) == null);
      for (final entry in _entrances.entries.toList()) {
        if (feed.positionOf(entry.key) == null) entry.value.finish();
      }
      if (_entrances.isNotEmpty) {
        final tickets = _entrances.values.toList();
        // Reclaim visual tickets that did not mount in this layout. Offscreen
        // arrivals must never queue an animation for a later scroll into view.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final ticket in tickets) {
            if (!ticket.claimed) ticket.finish();
          }
        });
      }
      Widget item(int index) {
        final id = messages[index].id;
        final child = _items.putIfAbsent(
          id,
          () => _MessageItem(
            key: ValueKey(id),
            id: id,
            conversation: widget.conversation,
            entrance: _entrances[id],
          ),
        );
        if (id == _highlightedLocalId) {
          return AnimatedContainer(
            key: _locatedItemKey,
            duration: const Duration(milliseconds: 240),
            decoration: BoxDecoration(
              color: green.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: child,
          );
        }
        return child;
      }

      final horizontal = _usesMobileWorkspace(MediaQuery.sizeOf(context).width) ? 12.0 : 20.0;
      return NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) {
            _laidOutOldestSequence = _builtOldestSequence;
          }
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: () {
            final scrollView = ScrollConfiguration(
              // This list owns its indicator on every platform.
              behavior: ScrollConfiguration.of(context)
                  .copyWith(scrollbars: false),
              child: ChatReadingScrollView(
                preserveReadingPosition: anchor != null,
                alignShortListToTop: true,
                key: const Key('message-list'),
                controller: widget.scroll,
                reverse: true,
                center: _centerKey,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  // Grow towards newer messages below the stable reading origin.
                  // Negative scroll offsets are intentional and retained per session.
                  if (newerCount > 0)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontal,
                        0,
                        horizontal,
                        12,
                      ),
                      sliver: ChatReadingSliver.builder(
                        itemCount: newerCount,
                        findChildIndexCallback: (key) {
                          final position = key is ValueKey<String>
                              ? feed.positionOf(key.value)
                              : null;
                          return position != null && position < newerCount
                              ? newerCount - position - 1
                              : null;
                        },
                        itemBuilder: (_, index) => item(newerCount - index - 1),
                      ),
                    ),
                  SliverPadding(
                    key: _centerKey,
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      20,
                      horizontal,
                      newerCount > 0 ? 0 : 12,
                    ),
                    sliver: ChatReadingSliver.builder(
                      itemCount: messages.length - newerCount + 1,
                      findChildIndexCallback: (key) {
                        if (key == const ValueKey<int>(-1)) {
                          return messages.length - newerCount;
                        }
                        final position = key is ValueKey<String>
                            ? feed.positionOf(key.value)
                            : null;
                        return position != null && position >= newerCount
                            ? position - newerCount
                            : null;
                      },
                      itemBuilder: (_, index) =>
                          index == messages.length - newerCount
                          ? _boundary
                          : item(index + newerCount),
                    ),
                  ),
                ],
              ),
            );
            if (newerCount > 0) return scrollView;
            return Scrollbar(
              key: const Key('message-scrollbar'),
              controller: widget.scroll,
              thumbVisibility: false,
              thickness: _usesMobileWorkspace(MediaQuery.sizeOf(context).width)
                  ? 3
                  : 6,
              radius: const Radius.circular(3),
              scrollbarOrientation: ScrollbarOrientation.right,
              child: scrollView,
            );
          }(),
        ),
      );
    },
  );
}

class _NewerHistoryStatus extends ConsumerWidget {
  const _NewerHistoryStatus({required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final newer = ref.watch(chatSessionProvider(id).select((s) => s.newer));
    if (!newer.loading && newer.error == null) return const SizedBox.shrink();
    return Material(
      color: mint,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                newer.loading ? '正在接续新消息…' : newer.error!,
                style: const TextStyle(fontSize: 12, color: ink),
              ),
            ),
            if (!newer.loading && !newer.hasExpiredGap)
              TextButton(
                key: const Key('newer-retry'),
                onPressed: () =>
                    ref.read(chatSessionProvider(id).notifier).loadNewer(),
                child: const Text('重试'),
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageItem extends ConsumerStatefulWidget {
  const _MessageItem({
    super.key,
    required this.id,
    required this.conversation,
    this.entrance,
  });
  final String id;
  final Conversation conversation;
  final _MessageEntranceTicket? entrance;

  @override
  ConsumerState<_MessageItem> createState() => _MessageItemState();
}

class _MessageItemState extends ConsumerState<_MessageItem> {
  ListProviderRegistry? _registry;
  MessageSlotValueNotifier? _messageNotifier;
  ChatMessage? _lastMessage;
  bool _tickerEnabled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled == _tickerEnabled) return;
    _tickerEnabled = enabled;
    if (enabled) {
      _attach(widget.conversation.id, widget.id);
    } else {
      _detach(widget.conversation.id, widget.id);
    }
  }

  @override
  void didUpdateWidget(covariant _MessageItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_tickerEnabled &&
        (oldWidget.conversation.id != widget.conversation.id ||
            oldWidget.id != widget.id)) {
      _detach(oldWidget.conversation.id, oldWidget.id);
      _attach(widget.conversation.id, widget.id);
    }
  }

  @override
  void dispose() {
    _detach(widget.conversation.id, widget.id);
    super.dispose();
  }

  void _attach(int conversationId, String messageId) {
    final registry = ref.read(listProviderRegistryProvider);
    final store = ref.read(timelineStoreProvider(conversationId));
    _registry = registry;
    final notifier = registry.acquireMessage(
      conversationId,
      messageId,
      () => store.message(messageId),
    );
    _messageNotifier = notifier;
    _lastMessage = notifier.value;
  }

  void _detach(int conversationId, String messageId) {
    final notifier = _messageNotifier;
    final registry = _registry;
    if (notifier != null) _lastMessage = notifier.value;
    _messageNotifier = null;
    if (notifier != null && registry != null) {
      registry.releaseMessage(conversationId, messageId, notifier);
    }
  }

  Widget _buildBubble(ChatMessage? message) {
    if (message == null) return const SizedBox.shrink();
    _lastMessage = message;
    final bubble = RepaintBoundary(
      child: _MessageBubble(
        key: ValueKey(widget.id),
        message: message,
        conversation: widget.conversation,
      ),
    );
    return widget.entrance == null
        ? bubble
        : _MessageEntrance(
            key: ValueKey('message-entrance-${widget.id}'),
            ticket: widget.entrance!,
            child: bubble,
          );
  }

  @override
  Widget build(BuildContext context) {
    final notifier = _messageNotifier;
    if (notifier == null) return _buildBubble(_lastMessage);
    return ValueListenableBuilder<ChatMessage?>(
      valueListenable: notifier,
      builder: (context, message, _) => _buildBubble(message),
    );
  }
}

