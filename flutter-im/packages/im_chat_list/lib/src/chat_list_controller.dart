import 'dart:async';

import 'package:flutter/widgets.dart';

/// Semantic controller for [BidirectionalChatListView] that hides negative
/// `minScrollExtent` / `center` sliver arithmetic behind intent-driven APIs.
class ChatListController<K> extends ChangeNotifier {
  ChatListController({
    ScrollController? scrollController,
    this.atLatestThreshold = 48.0,
  }) : _ownsScrollController = scrollController == null,
       scrollController = scrollController ?? ScrollController() {
    this.scrollController.addListener(_onScrollChanged);
  }

  final ScrollController scrollController;
  final bool _ownsScrollController;

  /// Distance in logical pixels from `minScrollExtent` still considered "at latest".
  final double atLatestThreshold;

  K? _anchorKey;
  double? _pendingAnchorAlignment;
  bool _isAtLatest = true;
  int _unseenNewerCount = 0;
  bool _loadingOlder = false;
  bool _loadingNewer = false;

  /// Current `center` anchor item key (`null` = normal latest-anchored mode).
  K? get anchorKey => _anchorKey;

  /// Consumes any pending post-layout alignment requested by [jumpToItem].
  double? takePendingAnchorAlignment() {
    final value = _pendingAnchorAlignment;
    _pendingAnchorAlignment = null;
    return value;
  }

  /// Whether the viewport is currently within [atLatestThreshold] of the latest message.
  bool get isAtLatest => _isAtLatest;

  /// Number of newer items arrived while the user was scrolled away from latest.
  int get unseenNewerCount => _unseenNewerCount;

  /// True while an older-page load callback is in flight.
  bool get isLoadingOlder => _loadingOlder;

  /// True while a newer-page load callback is in flight.
  bool get isLoadingNewer => _loadingNewer;

  bool get hasClients => scrollController.hasClients;

  /// Computes the true scroll offset of the latest message (handles negative `minScrollExtent`).
  double get latestScrollOffset {
    if (!scrollController.hasClients) return 0;
    final minExtent = scrollController.position.minScrollExtent;
    return minExtent.isFinite ? minExtent : 0;
  }

  /// Jumps immediately to the newest message, clearing any reading anchor and unseen count.
  void jumpToLatest() {
    final anchorChanged = _anchorKey != null;
    final unseenChanged = _unseenNewerCount != 0;
    _anchorKey = null;
    _pendingAnchorAlignment = null;
    _unseenNewerCount = 0;
    _isAtLatest = true;
    if (anchorChanged || unseenChanged) {
      notifyListeners();
    }
    if (scrollController.hasClients) {
      scrollController.jumpTo(anchorChanged ? 0 : latestScrollOffset);
    }
  }

  /// Smoothly animates to the newest message, clearing any reading anchor and unseen count.
  Future<void> animateToLatest({
    Duration duration = const Duration(milliseconds: 260),
    Curve curve = Curves.easeOutCubic,
  }) async {
    final anchorChanged = _anchorKey != null;
    _anchorKey = null;
    _pendingAnchorAlignment = null;
    _unseenNewerCount = 0;
    _isAtLatest = true;
    notifyListeners();
    if (!scrollController.hasClients) return;
    final target = anchorChanged ? 0.0 : latestScrollOffset;
    if ((scrollController.offset - target).abs() < 1.0) {
      scrollController.jumpTo(target);
      return;
    }
    await scrollController.animateTo(target, duration: duration, curve: curve);
  }

  /// O(1) exact jump to any item [key] by promoting it to the `center` sliver origin.
  ///
  /// [alignment] positions the target item vertically within the viewport:
  /// `0.0` = near the top edge, `0.3` = upper-middle (default, ideal for search hits),
  /// `1.0` = bottom edge. Automatically clamped to `[minScrollExtent, maxScrollExtent]`.
  void jumpToItem(K key, {double alignment = 0.3}) {
    _anchorKey = key;
    _pendingAnchorAlignment = alignment.clamp(0.0, 1.0);
    _isAtLatest = false;
    notifyListeners();
    if (scrollController.hasClients) {
      scrollController.jumpTo(0);
    }
  }

  /// Locks the reading anchor at [key] so newly arriving messages grow downward
  /// in the negative sliver without shifting the user's current reading position.
  void lockReadingAnchor(K key) {
    if (_anchorKey == key) return;
    _anchorKey = key;
    notifyListeners();
  }

  /// Releases any active reading anchor without forcing a scroll jump.
  void clearReadingAnchor() {
    if (_anchorKey == null) return;
    _anchorKey = null;
    notifyListeners();
  }

  /// Records newly arrived items while the user is reading older history.
  /// Automatically ignored if [isAtLatest] is true.
  void recordNewerItemsArrived(int count) {
    if (count <= 0 || _isAtLatest) return;
    _unseenNewerCount += count;
    notifyListeners();
  }

  void clearUnseenNewerCount() {
    if (_unseenNewerCount == 0) return;
    _unseenNewerCount = 0;
    notifyListeners();
  }

  /// Re-entrancy guarded trigger for loading older history.
  Future<void> triggerLoadOlder(Future<void> Function() loader) async {
    if (_loadingOlder) return;
    _loadingOlder = true;
    notifyListeners();
    try {
      await loader();
    } finally {
      _loadingOlder = false;
      notifyListeners();
    }
  }

  /// Re-entrancy guarded trigger for loading newer history.
  Future<void> triggerLoadNewer(Future<void> Function() loader) async {
    if (_loadingNewer) return;
    _loadingNewer = true;
    notifyListeners();
    try {
      await loader();
    } finally {
      _loadingNewer = false;
      notifyListeners();
    }
  }

  void _onScrollChanged() {
    if (!scrollController.hasClients) return;
    final pos = scrollController.position;
    if (!pos.hasPixels || !pos.hasContentDimensions) return;
    final distanceFromLatest = (pos.pixels - pos.minScrollExtent).abs();
    final nowAtLatest = distanceFromLatest <= atLatestThreshold;
    if (nowAtLatest != _isAtLatest || (nowAtLatest && _unseenNewerCount > 0)) {
      _isAtLatest = nowAtLatest;
      if (nowAtLatest) {
        _unseenNewerCount = 0;
      }
      notifyListeners();
    }
  }

  @override
  void dispose() {
    scrollController.removeListener(_onScrollChanged);
    if (_ownsScrollController) {
      scrollController.dispose();
    }
    super.dispose();
  }
}
