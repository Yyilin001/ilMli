import 'dart:collection';

import 'chat_engine.dart';
import 'conversation_index.dart';
import 'models.dart';

/// A row's visible state, excluding sort sequence and sub-minute timestamps.
class ConversationRowState {
  const ConversationRowState(this.item, this.selected);
  final Conversation item;
  final bool selected;

  bool sameDisplay(ConversationRowState other) =>
      selected == other.selected &&
      item.id == other.item.id &&
      item.name == other.item.name &&
      item.remark == other.item.remark &&
      item.preview == other.item.preview &&
      item.unread == other.item.unread &&
      item.pinned == other.item.pinned &&
      item.muted == other.item.muted &&
      item.isGroup == other.item.isGroup &&
      item.updatedAt.hour == other.item.updatedAt.hour &&
      item.updatedAt.minute == other.item.updatedAt.minute;
}

/// Pure indexed projection. It stores no listeners and never publishes state.
/// Riverpod notifiers own mutations and all UI notifications.
class ConversationStore {
  ConversationStore(this.engine) {
    rowCount = engine.conversationCount;
    _view = _ConversationView(this);
  }
  final ChatEngine engine;
  late int rowCount;
  late final List<Conversation> _view;
  String _query = '';
  bool _unreadOnly = false;
  bool _isFrozen = false;
  // Fast-path flat ID snapshot used when frozen without active filters:
  // O(1) rowAt, O(1) content-only refresh, O(1) unfreeze, zero treap rebuild.
  List<int>? _frozenOrderedIds;
  Set<int>? _frozenIdSet;
  // Used only when frozen AND filtered simultaneously.
  Map<int, int>? _frozenRanks;
  ConversationIndex? _projection;
  final Map<int, Conversation> _members = {};

  List<Conversation> get value => _view;
  bool get isFrozen => _isFrozen;

  Conversation _at(int index) {
    final frozenIds = _frozenOrderedIds;
    if (frozenIds != null) return engine.conversation(frozenIds[index]);
    return _projection?.at(index) ?? engine.conversationAt(index);
  }

  Iterable<Conversation> get _values {
    final frozenIds = _frozenOrderedIds;
    if (frozenIds != null) {
      return frozenIds.map(engine.conversation);
    }
    return _projection?.values ?? engine.orderedConversations;
  }

  bool _matches(Conversation item) =>
      (!_unreadOnly || item.unread > 0) &&
      (_query.isEmpty ||
          item.name.toLowerCase().contains(_query) ||
          item.remark.toLowerCase().contains(_query) ||
          item.id.toString().contains(_query));

  void setFilter({required String query, required bool unreadOnly}) {
    final normalized = query.trim().toLowerCase();
    if (normalized == _query && unreadOnly == _unreadOnly) return;
    _query = normalized;
    _unreadOnly = unreadOnly;
    if (_isFrozen && (_query.isNotEmpty || _unreadOnly) && _frozenRanks == null) {
      _materializeFrozenRanks();
    }
    _rebuildProjection();
  }

  void setOrderFrozen(bool frozen) {
    if (frozen == _isFrozen) return;
    _isFrozen = frozen;
    if (!frozen) {
      _frozenOrderedIds = null;
      _frozenIdSet = null;
      _frozenRanks = null;
      if (_query.isEmpty && !_unreadOnly) {
        _projection = null;
        _members.clear();
        _updateCount();
      } else {
        _rebuildProjection();
      }
      return;
    }
    if (_query.isEmpty && !_unreadOnly) {
      // Unfiltered freeze fast path: single flat Int32List copy, zero Treap rebuild.
      _frozenOrderedIds = engine.copyOrderedConversationIds().toList(growable: true);
      _frozenIdSet = null;
      _frozenRanks = null;
      _projection = null;
      _members.clear();
      _updateCount();
    } else {
      _materializeFrozenRanks();
      _rebuildProjection();
    }
  }

  void _materializeFrozenRanks() {
    final existing = _frozenOrderedIds;
    if (existing != null) {
      _frozenRanks = {
        for (var i = 0; i < existing.length; i++) existing[i]: i,
      };
      _frozenOrderedIds = null;
      _frozenIdSet = null;
      return;
    }
    var position = 0;
    _frozenRanks = {
      for (final item in engine.orderedConversations) item.id: position++,
    };
  }

