import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'resources.dart';
import 'list_providers.dart';
import 'session_cache.dart';

class ChatNavigationTarget {
  const ChatNavigationTarget({
    required this.slotId,
    this.targetServerMessageId,
    this.targetSequence,
    this.openRoute = true,
    required this.requestId,
  });

  final int slotId;
  final String? targetServerMessageId;
  final int? targetSequence;
  final bool openRoute;
  final int requestId;
}

final pendingChatNavigationProvider = NotifierProvider<
  PendingChatNavigationNotifier,
  ChatNavigationTarget?
>(PendingChatNavigationNotifier.new);

class PendingChatNavigationNotifier extends Notifier<ChatNavigationTarget?> {
  int _nextId = 0;

  @override
  ChatNavigationTarget? build() => null;

  void navigateTo({
    required int slotId,
    String? targetServerMessageId,
    int? targetSequence,
    bool openRoute = true,
  }) {
    state = ChatNavigationTarget(
      slotId: slotId,
      targetServerMessageId: targetServerMessageId,
      targetSequence: targetSequence,
      openRoute: openRoute,
      requestId: ++_nextId,
    );
  }

  void clearIfMatches(int requestId) {
    if (state?.requestId == requestId) {
      state = null;
    }
  }
}

final selectedConversationProvider =
    NotifierProvider<SelectedConversationNotifier, int?>(
      SelectedConversationNotifier.new,
    );

class SelectedConversationNotifier extends Notifier<int?> {
  @override
  int? build() => ref.watch(engineProvider).activeId;
  void select(int? id) {
    final engine = ref.read(engineProvider);
    if (id != null) {
      engine.conversation(id); // Validate before mutating selection.
    }
    engine.select(id);
    if (id != null) ref.read(chatSessionsProvider).open(id);
    state = id;
    ref
        .read(conversationListProvider.notifier)
        .refresh(engine.takeChangedConversationIds());
  }
}
