import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:flutter_im/core/models.dart';
import 'package:flutter_im/main.dart';
import 'package:flutter_im/state/im_providers.dart';
import 'package:flutter_im/state/protocol_bridge.dart';
import 'package:flutter_im/ui/call/call_overlay.dart';
import 'package:flutter_im/ui/settings/server_account_page.dart';
import 'package:flutter_im/ui/workspace.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('FlutterImApp opens directly into SignInScreen when auth is required and enters Workspace on sign-in', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imAuthRepositoryProvider.overrideWithValue(PreviewAuthRepository()),
        ],
        child: const FlutterImApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('im-signin-screen')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signin-account-field')),
      'alice_dev',
    );
    await tester.enterText(
      find.byKey(const Key('signin-password-field')),
      'super_secure_password',
    );
    await tester.tap(find.byKey(const Key('signin-submit-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('im-signin-screen')), findsNothing);
    expect(find.byType(Workspace), findsOneWidget);
    // Live authenticated mode must start with zero fake mock conversations.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Workspace)),
    );
    expect(container.read(engineProvider).conversationCount, 0);
    expect(find.text('产品设计小组'), findsNothing);
  });
  testWidgets('ServerAccountPage renders QR card, validates auth, and parses iim:// payloads', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ServerAccountPage()),
      ),
    );

    await tester.tap(find.byKey(const Key('server-auth-submit')));
    await tester.pump();
    expect(find.byKey(const Key('server-auth-error')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('qr-parse-btn')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('personal-qr-card')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('qr-parse-input')),
      'iim://add-friend?handle=@Alice_01',
    );
    await tester.tap(find.byKey(const Key('qr-parse-btn')));
    await tester.pump();
    expect(find.textContaining('@alice_01'), findsOneWidget);
  });

  testWidgets('StorageManagementPage exposes 7d/30d/1y/all cleanup and budget chips', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('im-storage-ui-test-');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final manager = ImMediaCacheManager(
      rootDirectory: tempDir,
      accountScopeId: 'test',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imMediaCacheManagerProvider.overrideWith((_) async => manager),
        ],
        child: const MaterialApp(home: StorageManagementPage()),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();

    expect(find.byKey(const Key('storage-cached-bytes')), findsOneWidget);
    await tester.tap(find.byKey(const Key('storage-budget-1024')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.textContaining('1024 MB'), findsWidgets);

    await tester.scrollUntilVisible(
      find.byKey(const Key('storage-clear-olderThan7Days')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('storage-clear-olderThan7Days')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage-status-note')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('storage-status-note')), findsOneWidget);
  });

  testWidgets('CallFloatingOverlay collapses to edge pill and uncollapses before fullscreen', (
    tester,
  ) async {
    final call = ImActiveCallSnapshot(
      callId: CallId(UuidBytesCodec.generateV4()),
      roomId: RoomId(UuidBytesCodec.generateV4()),
      peerUserId: UserId(UuidBytesCodec.generateV4()),
      kind: CallKind.audio,
      state: CallState.active,
      isOutgoing: true,
      audioSessionActivated: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallFloatingOverlay(
            call: call,
            peerDisplayName: 'ECS Bob',
            onToggleMute: () {},
            onToggleSpeaker: () {},
            onHangup: () {},
          ),
        ),
      ),
    );

    // Collapse floating PiP to edge pill.
    await tester.tap(find.byKey(const Key('call-pip-collapse-btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('call-pip-collapsed-icon')), findsOneWidget);

    // First tap expands the pill without jumping directly into fullscreen.
    await tester.tap(find.byKey(const Key('call-floating-pip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('call-fullscreen-view')), findsNothing);
    expect(find.text('ECS Bob'), findsOneWidget);

    // Second tap enters fullscreen call view; minimize returns to floating PiP.
    await tester.tap(find.byKey(const Key('call-floating-pip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('call-fullscreen-view')), findsOneWidget);

    await tester.tap(find.byKey(const Key('call-minimize-btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('call-fullscreen-view')), findsNothing);
  });

  testWidgets('Live mode aligns Messages/Contacts/Me layout and hides all mock/test controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imAuthRepositoryProvider.overrideWithValue(PreviewAuthRepository()),
        ],
        child: const FlutterImApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Sign in.
    await tester.enterText(
      find.byKey(const Key('signin-account-field')),
      'alice_dev',
    );
    await tester.enterText(
      find.byKey(const Key('signin-password-field')),
      'super_secure_password',
    );
    await tester.tap(find.byKey(const Key('signin-submit-button')));
    await tester.pumpAndSettle();

    // Messages tab: has `+` menu, zero metrics/mock controls.
    expect(find.byKey(const Key('messages-plus-menu')), findsOneWidget);
    expect(find.text('运行监控'), findsNothing);
    expect(find.byKey(const Key('history-network')), findsNothing);
    expect(find.byKey(const Key('fail-next-history')), findsNothing);

    // Contacts tab: iOS-aligned twin cards (新的朋友 / 我的群组) + add-friend button.
    await tester.tap(find.byKey(const Key('nav-contacts')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contacts-new-friends')), findsOneWidget);
    expect(find.byKey(const Key('contacts-my-groups')), findsOneWidget);
    expect(find.byKey(const Key('contacts-add-friend')), findsOneWidget);

    // Navigate to AddFriendPage & test group invite secret parsing.
    await tester.tap(find.byKey(const Key('contacts-add-friend')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-friend-page')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('add-friend-input')),
      'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    );
    await tester.tap(find.byKey(const Key('add-friend-search-btn')));
    await tester.pump();
    expect(find.textContaining('已识别群聊邀请'), findsOneWidget);

    // Return to Contacts, then open Me tab.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-me')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('me-qr-card')), findsOneWidget);
    expect(find.byKey(const Key('me-devices')), findsOneWidget);
    expect(find.byKey(const Key('me-storage')), findsOneWidget);
    expect(find.text('朋友圈'), findsNothing);
    expect(find.text('运行监控'), findsNothing);
  });

  testWidgets('Live chatroom aligns iOS composer (plus/emoji/mic-to-send) and hides history debug button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imAuthRepositoryProvider.overrideWithValue(PreviewAuthRepository()),
        ],
        child: const FlutterImApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signin-account-field')),
      'alice_dev',
    );
    await tester.enterText(
      find.byKey(const Key('signin-password-field')),
      'super_secure_password',
    );
    await tester.tap(find.byKey(const Key('signin-submit-button')));
    await tester.pumpAndSettle();

    // Seed one real synced conversation into engine and open it.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Workspace)),
    );
    final engine = container.read(engineProvider);
    engine.upsertExternalConversation(
      Conversation(
        id: 0,
        name: 'ECS Bob',
        preview: '你好',
        updatedAt: DateTime.now(),
        unread: 0,
      ),
    );
    final changed = engine.takeChangedConversationIds();
    container.read(conversationListProvider.notifier).refresh(changed);
    container.invalidate(totalConversationCountProvider);
    await tester.pumpAndSettle();

    await tester.tap(find.text('ECS Bob'));
    await tester.pumpAndSettle();

    // No debug history button or local mock subtitle; live presence & typing update reactively.
    expect(find.byKey(const Key('open-history')), findsNothing);
    expect(find.text('本地会话'), findsNothing);
    expect(find.text('离线'), findsOneWidget);
    container.read(roomPresenceProvider.notifier).setOnline(0, true);
    await tester.pump();
    expect(find.text('在线'), findsOneWidget);
    container.read(roomTypingProvider.notifier).setTyping(0, true);
    await tester.pump();
    expect(find.text('对方正在输入...'), findsOneWidget);
    container.read(roomTypingProvider.notifier).setTyping(0, false);
    await tester.pump();

    // Composer starts with voice mic button and inline emoji toggle.
    expect(find.byKey(const Key('composer-emoji-toggle')), findsOneWidget);
    expect(find.byKey(const Key('composer-voice-button')), findsOneWidget);
    expect(find.byKey(const Key('send-message')), findsNothing);

    // Opening `+` panel shows audio & video call tiles.
    await tester.tap(find.byKey(const Key('chat-attachments')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-audio-call')), findsOneWidget);
    expect(find.byKey(const Key('start-video-call')), findsOneWidget);

    // Opening emoji panel and tapping an emoji switches mic -> send button.
    await tester.tap(find.byKey(const Key('composer-emoji-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('emoji-picker-panel')), findsOneWidget);
    await tester.tap(find.text('😀'));
    await tester.pump();

    expect(find.byKey(const Key('send-message')), findsOneWidget);
    expect(find.byKey(const Key('composer-voice-button')), findsNothing);
  });

  testWidgets('Live chatroom supports reply quote banner, edit/withdraw menu, and read receipt indicator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imAuthRepositoryProvider.overrideWithValue(PreviewAuthRepository()),
        ],
        child: const FlutterImApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signin-account-field')),
      'alice_dev',
    );
    await tester.enterText(
      find.byKey(const Key('signin-password-field')),
      'super_secure_password',
    );
    await tester.tap(find.byKey(const Key('signin-submit-button')));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Workspace)),
    );
    final engine = container.read(engineProvider);
    engine.upsertExternalConversation(
      Conversation(
        id: 0,
        name: 'ECS Bob',
        preview: '测试消息',
        updatedAt: DateTime.now(),
        unread: 0,
      ),
    );
    container
        .read(conversationListProvider.notifier)
        .refresh(engine.takeChangedConversationIds());
    container.invalidate(totalConversationCountProvider);
    await tester.pumpAndSettle();

    await tester.tap(find.text('ECS Bob'));
    await tester.pumpAndSettle();

    // Inject an own message into the open chatroom.
    container.read(messageActionsProvider).receive(
      ChatMessage(
        id: 'msg-own-1',
        conversationId: 0,
        text: '测试消息',
        timestamp: DateTime.now(),
        isMine: true,
        historySequence: 5,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已送达'), findsOneWidget);
    // Advance peer read receipt to sequence 5 -> switches to `已读`.
    container.read(roomReadReceiptProvider.notifier).recordPeerRead(0, 5);
    await tester.pump();
    expect(find.text('已读'), findsOneWidget);

    // Long press own message -> shows 回复 / 复制 / 编辑 / 撤回.
    await tester.longPress(find.text('测试消息'));
    await tester.pumpAndSettle();
    expect(find.text('回复'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('撤回'), findsOneWidget);
    expect(find.text('删除'), findsNothing);

    // Tap 回复 -> mounts reply quote banner above composer, cancel removes it.
    await tester.tap(find.text('回复'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reply-draft-banner')), findsOneWidget);
    await tester.tap(find.byKey(const Key('reply-draft-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reply-draft-banner')), findsNothing);
  });
}
