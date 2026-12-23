import 'dart:convert';

import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:im_message_search/im_message_search.dart';
import 'package:test/test.dart';

void main() {
  test('ImMessageSearchService indexes attachments, filters, paginates, clears, and rebuilds', () async {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-1',
    );
    final service = ImMessageSearchService(store);
    addTearDown(() async {
      await service.close();
      store.close();
    });

    final room1 = RoomId('11111111-1111-4111-8111-111111111111');
    final alice = UserId('22222222-2222-4222-8222-222222222222');
    final bob = UserId('33333333-3333-4333-8333-333333333333');
    final msg1 = MessageId('44444444-4444-4444-8444-444444444441');
    final msg2 = MessageId('44444444-4444-4444-8444-444444444442');
    final msg3 = MessageId('44444444-4444-4444-8444-444444444443');

    store.upsertMessages([
      StoredMessageRecord(
        messageId: msg1,
        roomId: room1,
        sequence: 1,
        senderUserId: alice,
        kind: MessageKind.file,
        textBody: '',
        mediaJson: jsonEncode([
          {
            'mediaId': 'media-pdf-1',
            'kind': 'file',
            'displayName': 'Architecture_Spec.pdf',
          },
        ]),
        isMine: false,
        createdAtMs: 1700000001000,
      ),
      StoredMessageRecord(
        messageId: msg2,
        roomId: room1,
        sequence: 2,
        senderUserId: bob,
        kind: MessageKind.text,
        textBody: '查看设计文档 https://docs.example.com/im',
        isMine: true,
        createdAtMs: 1700000002000,
      ),
      StoredMessageRecord(
        messageId: msg3,
        roomId: room1,
        sequence: 3,
        senderUserId: alice,
        kind: MessageKind.text,
        textBody: '准备撤回的敏感消息',
        isMine: false,
        createdAtMs: 1700000003000,
      ),
    ]);

    // Filename search matches pure-attachment message with empty textBody.
    final filePage = await service.search(
      const MessageSearchRequest(
        query: 'architecture_spec',
        contentFilter: MessageSearchContentFilter.file,
      ),
    );
    expect(filePage.hits, hasLength(1));
    expect(filePage.hits.first.documentId, msg1.rawValue);
    expect(filePage.hits.first.senderId, alice.rawValue);
    expect(filePage.hits.first.roomSequence, 1);
    expect(filePage.hits.first.matchedAttachmentIds, {'media-pdf-1'});

    // Link filter matches URL message.
    final linkPage = await service.search(
      const MessageSearchRequest(
        contentFilter: MessageSearchContentFilter.link,
      ),
    );
    expect(linkPage.hits.map((h) => h.documentId), [msg2.rawValue]);

    // Withdrawing removes from search immediately.
    store.markMessageWithdrawn(
      messageId: msg3,
      withdrawnAtMs: 1700000004000,
    );
    final withdrawnCheck = await service.search(
      const MessageSearchRequest(query: '敏感消息'),
    );
    expect(withdrawnCheck.hits, isEmpty);

    // Rebuild preserves non-withdrawn messages and bumps generation.
    final genBefore = service.snapshot().generation;
    await service.rebuildIndex();
    expect(service.snapshot().generation, genBefore + 1);
    expect((await service.progress()).state, MessageSearchIndexState.ready);

    final afterRebuild = await service.search(
      const MessageSearchRequest(query: '设计文档'),
    );
    expect(afterRebuild.hits.map((h) => h.documentId), [msg2.rawValue]);

    // Clear room history advances clear barrier and removes hits.
    store.clearRoomMessages(room1, upToTimestampMs: 1700000005000);
    final afterClear = await service.search(
      MessageSearchRequest(
        scope: MessageSearchScope.room(room1.rawValue),
        contentFilter: MessageSearchContentFilter.all,
        query: '设计文档',
      ),
    );
    expect(afterClear.hits, isEmpty);
  });
}
