import 'dart:async';

import 'package:flutter/widgets.dart';

import 'chat_list_controller.dart';
import 'reading_viewport.dart';

/// Production-grade, zero-business-dependency bidirectional chat scroll list.
///
/// Expects [items] ordered newest-first (`items[0]` = latest message).
class BidirectionalChatListView<T, K> extends StatefulWidget {
  const BidirectionalChatListView({
    super.key,
    required this.items,
    required this.itemKey,
    required this.itemBuilder,
    required this.controller,
    this.olderBoundary,
    this.newerBoundary,
    this.horizontalPadding = 16,
    this.topPadding = 20,
    this.bottomPadding = 12,
    this.alignShortListToTop = true,
    this.preserveReadingPosition,
    this.physics,
    this.showScrollbar = true,
    this.scrollbarThickness,
    this.loadTriggerExtent = 240,
    this.onLoadOlder,
    this.onLoadNewer,
    this.onScrollNotification,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.onDrag,
    this.listKey,
    this.scrollbarKey,
  });

  /// Messages ordered newest-first (`items.first` is the newest message).
  final List<T> items;
  final K Function(T item) itemKey;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final ChatListController<K> controller;

  /// Optional widget rendered past the oldest message (e.g. loading spinner or "到顶了").
  final Widget? olderBoundary;

  /// Optional widget rendered past the newest message when viewing an older history window.
  final Widget? newerBoundary;

  final double horizontalPadding;
  final double topPadding;
  final double bottomPadding;

  /// When true and content is shorter than one viewport, aligns messages to the top.
  final bool alignShortListToTop;

  /// Overrides whether reading position is preserved across keyboard/reflow.
  /// Defaults to `controller.anchorKey != null`.
  final bool? preserveReadingPosition;

  final ScrollPhysics? physics;
  final bool showScrollbar;
  final double? scrollbarThickness;
  final double loadTriggerExtent;
  final Future<void> Function()? onLoadOlder;
  final Future<void> Function()? onLoadNewer;
  final bool Function(ScrollNotification notification)? onScrollNotification;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;
  final Key? listKey;
  final Key? scrollbarKey;

  @override
  State<BidirectionalChatListView<T, K>> createState() =>
      _BidirectionalChatListViewState<T, K>();
}