  void _rebuildProjection() {
    _members.clear();
    if (_query.isEmpty && !_unreadOnly && !_isFrozen) {
      _projection = null;
      _frozenOrderedIds = null;
      _frozenIdSet = null;
      _updateCount();
      return;
    }
    if (_query.isEmpty && !_unreadOnly && _isFrozen) {
      _projection = null;
      if (_frozenOrderedIds == null) {
        final ranks = _frozenRanks;
        if (ranks != null) {
          final ids = engine.copyOrderedConversationIds().toList(growable: true);
          ids.sort((a, b) => (ranks[a] ?? ranks.length).compareTo(ranks[b] ?? ranks.length));
          _frozenOrderedIds = ids;
        } else {
          _frozenOrderedIds = engine.copyOrderedConversationIds().toList(growable: true);
        }
        _frozenIdSet = null;
      }
      _updateCount();
      return;
    }

    _frozenOrderedIds = null;
    _frozenIdSet = null;
    final ranks = _frozenRanks;
    final matched = <Conversation>[];
    for (final item in engine.orderedConversations) {
      if (_matches(item)) {
        _members[item.id] = item;
        matched.add(item);
      }
    }
    final nextProjection = ConversationIndex(
      compare: ranks == null
          ? null
          : (a, b) => ranks[a.id]!.compareTo(ranks[b.id]!),
    );
    if (ranks != null) {
      matched.sort((a, b) => ranks[a.id]!.compareTo(ranks[b.id]!));
    }
    nextProjection.rebuildFromSorted(matched);
    _projection = nextProjection;
    _updateCount();
  }

  /// Update the projection using only dirty IDs. No list-wide copying.
  /// Returns `true` if row membership or ordering changed.
  bool refresh(Set<int> changedIds) {
    final frozenIds = _frozenOrderedIds;
    if (frozenIds != null) {
      var membershipChanged = false;
      // Fast path: if total listed count didn't change and every dirty ID is
      // still listed and already tracked, no structural change occurred.
      final engineCount = engine.conversationCount;
      if (engineCount == frozenIds.length && _frozenIdSet == null) {
        var allListed = true;
        for (final id in changedIds) {
          if (!engine.isListed(id)) {
            allListed = false;
            break;
          }
        }
        if (allListed) {
          return false;
        }
      }
      final idSet = _frozenIdSet ??= frozenIds.toSet();
      var removedAny = false;
      for (final id in changedIds) {
        final listed = engine.isListed(id);
        if (!listed) {
          if (idSet.remove(id)) {
            removedAny = true;
            membershipChanged = true;
          }
        } else if (idSet.add(id)) {
          frozenIds.add(id);
          membershipChanged = true;
        }
      }
      if (removedAny) {
        frozenIds.removeWhere((id) => !idSet.contains(id));
      }
      _updateCount();
      return membershipChanged;
    }

    final projection = _projection;
    if (projection != null) {
      var changed = false;
      for (final id in changedIds) {
        if (!engine.isListed(id)) {
          final old = _members.remove(id);
          if (old != null) {
            projection.remove(old);
            changed = true;
          }
          continue;
        }
        final ranks = _frozenRanks;
        if (ranks != null) ranks.putIfAbsent(id, () => ranks.length);
        final old = _members.remove(id);
        if (old != null) projection.remove(old);
        final next = engine.conversation(id);
        if (_matches(next)) {
          _members[id] = next;
          projection.insert(next);
          if (old == null || old.id != next.id) changed = true;
        } else if (old != null) {
          changed = true;
        }
      }
      _updateCount();
      return changed || _frozenRanks == null;
    }
    _updateCount();
    return engine.lastBatchChangedOrder;
  }

  /// Returns a contiguous slice `[start, start + count)` in a single
  /// O(log N + K) traversal instead of K independent O(log N) [rowAt] calls.
  List<ConversationRowState> rowsSlice(int start, int count) {
    if (count <= 0 || start >= rowCount) return const [];
    final clampedStart = start < 0 ? 0 : start;
    final available = rowCount - clampedStart;
    final take = count < available ? count : available;
    final activeId = engine.activeId;
    final frozenIds = _frozenOrderedIds;
    if (frozenIds != null) {
      return List<ConversationRowState>.generate(take, (i) {
        final item = engine.conversation(frozenIds[clampedStart + i]);
        return ConversationRowState(item, item.id == activeId);
      }, growable: false);
    }
    final items =
        _projection?.slice(clampedStart, take) ??
        engine.conversationSlice(clampedStart, take);
    return List<ConversationRowState>.generate(items.length, (i) {
      final item = items[i];
      return ConversationRowState(item, item.id == activeId);
    }, growable: false);
  }

  ConversationRowState? _stateAt(int index) {
    if (index >= rowCount) return null;
    final item = _at(index);
    return ConversationRowState(item, item.id == engine.activeId);
  }

  void _updateCount() {
    rowCount =
        _frozenOrderedIds?.length ??
        _projection?.length ??
        engine.conversationCount;
  }

  ConversationRowState? rowAt(int index) => _stateAt(index);
}

class _ConversationView extends ListBase<Conversation> {
  _ConversationView(this.feed);
  final ConversationStore feed;
  @override
  int get length => feed.rowCount;
  @override
  set length(int value) =>
      throw UnsupportedError('Read-only conversation view');
  @override
  Conversation operator [](int index) => feed._at(index);
  @override
  void operator []=(int index, Conversation value) =>
      throw UnsupportedError('Read-only conversation view');
  @override
  Iterator<Conversation> get iterator => feed._values.iterator;
}
