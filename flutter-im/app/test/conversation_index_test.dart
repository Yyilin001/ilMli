import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_im/core/chat_engine.dart';
import 'package:flutter_im/core/conversation_index.dart';
import 'package:flutter_im/core/conversation_store.dart';
import 'package:flutter_im/core/models.dart';
import 'package:flutter_im/state/list_providers.dart';

Conversation _conv(
  int id, {
  bool pinned = false,
  int sequence = 0,
  int unread = 0,
  String? preview,
}) {
  return Conversation(
    id: id,
    name: '会话 $id',
    preview: preview ?? 'preview $sequence',
    updatedAt: DateTime.fromMillisecondsSinceEpoch(sequence * 1000),
    unread: unread,
    pinned: pinned,
    sequence: sequence,
  );
}

int _compare(Conversation a, Conversation b) {
  if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
  final recent = b.sequence.compareTo(a.sequence);
  return recent != 0 ? recent : a.id.compareTo(b.id);
}

void main() {
  test('flat-arena ConversationIndex matches sorted list across fuzz ops, rankOf, slice, and rebuildFromSorted', () {
    final index = ConversationIndex();
    final oracle = <int, Conversation>{};
    final rng = Random(2026);

    for (var step = 0; step < 1000; step++) {
      final id = rng.nextInt(150);
      final op = rng.nextInt(3);
      if (op == 0 && oracle.containsKey(id)) {
        index.remove(oracle.remove(id)!);
      } else {
        if (oracle.containsKey(id)) {
          index.remove(oracle[id]!);
        }
        final next = _conv(
          id,
          pinned: rng.nextInt(8) == 0,
          sequence: step,
          unread: rng.nextInt(20),
        );
        oracle[id] = next;
        index.insert(next);
      }
    }

    final sorted = oracle.values.toList()..sort(_compare);
    expect(index.length, sorted.length);
    for (var i = 0; i < sorted.length; i++) {
      expect(index.at(i).id, sorted[i].id);
      expect(index.rankOf(sorted[i]), i);
    }
    expect(index.slice(10, 25).map((c) => c.id), sorted.sublist(10, 35).map((c) => c.id));
    expect(index.copyOrderedIds().toList(), sorted.map((c) => c.id).toList());

    // O(N) Cartesian rebuildFromSorted (both sorted and shuffled fallback)
    final rebuilt = ConversationIndex();
    rebuilt.rebuildFromSorted(sorted);
    expect(rebuilt.length, sorted.length);
    expect(rebuilt.copyOrderedIds().toList(), sorted.map((c) => c.id).toList());

    final shuffled = List<Conversation>.of(sorted)..shuffle(rng);
    rebuilt.rebuildFromSorted(shuffled);
    expect(rebuilt.copyOrderedIds().toList(), sorted.map((c) => c.id).toList());
  });

  test('ConversationStore unfiltered freeze fast path skips structural rebuilds on content updates', () {
    final engine = ChatEngine.empty();
    for (var i = 0; i < 2000; i++) {
      engine.upsertExternalConversation(_conv(i, pinned: i < 3));
    }
    engine.takeChangedConversationIds();
    final store = ConversationStore(engine);
    final initialOrder = store.value.map((c) => c.id).toList();

    store.setOrderFrozen(true);
    expect(store.isFrozen, isTrue);
    expect(store.rowCount, 2000);

    // Offscreen message arrives while frozen: order stays fixed & structureChanged == false
    engine.receive(
      ChatMessage(
        id: 'frozen-msg-1',
        conversationId: 1999,
        text: 'new',
        timestamp: DateTime.now(),
      ),
    );
    final structureChanged = store.refresh(engine.takeChangedConversationIds());
    expect(structureChanged, isFalse);
    expect(store.value.map((c) => c.id).toList(), initialOrder);
    expect(store.rowAt(initialOrder.indexOf(1999))?.item.preview, 'new');

    // Unfreezing restores live order with 1999 promoted right after pinned items
    store.setOrderFrozen(false);
    expect(store.isFrozen, isFalse);
    final unpinnedStart = store.value.indexWhere((c) => !c.pinned);
    expect(store.rowAt(unpinnedStart)?.item.id, 1999);
  });

  test('ListProviderRegistry ValueNotifier pools ref-count cleanly and short-circuit identical display', () {
    final registry = ListProviderRegistry();
    final initial = ConversationRowState(
      _conv(7, sequence: 1, unread: 1, preview: 'same'),
      false,
    );
    final n1 = registry.acquireRow(0, () => initial);
    final n2 = registry.acquireRow(0, () => initial);
    expect(identical(n1, n2), isTrue);
    expect(registry.rowCount, 1);

    var notifications = 0;
    n1.addListener(() => notifications++);
    // Different sequence only, same visible display -> 0 notifications
    n1.commit(
      ConversationRowState(
        _conv(7, sequence: 2, unread: 1, preview: 'same'),
        false,
      ),
    );
    expect(notifications, 0);

    // Unread changed -> 1 notification
    n1.commit(
      ConversationRowState(
        _conv(7, sequence: 3, unread: 2, preview: 'same'),
        false,
      ),
    );
    expect(notifications, 1);

    registry.releaseRow(0, n1);
    expect(registry.rowCount, 1);
    registry.releaseRow(0, n2);
    expect(registry.rowCount, 0);

    final m1 = registry.acquireMessage(7, 'msg-1', () => null);
    expect(registry.messageCount(7), 1);
    registry.releaseMessage(7, 'msg-1', m1);
    expect(registry.messageCount(7), 0);
  });
}
