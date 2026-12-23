import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/conversation_store.dart';
import '../core/models.dart';
import 'resources.dart';

final totalUnreadProvider =
    NotifierProvider.autoDispose<TotalUnreadNotifier, int>(
      TotalUnreadNotifier.new,
    );

class TotalUnreadNotifier extends Notifier<int> {
  @override
  int build() => ref.watch(engineProvider).totalUnread;
  void _commit(int value) {
    if (state != value) state = value;
  }
}

typedef MessageKey = ({int conversationId, String messageId});

/// Lightweight [ValueNotifier] for a mounted conversation list slot.
///
/// Bypasses Riverpod provider-graph overhead on the 120Hz / 5000 msg/s hot path
/// while preserving `sameDisplay` short-circuiting.
class ConversationSlotValueNotifier
    extends ValueNotifier<ConversationRowState?> {
  ConversationSlotValueNotifier(super.value);

  int _refCount = 0;

  int? get displayedConversationId => value?.item.id;

  void commit(ConversationRowState? next) {
    final previous = value;
    if (next == null
        ? previous != null
        : previous == null || !previous.sameDisplay(next)) {
      value = next;
    }
  }
}

/// Lightweight [ValueNotifier] for a mounted message bubble.
class MessageSlotValueNotifier extends ValueNotifier<ChatMessage?> {
  MessageSlotValueNotifier(super.value);

  int _refCount = 0;

  void commit(ChatMessage? next) {
    if (value != next) {
      value = next;
    }
  }
}

/// Handles to live UI slot listeners, maintained by widget mount/dispose and
/// Riverpod autoDispose lifecycles. Zero global broadcast on offscreen updates.
class ListProviderRegistry {
  final Map<int, ConversationRowNotifier> _rows = {};
  final Map<int, Map<String, MessageNotifier>> _messages = {};
  final Map<int, ConversationSlotValueNotifier> _rowNotifiers = {};
  final Map<int, Map<String, MessageSlotValueNotifier>> _messageNotifiers = {};

  int get rowCount => _rowNotifiers.isNotEmpty ? _rowNotifiers.length : _rows.length;

  int messageCount(int conversationId) {
    final poolCount = _messageNotifiers[conversationId]?.length ?? 0;
    if (poolCount > 0) return poolCount;
    return _messages[conversationId]?.length ?? 0;
  }

  ConversationSlotValueNotifier acquireRow(
    int index,
    ConversationRowState? Function() initial,
  ) {
    final existing = _rowNotifiers[index];
    if (existing != null) {
      existing._refCount++;
      return existing;
    }
    final created = ConversationSlotValueNotifier(initial()).._refCount = 1;
    _rowNotifiers[index] = created;
    return created;
  }

  void releaseRow(int index, ConversationSlotValueNotifier notifier) {
    if (!identical(_rowNotifiers[index], notifier)) return;
    notifier._refCount--;
    if (notifier._refCount <= 0) {
      _rowNotifiers.remove(index);
      notifier.dispose();
    }
  }

  MessageSlotValueNotifier acquireMessage(
    int conversationId,
    String messageId,
    ChatMessage? Function() initial,
  ) {
    final bucket = _messageNotifiers.putIfAbsent(conversationId, () => {});
    final existing = bucket[messageId];
    if (existing != null) {
      existing._refCount++;
      return existing;
    }
    final created = MessageSlotValueNotifier(initial()).._refCount = 1;
    bucket[messageId] = created;
    return created;
  }

  void releaseMessage(
    int conversationId,
    String messageId,
    MessageSlotValueNotifier notifier,
  ) {
    final bucket = _messageNotifiers[conversationId];
    if (bucket == null || !identical(bucket[messageId], notifier)) return;
    notifier._refCount--;
    if (notifier._refCount <= 0) {
      bucket.remove(messageId);
      if (bucket.isEmpty) _messageNotifiers.remove(conversationId);
      notifier.dispose();
    }
  }

  void disposeAll() {
    for (final notifier in _rowNotifiers.values) {
      notifier.dispose();
    }
    _rowNotifiers.clear();
    for (final bucket in _messageNotifiers.values) {
      for (final notifier in bucket.values) {
        notifier.dispose();
      }
    }
    _messageNotifiers.clear();
  }
}

