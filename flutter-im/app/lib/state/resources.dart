import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/chat_engine.dart';
import '../core/conversation_store.dart';
import '../core/history.dart';
import '../core/timeline_store.dart';
import 'live_runtime.dart';

class ImConfig {
  const ImConfig({this.maxRetainedSessions = 20});
  final int maxRetainedSessions;
}

final imConfigProvider = Provider<ImConfig>((ref) => const ImConfig());

final engineProvider = Provider<ChatEngine>((ref) => ChatEngine.empty());

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  final liveRepo = LiveHistoryRepository(
    syncServiceResolver: () => ref.read(liveRuntimeProvider.notifier).service,
    onSendersObserved: (roomId, senderIds) {
      unawaited(
        ref
            .read(liveRuntimeProvider.notifier)
            .prefetchUserProfiles(senderIds, roomId: roomId),
      );
    },
  );
  ref.onDispose(liveRepo.dispose);
  return liveRepo;
});

final conversationStoreProvider = Provider<ConversationStore>((ref) {
  return ConversationStore(ref.watch(engineProvider));
});

final timelineStoreProvider = Provider.autoDispose.family<TimelineStore, int>((
  ref,
  id,
) {
  final store = TimelineStore()
    ..replace(ref.watch(engineProvider).messages(id));
  return store;
});
