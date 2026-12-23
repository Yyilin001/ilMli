import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:test/test.dart';

void main() {
  test('ImGroupAvatarService persists displays monotonically without storing URLs', () async {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-ga',
    );
    final service = ImGroupAvatarService(store: store);
    addTearDown(() async {
      await service.close();
      store.close();
    });

    final room = RoomId('11111111-1111-4111-8111-111111111111');
    service.applyGroupAvatar(room, 'media-v1');
    expect(service.avatarMediaIdFor(room), 'media-v1');
    expect(service.avatarPlanFor(room), isNull);

    // Older revision must not overwrite newer mediaId.
    final stale = store.upsertGroupAvatarDisplay(
      LocalGroupAvatarDisplay(
        roomId: room,
        avatarMediaId: 'media-old',
        revision: 0,
        observedAtMs: 1,
      ),
    );
    expect(stale, isFalse);
    expect(service.avatarMediaIdFor(room), 'media-v1');

    // Clearing avatar sets mediaId to null.
    service.applyGroupAvatar(room, null);
    expect(service.avatarMediaIdFor(room), isNull);
  });

  test('ImOperationWorkService retries with exponential backoff and deletes on success', () async {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-op',
    );
    addTearDown(store.close);

    var fakeNow = 1000000;
    final service = ImOperationWorkService(
      store,
      maxAttempts: 3,
      nowMsProvider: () => fakeNow,
    );

    final op = service.enqueue(
      kind: OperationWorkKind.contactRemark,
      payload: {'userId': 'u1', 'remark': 'Bob'},
    );
    expect(service.listPending(), hasLength(1));

    // Attempt 1 fails -> rescheduled with 1000ms backoff.
    var calls = 0;
    final done1 = await service.drainDue((_) async {
      calls++;
      throw StateError('offline');
    });
    expect(done1, 0);
    expect(calls, 1);
    expect(service.listPending(dueOnly: true), isEmpty);

    // Advance past backoff -> attempt 2 succeeds and removes record.
    fakeNow += 2000;
    final done2 = await service.drainDue((record) async {
      expect(record.operationId, op.operationId);
      expect(record.payload['remark'], 'Bob');
    });
    expect(done2, 1);
    expect(service.listPending(), isEmpty);
  });

  test('ImRoomRecoveryService detects gaps, repairs small ranges, and triggers full recovery for oversized gaps', () async {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-gap',
    );
    addTearDown(store.close);

    final recovery = ImRoomRecoveryService(store, fullRecoveryThreshold: 50);
    final room = RoomId('22222222-2222-4222-8222-222222222222');

    expect(
      recovery.recordIfGapDetected(roomId: room, lastAppliedSeq: 10, incomingSeq: 11),
      isFalse,
    );
    expect(
      recovery.recordIfGapDetected(roomId: room, lastAppliedSeq: 10, incomingSeq: 15),
      isTrue,
    );

    final pulled = <(int, int)>[];
    var fullRecoveries = 0;
    await recovery.repairGaps(
      roomId: room,
      pullRange: (_, start, end) async => pulled.add((start, end)),
      triggerFullRoomRecovery: (_) async => fullRecoveries++,
    );
    expect(pulled, [(11, 14)]);
    expect(fullRecoveries, 0);
    expect(recovery.listGaps(roomId: room), isEmpty);

    // Oversized gap (> 50) triggers full recovery.
    recovery.recordIfGapDetected(roomId: room, lastAppliedSeq: 20, incomingSeq: 200);
    await recovery.repairGaps(
      roomId: room,
      pullRange: (_, _, _) async {},
      triggerFullRoomRecovery: (_) async => fullRecoveries++,
    );
    expect(fullRecoveries, 1);
    expect(recovery.listGaps(roomId: room), isEmpty);
  });

  test('ImServerTimeAnchor calibrates from HTTP Date headers and monotonic clock', () {
    final anchor = ImServerTimeAnchor();
    expect(anchor.isCalibrated, isFalse);

    anchor.observeHttpDateHeader('Tue, 15 Dec 2026 12:00:00 GMT');
    expect(anchor.isCalibrated, isTrue);
    final expectedMs = DateTime.utc(2026, 12, 15, 12, 0, 0).millisecondsSinceEpoch;
    expect((anchor.nowMs - expectedMs).abs(), lessThan(5000));

    anchor.reset();
    expect(anchor.isCalibrated, isFalse);
  });

  test('SqliteImLocalStore persists push intents (hash only) and background transfers', () {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-meta',
    );
    addTearDown(store.close);

    store.upsertPushIntent(
      provider: 'apns',
      environment: 'production',
      desiredState: 'registered',
      tokenSha256: 'abc123hash',
    );
    final intents = store.loadPushIntents();
    expect(intents['apns']?.desiredState, 'registered');
    expect(intents['apns']?.tokenSha256, 'abc123hash');

    store.upsertBackgroundTransfer(
      const BackgroundTransferRecord(
        transferId: 'dl_1',
        direction: BackgroundTransferDirection.download,
        mediaId: '33333333-3333-4333-8333-333333333333',
        localPath: '/tmp/a.mp4',
        contentType: 'video/mp4',
        totalBytes: 1000,
        completedBytes: 400,
        state: BackgroundTransferState.paused,
        updatedAtMs: 123456,
      ),
    );
    final transfers = store.listBackgroundTransfers();
    expect(transfers, hasLength(1));
    expect(transfers.first.progress, closeTo(0.4, 0.001));
    store.deleteBackgroundTransfer('dl_1');
    expect(store.listBackgroundTransfers(), isEmpty);
  });

  test('SqliteImLocalStore persists social relationships, blocks, and favorites', () {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-social',
    );
    addTearDown(store.close);

    final peer = UserId('44444444-4444-4444-8444-444444444444');
    final me = UserId('55555555-5555-4555-8555-555555555555');
    store.upsertRelationship(
      targetUserId: peer,
      state: 'pending',
      requestedByUserId: me,
      updatedAtMs: 1000,
    );
    expect(store.loadRelationships().single.state, 'pending');

    store.upsertRelationship(
      targetUserId: peer,
      state: 'accepted',
      updatedAtMs: 2000,
    );
    expect(store.loadRelationships().single.state, 'accepted');

    store.upsertRelationship(
      targetUserId: peer,
      state: 'none',
      updatedAtMs: 3000,
    );
    expect(store.loadRelationships(), isEmpty);

    store.upsertUserBlock(targetUserId: peer, isBlocked: true, updatedAtMs: 4000);
    expect(store.loadBlockedUserIds(), contains(peer.rawValue.toUpperCase()));
    store.upsertUserBlock(targetUserId: peer, isBlocked: false, updatedAtMs: 5000);
    expect(store.loadBlockedUserIds(), isEmpty);

    store.upsertFavorite(
      StoredFavoriteRecord(
        favoriteId: 'fav-1',
        sourceRoomId: RoomId('66666666-6666-4666-8666-666666666666'),
        sourceMessageId: MessageId('77777777-7777-4777-8777-777777777777'),
        previewText: 'hello favorite',
        createdAtMs: 6000,
      ),
    );
    expect(store.loadFavorites().single.previewText, 'hello favorite');
    store.deleteFavorite('fav-1');
    expect(store.loadFavorites(), isEmpty);
  });
}