final listProviderRegistryProvider = Provider<ListProviderRegistry>((ref) {
  final registry = ListProviderRegistry();
  ref.onDispose(registry.disposeAll);
  return registry;
});

final conversationRowProvider = NotifierProvider.autoDispose
    .family<ConversationRowNotifier, ConversationRowState?, int>(
      ConversationRowNotifier.new,
    );

class ConversationRowNotifier extends Notifier<ConversationRowState?> {
  ConversationRowNotifier(this.index);
  final int index;
  ConversationRowState? _display;
  int? get displayedConversationId => _display?.item.id;
  @override
  ConversationRowState? build() {
    final store = ref.watch(conversationStoreProvider);
    final registry = ref.watch(listProviderRegistryProvider);
    registry._rows[index] = this;
    ref.onDispose(() {
      if (identical(registry._rows[index], this)) registry._rows.remove(index);
    });
    return _display = store.rowAt(index);
  }

  void _commit(ConversationRowState? next) {
    // Compare the last published snapshot without flushing Riverpod state for
    // every mounted row on every incoming message.
    final previous = _display;
    if (next == null
        ? previous != null
        : previous == null || !previous.sameDisplay(next)) {
      _display = next;
      state = next;
    }
  }
}

// The heading counts all listed chats even when search or unread filters are active.
final totalConversationCountProvider = Provider<int>(
  (ref) => ref.watch(engineProvider).conversationCount,
);

final conversationCountProvider =
    NotifierProvider.autoDispose<ConversationCountNotifier, int>(
      ConversationCountNotifier.new,
    );

class ConversationCountNotifier extends Notifier<int> {
  @override
  int build() => ref.watch(conversationStoreProvider).rowCount;
  void _commit(int next) => state = next;
}

final messageProvider = NotifierProvider.autoDispose
    .family<MessageNotifier, ChatMessage?, MessageKey>(MessageNotifier.new);

class MessageNotifier extends Notifier<ChatMessage?> {
  MessageNotifier(this.key);
  final MessageKey key;
  @override
  ChatMessage? build() {
    final store = ref.watch(timelineStoreProvider(key.conversationId));
    final registry = ref.watch(listProviderRegistryProvider);
    registry._messages.putIfAbsent(
      key.conversationId,
      () => {},
    )[key.messageId] = this;
    ref.onDispose(() {
      final messages = registry._messages[key.conversationId];
      if (identical(messages?[key.messageId], this)) {
        messages?.remove(key.messageId);
      }
      if (messages?.isEmpty ?? false) {
        registry._messages.remove(key.conversationId);
      }
    });
    return store.message(key.messageId);
  }

  void _commit(ChatMessage? next) => state = next;
}

/// All timeline writes go through this notifier. Its public state is only the
/// structural revision; content-only changes update the matching message slot.
final timelineStructureProvider = NotifierProvider.autoDispose
    .family<TimelineStructureNotifier, int, int>(TimelineStructureNotifier.new);

class TimelineStructureNotifier extends Notifier<int> {
  TimelineStructureNotifier(this.id);
  final int id;
  String? lastLiveMessageId;
  @override
  int build() {
    lastLiveMessageId = null;
    return ref.watch(timelineStoreProvider(id)).structure;
  }

  void replace(List<ChatMessage> messages, {String? liveMessageId}) {
    final store = ref.read(timelineStoreProvider(id));
    final delta = store.replace(messages);
    lastLiveMessageId = liveMessageId;
    final registry = ref.read(listProviderRegistryProvider);
    final valueBucket = registry._messageNotifiers[id];
    final providerBucket = registry._messages[id];
    for (final messageId in delta.changedIds) {
      final next = store.message(messageId);
      valueBucket?[messageId]?.commit(next);
      providerBucket?[messageId]?._commit(next);
    }
    if (delta.structureChanged) state = store.structure;
  }
}

class ConversationListState {
  const ConversationListState({
    this.query = '',
    this.unreadOnly = false,
    this.frozen = false,
  });
  final String query;
  final bool unreadOnly, frozen;
}

final conversationListProvider =
    NotifierProvider<ConversationListNotifier, ConversationListState>(
      ConversationListNotifier.new,
    );

