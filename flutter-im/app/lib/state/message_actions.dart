import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import 'chat_session.dart';
import 'contact_notes.dart';
import 'list_providers.dart';
import 'live_runtime.dart';
import 'photo_library.dart';
import 'protocol_bridge.dart';
import 'resources.dart';
import 'selection.dart';
import 'session_cache.dart';

final messageActionsProvider = Provider<MessageActions>(MessageActions.new);

/// Commits every accepted message synchronously before returning.
class MessageActions {
  MessageActions(this.ref);
  final Ref ref;
  int _localSequence = 0;

  bool _deleted(int id) =>
      ref.read(contactNotesStoreProvider)[id]?.deleted ?? false;

  void receive(ChatMessage message) {
    if (!ref.mounted) return;
    final engine = ref.read(engineProvider);
    final id = message.conversationId;
    if (!engine.hasContact(id) || _deleted(id)) return;
    final sessions = ref.read(chatSessionsProvider);
    final session =
        message.conversationId == ref.read(selectedConversationProvider)
        ? sessions.lookup(message.conversationId) ??
              sessions.open(message.conversationId)
        : sessions.lookup(message.conversationId);
    final stored = ref.read(historyRepositoryProvider).record(message);
    final previousCount = engine.conversationCount;
    engine.receive(stored);
    if (engine.conversationCount != previousCount) {
      ref.invalidate(totalConversationCountProvider);
    }
    session?.accept(stored);
    ref
        .read(conversationListProvider.notifier)
        .refresh(engine.takeChangedConversationIds());
  }

  void deleteMessage(ChatMessage target) {
    if (!ref.mounted) return;
    final id = target.conversationId;
    final archive = ref.read(historyRepositoryProvider);
    final engine = ref.read(engineProvider);
    final current =
        engine.previewSequence(id) ??
        archive.latestAvailable(id)?.historySequence;
    if (!archive.delete(target)) return;
    final latest = archive.latestAvailable(id);
    final session = ref.read(chatSessionsProvider).lookup(id);
    session?.deleteMessage(target, latest);
    final visible = session?.newestInWindow;
    final replacement =
        (visible?.historySequence ?? 0) > (latest?.historySequence ?? 0)
        ? visible
        : latest;
    engine.deleteMessage(
      target,
      updatePreview: current == target.historySequence,
      latest: replacement,
    );
    final changes = engine.takeChangedConversationIds();
    if (changes.isNotEmpty) {
      ref.read(conversationListProvider.notifier).refresh(changes);
    }
  }

  void send(String text) {
    final id = ref.read(selectedConversationProvider);
    if (id == null || text.trim().isEmpty || _deleted(id)) return;
    ref.read(chatSessionProvider(id).notifier).returnToLatest();
    final trimmed = text.trim();
    final replyTarget = ref.read(replyDraftProvider(id));
    if (replyTarget != null) {
      ref.read(replyDraftProvider(id).notifier).clear();
    }
    unawaited(
      ref
          .read(liveRuntimeProvider.notifier)
          .sendText(id, trimmed, replyToMessageId: replyTarget?.id),
    );
  }

  bool sendImage(int id, ImageMessageData image) {
    if (_deleted(id)) return false;
    if (id == ref.read(selectedConversationProvider)) {
      ref.read(chatSessionProvider(id).notifier).returnToLatest();
    }
    if (image.localFileName != null) {
      final file = ref.read(photoLibraryProvider).fileFor(image.localFileName!);
      final replyTarget = ref.read(replyDraftProvider(id));
      if (replyTarget != null) {
        ref.read(replyDraftProvider(id).notifier).clear();
      }
      unawaited(
        ref
            .read(liveRuntimeProvider.notifier)
            .sendImageFile(
              slotId: id,
              file: file,
              width: image.width,
              height: image.height,
              replyToMessageId: replyTarget?.id,
            ),
      );
      return true;
    }
    final number = _localSequence++;
    receive(
      ChatMessage.image(
        id: 'local-$number',
        conversationId: id,
        timestamp: DateTime.now(),
        isMine: true,
        image: image,
      ),
    );
    return true;
  }
}