class _BidirectionalChatListViewState<T, K>
    extends State<BidirectionalChatListView<T, K>> {
  static const ValueKey<String> _centerKey = ValueKey<String>(
    'im-chat-list-center',
  );
  static const ValueKey<String> _olderBoundaryKey = ValueKey<String>(
    'im-chat-list-older-boundary',
  );
  static const ValueKey<String> _newerBoundaryKey = ValueKey<String>(
    'im-chat-list-newer-boundary',
  );

  Map<K, int> _indexByKey = <K, int>{};

  @override
  void initState() {
    super.initState();
    _rebuildIndex();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant BidirectionalChatListView<T, K> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    _rebuildIndex();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    final alignment = widget.controller.takePendingAnchorAlignment();
    if (alignment != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.controller.scrollController.hasClients) return;
        final pos = widget.controller.scrollController.position;
        if (!pos.hasViewportDimension || !pos.hasContentDimensions) return;
        final desired = -pos.viewportDimension * (1.0 - alignment);
        final clamped = desired.clamp(pos.minScrollExtent, pos.maxScrollExtent);
        if ((pos.pixels - clamped).abs() > 0.5) {
          widget.controller.scrollController.jumpTo(clamped);
        }
      });
    }
  }

  void _rebuildIndex() {
    final map = <K, int>{};
    for (var i = 0; i < widget.items.length; i++) {
      map[widget.itemKey(widget.items[i])] = i;
    }
    _indexByKey = map;
  }

  int _resolveNewerCount() {
    final anchor = widget.controller.anchorKey;
    if (anchor == null) return 0;
    final idx = _indexByKey[anchor];
    if (idx == null || idx <= 0) return 0;
    return idx;
  }

  bool _handleScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (widget.onLoadOlder != null &&
        metrics.extentAfter <= widget.loadTriggerExtent) {
      unawaited(widget.controller.triggerLoadOlder(widget.onLoadOlder!));
    }
    if (widget.onLoadNewer != null &&
        metrics.extentBefore <= widget.loadTriggerExtent) {
      unawaited(widget.controller.triggerLoadNewer(widget.onLoadNewer!));
    }
    return widget.onScrollNotification?.call(notification) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final newerCount = _resolveNewerCount();
    final olderCount = items.length - newerCount;
    final hasOlderBoundary = widget.olderBoundary != null;
    final hasNewerBoundary = widget.newerBoundary != null && newerCount > 0;
    final preserveReading =
        widget.preserveReadingPosition ?? (widget.controller.anchorKey != null);

    Widget buildRow(int logicalIndex) {
      final item = items[logicalIndex];
      final key = widget.itemKey(item);
      return KeyedSubtree(
        key: ValueKey<K>(key),
        child: widget.itemBuilder(context, item, logicalIndex),
      );
    }

    Widget scrollView = ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ChatReadingScrollView(
        key: widget.listKey,
        controller: widget.controller.scrollController,
        reverse: true,
        center: _centerKey,
        physics: widget.physics,
        preserveReadingPosition: preserveReading,
        alignShortListToTop: widget.alignShortListToTop,
        keyboardDismissBehavior: widget.keyboardDismissBehavior,
        slivers: [
          if (newerCount > 0)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                widget.horizontalPadding,
                0,
                widget.horizontalPadding,
                widget.bottomPadding,
              ),
              sliver: ChatReadingSliver.builder(
                itemCount: newerCount + (hasNewerBoundary ? 1 : 0),
                findChildIndexCallback: (key) {
                  if (hasNewerBoundary && key == _newerBoundaryKey) {
                    return newerCount;
                  }
                  if (key is ValueKey<K>) {
                    final pos = _indexByKey[key.value];
                    if (pos != null && pos < newerCount) {
                      return newerCount - pos - 1;
                    }
                  }
                  return null;
                },
                itemBuilder: (_, index) {
                  if (hasNewerBoundary && index == newerCount) {
                    return KeyedSubtree(
                      key: _newerBoundaryKey,
                      child: widget.newerBoundary!,
                    );
                  }
                  return buildRow(newerCount - index - 1);
                },
              ),
            ),
          SliverPadding(
            key: _centerKey,
            padding: EdgeInsets.fromLTRB(
              widget.horizontalPadding,
              widget.topPadding,
              widget.horizontalPadding,
              newerCount > 0 ? 0 : widget.bottomPadding,
            ),
            sliver: ChatReadingSliver.builder(
              itemCount: olderCount + (hasOlderBoundary ? 1 : 0),
              findChildIndexCallback: (key) {
                if (hasOlderBoundary && key == _olderBoundaryKey) {
                  return olderCount;
                }
                if (key is ValueKey<K>) {
                  final pos = _indexByKey[key.value];
                  if (pos != null && pos >= newerCount) {
                    return pos - newerCount;
                  }
                }
                return null;
              },
              itemBuilder: (_, index) {
                if (hasOlderBoundary && index == olderCount) {
                  return KeyedSubtree(
                    key: _olderBoundaryKey,
                    child: widget.olderBoundary!,
                  );
                }
                return buildRow(index + newerCount);
              },
            ),
          ),
        ],
      ),
    );

    // Only wrap with RawScrollbar when not in negative-extent center mode to avoid
    // native scrollbar thumb jump on negative minScrollExtent.
    if (widget.showScrollbar && newerCount == 0) {
      scrollView = RawScrollbar(
        key: widget.scrollbarKey,
        controller: widget.controller.scrollController,
        thumbVisibility: false,
        thickness: widget.scrollbarThickness ?? 3,
        radius: const Radius.circular(3),
        scrollbarOrientation: ScrollbarOrientation.right,
        child: scrollView,
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      child: scrollView,
    );
  }
}