class ConversationListNotifier extends Notifier<ConversationListState> {
  @override
  ConversationListState build() => const ConversationListState();

  void _publishRows(
    int previousCount, {
    Set<int>? changedIds,
    bool structureChanged = true,
  }) {
    if (ref.read(totalUnreadProvider.exists)) {
      ref
          .read(totalUnreadProvider.notifier)
          ._commit(ref.read(engineProvider).totalUnread);
    }
    final store = ref.read(conversationStoreProvider);
    if (store.rowCount != previousCount &&
        ref.read(conversationCountProvider.exists)) {
      ref.read(conversationCountProvider.notifier)._commit(store.rowCount);
    }
    final registry = ref.read(listProviderRegistryProvider);
    final contentOnly = !structureChanged && changedIds != null;

    if (registry._rowNotifiers.isNotEmpty) {
      final valueRows = registry._rowNotifiers.entries.toList(growable: false);
      if (contentOnly) {
        for (final entry in valueRows) {
          final displayedId = entry.value.displayedConversationId;
          if (displayedId != null &&
              changedIds.contains(displayedId) &&
              identical(registry._rowNotifiers[entry.key], entry.value)) {
            entry.value.commit(store.rowAt(entry.key));
          }
        }
      } else {
        var minIdx = valueRows.first.key;
        var maxIdx = minIdx;
        for (var i = 1; i < valueRows.length; i++) {
          final k = valueRows[i].key;
          if (k < minIdx) minIdx = k;
          if (k > maxIdx) maxIdx = k;
        }
        final window = store.rowsSlice(minIdx, maxIdx - minIdx + 1);
        for (final entry in valueRows) {
          if (identical(registry._rowNotifiers[entry.key], entry.value)) {
            final offset = entry.key - minIdx;
            entry.value.commit(offset < window.length ? window[offset] : null);
          }
        }
      }
    }

    if (registry._rows.isNotEmpty) {
      final rows = registry._rows.entries.toList(growable: false);
      if (contentOnly) {
        for (final entry in rows) {
          final displayedId = entry.value.displayedConversationId;
          if (displayedId != null &&
              changedIds.contains(displayedId) &&
              identical(registry._rows[entry.key], entry.value)) {
            entry.value._commit(store.rowAt(entry.key));
          }
        }
      } else {
        var minIdx = rows.first.key;
        var maxIdx = minIdx;
        for (var i = 1; i < rows.length; i++) {
          final k = rows[i].key;
          if (k < minIdx) minIdx = k;
          if (k > maxIdx) maxIdx = k;
        }
        final window = store.rowsSlice(minIdx, maxIdx - minIdx + 1);
        for (final entry in rows) {
          if (identical(registry._rows[entry.key], entry.value)) {
            final offset = entry.key - minIdx;
            entry.value._commit(offset < window.length ? window[offset] : null);
          }
        }
      }
    }
  }

  void refresh(Set<int> changedIds) {
    final store = ref.read(conversationStoreProvider);
    final previousCount = store.rowCount;
    final structureChanged = store.refresh(changedIds);
    _publishRows(
      previousCount,
      changedIds: changedIds,
      structureChanged: structureChanged,
    );
  }

  void filter({String? query, bool? unreadOnly}) {
    final next = ConversationListState(
      query: (query ?? state.query).trim().toLowerCase(),
      unreadOnly: unreadOnly ?? state.unreadOnly,
      frozen: state.frozen,
    );
    final store = ref.read(conversationStoreProvider);
    final previousCount = store.rowCount;
    store.setFilter(query: next.query, unreadOnly: next.unreadOnly);
    _publishRows(previousCount);
    state = next;
  }

  void freeze(bool frozen) {
    if (state.frozen == frozen) return;
    final store = ref.read(conversationStoreProvider);
    final previousCount = store.rowCount;
    store.setOrderFrozen(frozen);
    _publishRows(previousCount);
    state = ConversationListState(
      query: state.query,
      unreadOnly: state.unreadOnly,
      frozen: frozen,
    );
  }

  void markAllRead() {
    final engine = ref.read(engineProvider)..markAllRead();
    refresh(engine.takeChangedConversationIds());
  }
}
