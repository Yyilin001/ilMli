import 'package:im_message_search/im_message_search.dart';
import 'package:test/test.dart';

void main() {
  test('matches Chinese, English case-insensitive, and emoji substrings with UTF-16 ranges', () {
    final index = MessageSearchIndex.open(path: ':memory:', scopeId: 'user-a');
    addTearDown(index.close);

    index.upsert(
      const SearchDocument(
        id: 'm1',
        groupId: 'room-1',
        version: 1,
        timestampMs: 1000,
        text: 'Hello 世界 👋 FlutterIM 架构',
      ),
    );
    index.upsert(
      const SearchDocument(
        id: 'm2',
        groupId: 'room-2',
        version: 2,
        timestampMs: 2000,
        text: '明天一起吃午饭吧',
      ),
    );

    final engHits = index.search('flutterim');
    expect(engHits, hasLength(1));
    expect(engHits.first.documentId, 'm1');
    expect(engHits.first.ranges, [const TextRange(12, 9)]);

    final cjkHits = index.search('世界');
    expect(cjkHits, hasLength(1));
    expect(cjkHits.first.ranges, [const TextRange(6, 2)]);

    final scoped = index.search('吃午饭', groupId: 'room-2');
    expect(scoped, hasLength(1));
    expect(scoped.first.documentId, 'm2');
    expect(index.search('吃午饭', groupId: 'room-1'), isEmpty);
  });

  test('enforces delete tombstones and group clear version barriers', () {
    final index = MessageSearchIndex.open(path: ':memory:', scopeId: 'user-a');
    addTearDown(index.close);

    index.upsert(
      const SearchDocument(
        id: 'm1',
        groupId: 'room-1',
        version: 5,
        timestampMs: 1000,
        text: 'secret token alpha',
      ),
    );
    index.deleteDocument('m1', version: 6);
    expect(index.search('alpha'), isEmpty);

    // Older version cannot resurrect deleted message.
    index.upsert(
      const SearchDocument(
        id: 'm1',
        groupId: 'room-1',
        version: 5,
        timestampMs: 1000,
        text: 'secret token alpha',
      ),
    );
    expect(index.search('alpha'), isEmpty);

    // Clear barrier blocks older messages in room-2 but allows newer ones.
    index.upsert(
      const SearchDocument(
        id: 'm2',
        groupId: 'room-2',
        version: 10,
        timestampMs: 2000,
        text: 'beta message',
      ),
    );
    index.clearGroup('room-2', version: 12);
    expect(index.search('beta'), isEmpty);

    index.upsert(
      const SearchDocument(
        id: 'm3',
        groupId: 'room-2',
        version: 11,
        timestampMs: 2500,
        text: 'beta stale',
      ),
    );
    expect(index.search('beta'), isEmpty);

    index.upsert(
      const SearchDocument(
        id: 'm4',
        groupId: 'room-2',
        version: 13,
        timestampMs: 3000,
        text: 'beta fresh',
      ),
    );
    final fresh = index.search('beta');
    expect(fresh, hasLength(1));
    expect(fresh.first.documentId, 'm4');
  });

  test('NFKC fullwidth ASCII normalization and previewRanges 120-char window', () {
    final index = MessageSearchIndex.open(path: ':memory:', scopeId: 'user-a');
    addTearDown(index.close);

    final longText = 'ＡＢＣ　测试消息 ${'x' * 150} abc 尾部';
    index.upsert(
      SearchDocument(
        id: 'm-nfkc',
        groupId: 'room-1',
        version: 1,
        timestampMs: 1000,
        text: longText,
      ),
    );

    final fullPage = index.searchPage(
      const MessageSearchRequest(query: 'abc ', previewHighlights: false),
    );
    expect(fullPage.hits, hasLength(1));
    expect(fullPage.hits.first.ranges, hasLength(2));

    final previewPage = index.searchPage(
      const MessageSearchRequest(query: 'abc', previewHighlights: true),
    );
    expect(previewPage.hits, hasLength(1));
    // Second occurrence is > 120 chars after the first, so previewHighlights keeps only the first.
    expect(previewPage.hits.first.ranges, hasLength(1));
  });

  test('supports multi-dimensional filters, sender scope, filter-only queries, and attachment filenames', () {
    final index = MessageSearchIndex.open(path: ':memory:', scopeId: 'user-a');
    addTearDown(index.close);

    index.upsertBatch([
      const SearchDocument(
        id: 'm1',
        groupId: 'room-1',
        version: 100,
        timestampMs: 1000,
        roomSequence: 1,
        senderId: 'alice',
        kind: 'file',
        text: '请查收季度报告',
        attachments: [
          SearchAttachmentMeta(
            mediaId: 'att-1',
            kind: 'file',
            displayName: 'Q4_Financial_Report.pdf',
          ),
        ],
      ),
      const SearchDocument(
        id: 'm2',
        groupId: 'room-1',
        version: 200,
        timestampMs: 2000,
        roomSequence: 2,
        senderId: 'bob',
        kind: 'image',
        text: '',
        attachments: [
          SearchAttachmentMeta(
            mediaId: 'att-2',
            kind: 'image',
            displayName: 'sunset.png',
          ),
        ],
      ),
      const SearchDocument(
        id: 'm3',
        groupId: 'room-2',
        version: 300,
        timestampMs: 3000,
        roomSequence: 1,
        senderId: 'alice',
        kind: 'text',
        text: '文档地址 https://example.com/guide',
      ),
    ]);

    // Attachment filename match populates matchedAttachmentIds without synthetic body ranges.
    final fileHit = index.searchPage(
      const MessageSearchRequest(
        query: 'financial_report',
        contentFilter: MessageSearchContentFilter.file,
      ),
    );
    expect(fileHit.hits, hasLength(1));
    expect(fileHit.hits.first.documentId, 'm1');
    expect(fileHit.hits.first.ranges, isEmpty);
    expect(fileHit.hits.first.matchedAttachmentIds, {'att-1'});

    // Filter-only query (empty query + visualMedia).
    final visualHits = index.searchPage(
      const MessageSearchRequest(
        contentFilter: MessageSearchContentFilter.visualMedia,
      ),
    );
    expect(visualHits.hits.map((h) => h.documentId), ['m2']);

    // Link filter-only query.
    final linkHits = index.searchPage(
      const MessageSearchRequest(contentFilter: MessageSearchContentFilter.link),
    );
    expect(linkHits.hits.map((h) => h.documentId), ['m3']);

    // Sender scope.
    final aliceHits = index.searchPage(
      const MessageSearchRequest(scope: MessageSearchScope.sender('alice')),
    );
    expect(aliceHits.hits.map((h) => h.documentId), ['m3', 'm1']);
  });

  test('cursor pagination respects watermark stability and rejects mismatched scope or generation', () async {
    final index = MessageSearchIndex.open(path: ':memory:', scopeId: 'user-a');
    addTearDown(index.close);

    index.upsertBatch([
      for (var i = 1; i <= 5; i++)
        SearchDocument(
          id: 'm$i',
          groupId: 'room-1',
          version: i * 100,
          timestampMs: i * 1000,
          roomSequence: i,
          senderId: 'alice',
          text: 'hello item $i',
        ),
    ]);

    final page1 = index.searchPage(
      const MessageSearchRequest(
        query: 'hello',
        scope: MessageSearchScope.room('room-1'),
        limit: 2,
      ),
    );
    expect(page1.hits.map((h) => h.documentId), ['m5', 'm4']);
    expect(page1.nextCursor, isNotNull);

    // Concurrent write after page 1 must not shift page 2 due to watermark bound.
    index.upsert(
      const SearchDocument(
        id: 'm6',
        groupId: 'room-1',
        version: 600,
        timestampMs: 6000,
        roomSequence: 6,
        senderId: 'alice',
        text: 'hello item 6',
      ),
    );

    final page2 = index.searchPage(
      MessageSearchRequest(
        query: 'hello',
        scope: const MessageSearchScope.room('room-1'),
        limit: 2,
        cursor: page1.nextCursor,
      ),
    );
    expect(page2.hits.map((h) => h.documentId), ['m3', 'm2']);

    // Mismatched scope throws cursorDoesNotMatchScope.
    expect(
      () => index.searchPage(
        MessageSearchRequest(
          query: 'hello',
          scope: const MessageSearchScope.allMessages(),
          limit: 2,
          cursor: page1.nextCursor,
        ),
      ),
      throwsA(
        isA<MessageSearchException>().having(
          (e) => e.code,
          'code',
          MessageSearchErrorCode.cursorDoesNotMatchScope,
        ),
      ),
    );

    // Rebuild bumps generation, emits building -> ready, and invalidates older cursors.
    final states = <MessageSearchIndexState>[];
    final sub = index.updates.listen((s) => states.add(s.state));
    final beforeGen = index.snapshot.generation;
    index.rebuild([
      const SearchDocument(
        id: 'm1',
        groupId: 'room-1',
        version: 100,
        timestampMs: 1000,
        roomSequence: 1,
        text: 'hello rebuilt',
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(index.snapshot.generation, beforeGen + 1);
    expect(states, [
      MessageSearchIndexState.building,
      MessageSearchIndexState.ready,
    ]);
    expect(
      () => index.searchPage(
        MessageSearchRequest(
          query: 'hello',
          scope: const MessageSearchScope.room('room-1'),
          limit: 2,
          cursor: page1.nextCursor,
        ),
      ),
      throwsA(
        isA<MessageSearchException>().having(
          (e) => e.code,
          'code',
          MessageSearchErrorCode.cursorDoesNotMatchScope,
        ),
      ),
    );
  });
}
