import 'dart:io';

import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:test/test.dart';

void main() {
  test('ImProfileService isolates room groupNickname, enforces revision monotonicity, and persists across restarts', () async {
    final tempDir = await Directory.systemTemp.createTemp('im_profile_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final dbPath = '${tempDir.path}/account.sqlite';
    final searchPath = '${tempDir.path}/search.sqlite';

    final selfId = UserId('11111111-1111-4111-8111-111111111111');
    final aliceId = UserId('22222222-2222-4222-8222-222222222222');
    final roomA = RoomId('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
    final roomB = RoomId('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

    final store1 = SqliteImLocalStore.open(
      databasePath: dbPath,
      searchIndexPath: searchPath,
      accountScopeId: 'acct-profile',
    );
    final service1 = ImProfileService(selfUserId: selfId, store: store1);

    final roomAKey = ProfileViewLookupKey(
      userId: aliceId,
      context: ProfileViewContext.room(roomA),
    );
    final roomBKey = ProfileViewLookupKey(
      userId: aliceId,
      context: ProfileViewContext.room(roomB),
    );
    final directKey = ProfileViewLookupKey(
      userId: aliceId,
      context: const ProfileViewContext.directConversation(),
    );

    // Persist Alice with a room-A-specific groupNickname.
    store1.upsertProfileDisplays([
      LocalProfileDisplay(
        key: roomAKey,
        displayName: 'Alice Public',
        handle: 'alice',
        avatarMediaId: 'avatar-v2',
        profileRevision: 2,
        visibilityRevision: 1,
        contextRevision: 1,
        groupNickname: '群A-爱丽丝',
        groupNicknameRevision: 1,
        observedAtMs: 2000,
      ),
    ]);

    // Older revision must not roll back displayName or avatarMediaId.
    final staleChanged = store1.upsertProfileDisplays([
      LocalProfileDisplay(
        key: roomAKey,
        displayName: 'Alice Old',
        avatarMediaId: 'avatar-v1',
        profileRevision: 1,
        visibilityRevision: 1,
        contextRevision: 1,
        observedAtMs: 1000,
      ),
    ]);
    expect(staleChanged, isFalse);

    final snap1 = store1.loadProfileSnapshot();
    expect(snap1.displayNameFor(roomAKey), '群A-爱丽丝');
    // Room B and direct conversation must NOT be polluted by Room A's groupNickname!
    expect(snap1.displayNameFor(roomBKey), 'Alice Public');
    expect(snap1.displayNameFor(directKey), 'Alice Public');
    expect(snap1.avatarMediaIdFor(directKey), 'avatar-v2');

    // Write-through remark update broadcasts on updates stream and overrides everywhere.
    final emitted = <LocalProfileDisplaySnapshot>[];
    final sub = service1.updates.listen(emitted.add);
    service1.applyContactRemark(aliceId, '备注-小爱');
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(emitted, isNotEmpty);
    expect(service1.displayNameFor(aliceId, roomId: roomA), '备注-小爱');
    expect(service1.displayNameFor(aliceId, isDirect: true), '备注-小爱');

    // Clear remark -> falls back cleanly to room A nickname vs public name.
    service1.applyContactRemark(aliceId, '');
    expect(service1.displayNameFor(aliceId, roomId: roomA), '群A-爱丽丝');
    expect(service1.displayNameFor(aliceId, roomId: roomB), 'Alice Public');

    await service1.close();
    store1.close();

    // Cold-start reopen: profile facts are immediately available without network.
    final store2 = SqliteImLocalStore.open(
      databasePath: dbPath,
      searchIndexPath: searchPath,
      accountScopeId: 'acct-profile',
    );
    final service2 = ImProfileService(selfUserId: selfId, store: store2);
    addTearDown(() async {
      await service2.close();
      store2.close();
    });

    expect(service2.displayNameFor(aliceId, roomId: roomA), '群A-爱丽丝');
    expect(service2.displayNameFor(aliceId, isDirect: true), 'Alice Public');
    expect(service2.avatarMediaIdFor(aliceId), 'avatar-v2');
    // Ephemeral download URLs are never persisted to SQLite.
    expect(service2.avatarPlanFor(aliceId), isNull);
  });
}
