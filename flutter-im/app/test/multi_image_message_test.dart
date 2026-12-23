import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_im/core/chat_engine.dart';
import 'package:flutter_im/core/models.dart';
import 'package:flutter_im/state/im_providers.dart';
import 'package:flutter_im/ui/workspace.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'ChatMessage.image preserves multi-image list, caption, and history sequence',
    () {
      final imgs = [
        for (var i = 0; i < 4; i++)
          ImageMessageData(
            width: 800,
            height: 600,
            remoteMediaId: '00000000-0000-4000-8000-00000000000${i + 1}',
            roomId: '11111111-1111-4111-8111-111111111111',
            messageId: '22222222-2222-4222-8222-222222222222',
          ),
      ];
      final msg = ChatMessage.image(
        id: 'multi-1',
        conversationId: 1,
        timestamp: DateTime(2026, 12, 17, 0, 30),
        isMine: true,
        image: imgs.first,
        images: imgs,
        text: '周末合影',
      );
      expect(msg.images.length, 4);
      expect(msg.image, imgs.first);
      expect(msg.preview, '[图片×4] 周末合影');

      final sequenced = msg.withHistorySequence(42);
      expect(sequenced.historySequence, 42);
      expect(sequenced.images.length, 4);
      expect(sequenced.text, '周末合影');
    },
  );

  testWidgets(
    'multi-image message renders all tiles and opens gallery at tapped tile index',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final seededEngine = ChatEngine.empty()
        ..upsertExternalConversation(
          Conversation(
            id: 0,
            name: '产品设计小组',
            preview: '欢迎',
            updatedAt: DateTime(2026, 12, 18),
            isGroup: true,
          ),
        );
      final container = ProviderContainer(
        overrides: [engineProvider.overrideWithValue(seededEngine)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Workspace()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('产品设计小组'));
      await tester.pumpAndSettle();

      final imgs = [
        for (var i = 0; i < 4; i++)
          const ImageMessageData(width: 600, height: 600),
      ];
      final multiMsg = ChatMessage.image(
        id: 'multi-grid-msg',
        conversationId: 0,
        timestamp: DateTime.now(),
        isMine: true,
        image: imgs.first,
        images: imgs,
        text: '四张连发',
      );
      container.read(messageActionsProvider).receive(multiMsg);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('multi-image-grid-multi-grid-msg')),
        findsOneWidget,
      );
      for (var i = 0; i < 4; i++) {
        expect(
          find.byKey(ValueKey('multi-image-tile-multi-grid-msg-$i')),
          findsOneWidget,
        );
      }
      expect(find.text('四张连发'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('multi-image-tile-multi-grid-msg-2')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('image-preview')), findsOneWidget);
      final gallery = tester.widget<PageView>(
        find.byKey(const Key('gallery-pages')),
      );
      expect(gallery.controller?.initialPage ?? -1, greaterThanOrEqualTo(2));
      expect(tester.takeException(), isNull);
    },
  );
}
