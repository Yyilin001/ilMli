import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_im/core/chat_engine.dart';
import 'package:flutter_im/core/models.dart';
import 'package:flutter_im/state/im_providers.dart';
import 'package:flutter_im/ui/workspace.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real iOS simulator keyboard and bottom dock transitions are strictly monotonic', (
    tester,
  ) async {
    final seededEngine = ChatEngine.empty()
      ..upsertExternalConversation(
        Conversation(
          id: 0,
          name: '测试会话',
          preview: '欢迎',
          updatedAt: DateTime(2026, 12, 18),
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

    await tester.tap(find.text('测试会话'));
    await tester.pumpAndSettle();

    final dockFinder = find.byKey(const Key('chat-unified-bottom-dock'));
    final composerFinder = find.byKey(const Key('mobile-composer-bar'));
    final plusFinder = find.byKey(const Key('chat-attachments'));
    final fieldFinder = find.byKey(const Key('composer'));

    Future<List<double>> sampleDockTrajectory(
      String label, {
      required Duration duration,
      bool waitUntilKeyboardUp = false,
    }) async {
      final heights = <double>[];
      final sw = Stopwatch()..start();
      double? lastDock;
      while (sw.elapsed < duration) {
        await tester.pump(const Duration(milliseconds: 16));
        if (dockFinder.evaluate().isEmpty || composerFinder.evaluate().isEmpty) {
          continue;
        }
        final ctx = tester.element(dockFinder);
        final mq = MediaQuery.of(ctx);
        final dockH = tester.getSize(dockFinder).height;
        heights.add(dockH);
        if (lastDock == null || (dockH - lastDock).abs() > 0.2) {
          lastDock = dockH;
          debugPrint(
            '[$label t=${sw.elapsedMilliseconds}ms] kb=${mq.viewInsets.bottom.toStringAsFixed(1)} '
            'vp=${mq.viewPadding.bottom.toStringAsFixed(1)} pad=${mq.padding.bottom.toStringAsFixed(1)} '
            'dock=${dockH.toStringAsFixed(1)}',
          );
        }
        if (waitUntilKeyboardUp && mq.viewInsets.bottom > 280 && sw.elapsed > const Duration(milliseconds: 450)) {
          break;
        }
      }
      return heights;
    }

    void expectMonotonicNonDecreasing(String label, List<double> values) {
      for (var i = 1; i < values.length; i++) {
        expect(
          values[i],
          greaterThanOrEqualTo(values[i - 1] - 0.5),
          reason: '$label dipped backward from ${values[i - 1]} to ${values[i]} at sample $i',
        );
      }
    }

    void expectMonotonicNonIncreasing(String label, List<double> values) {
      for (var i = 1; i < values.length; i++) {
        expect(
          values[i],
          lessThanOrEqualTo(values[i - 1] + 0.5),
          reason: '$label jumped upward from ${values[i - 1]} to ${values[i]} at sample $i',
        );
      }
    }

    // 1. Open real iOS software keyboard (cold start may take ~1s on simulator)
    await tester.tap(fieldFinder);
    final openKb = await sampleDockTrajectory(
      'OPEN_KB',
      duration: const Duration(milliseconds: 1500),
      waitUntilKeyboardUp: true,
    );
    expectMonotonicNonDecreasing('OPEN_KB', openKb);
    expect(openKb.last, greaterThan(280));

    // 2. Real Keyboard (~329px) -> '+' Options Tray (139px): strictly non-increasing,
    //    AND smooth multi-frame glide (never a single-frame teleport!).
    await tester.tap(plusFinder);
    final kbToPlus = await sampleDockTrajectory(
      'KB_TO_PLUS',
      duration: const Duration(milliseconds: 600),
    );
    expectMonotonicNonIncreasing('KB_TO_PLUS', kbToPlus);
    expect(kbToPlus.last, closeTo(139.0, 1.0));
    expect(
      kbToPlus.where((h) => h < 315 && h > 145).length,
      greaterThanOrEqualTo(3),
      reason: 'KB_TO_PLUS should glide smoothly across intermediate frames instead of teleporting',
    );

    // 3. '+' Options Tray (139px) -> Real Keyboard (~329px): strictly non-decreasing, zero dip!
    await tester.tap(fieldFinder);
    final plusToKb = await sampleDockTrajectory(
      'PLUS_TO_KB',
      duration: const Duration(milliseconds: 700),
      waitUntilKeyboardUp: true,
    );
    expectMonotonicNonDecreasing('PLUS_TO_KB', plusToKb);
    expect(plusToKb.last, greaterThan(280));

    // 4. Real Keyboard (~329px) -> Closed (34px) via FocusManager unfocus:
    //    strictly non-increasing AND smooth multi-frame glide!
    FocusManager.instance.primaryFocus?.unfocus();
    final dismissKb = await sampleDockTrajectory(
      'DISMISS_KB',
      duration: const Duration(milliseconds: 600),
    );
    expectMonotonicNonIncreasing('DISMISS_KB', dismissKb);
    expect(dismissKb.last, closeTo(34.0, 1.0));
    expect(
      dismissKb.where((h) => h < 315 && h > 40).length,
      greaterThanOrEqualTo(3),
      reason: 'DISMISS_KB should glide smoothly across intermediate frames instead of teleporting',
    );

    // 5. Closed (34px) -> '+' Options (139px) -> Closed (34px)
    await tester.tap(plusFinder);
    final closedToPlus = await sampleDockTrajectory(
      'CLOSED_TO_PLUS',
      duration: const Duration(milliseconds: 450),
    );
    expectMonotonicNonDecreasing('CLOSED_TO_PLUS', closedToPlus);
    expect(closedToPlus.last, closeTo(139.0, 1.0));

    await tester.tap(plusFinder);
    final plusToClosed = await sampleDockTrajectory(
      'PLUS_TO_CLOSED',
      duration: const Duration(milliseconds: 450),
    );
    expectMonotonicNonIncreasing('PLUS_TO_CLOSED', plusToClosed);
    expect(plusToClosed.last, closeTo(34.0, 1.0));

    expect(tester.takeException(), isNull);
  });

  testWidgets('real iOS simulator live emoji panel has identical height and bottom edge from direct open vs focused keyboard', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.white,
            resizeToAvoidBottomInset: false,
            body: SafeArea(
              bottom: false,
              child: ChatPane(mobile: true, onBack: () {}),
            ),
          ),
        ),
      ),
    );
    container.read(engineProvider).upsertExternalConversation(
      Conversation(
        id: 0,
        name: 'ECS Alice',
        preview: '你好',
        updatedAt: DateTime(2026, 12, 16),
        unread: 0,
      ),
    );
    container.read(selectedConversationProvider.notifier).select(0);
    await tester.pumpAndSettle();

    final dockFinder = find.byKey(const Key('chat-unified-bottom-dock'));
    final emojiToggle = find.byKey(const Key('composer-emoji-toggle'));
    final emojiPanel = find.byKey(const Key('emoji-picker-panel'));
    final fieldFinder = find.byKey(const Key('composer'));

    Future<void> waitMs(int ms) async {
      final sw = Stopwatch()..start();
      while (sw.elapsedMilliseconds < ms) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    // 1. Direct open emoji (before keyboard focus)
    await tester.tap(emojiToggle);
    await waitMs(400);
    final directDock = tester.getRect(dockFinder);
    final directEmoji = tester.getRect(emojiPanel);
    debugPrint('[EMOJI_DIRECT] dock=$directDock emoji=$directEmoji');
    expect(directEmoji.height, closeTo(directDock.height, 0.5));
    expect(directEmoji.bottom, closeTo(directDock.bottom, 0.5));

    // Close emoji
    await tester.tapAt(const Offset(200, 200));
    await waitMs(400);

    // 2. Focus real iOS keyboard, wait until open, then tap emoji!
    await tester.tap(fieldFinder);
    await waitMs(700);
    await tester.tap(emojiToggle);
    await waitMs(500);
    final focusedDock = tester.getRect(dockFinder);
    final focusedEmoji = tester.getRect(emojiPanel);
    debugPrint('[EMOJI_FOCUSED] dock=$focusedDock emoji=$focusedEmoji');
    expect(focusedEmoji.height, closeTo(focusedDock.height, 0.5));
    expect(focusedEmoji.bottom, closeTo(focusedDock.bottom, 0.5));
    expect(focusedDock.height, closeTo(directDock.height, 2.0));

    // 3. Close & direct open again -> strictly identical!
    await tester.tapAt(const Offset(200, 200));
    await waitMs(400);
    await tester.tap(emojiToggle);
    await waitMs(400);
    final directAgainDock = tester.getRect(dockFinder);
    final directAgainEmoji = tester.getRect(emojiPanel);
    debugPrint('[EMOJI_DIRECT_AGAIN] dock=$directAgainDock emoji=$directAgainEmoji');
    expect(directAgainDock.height, closeTo(focusedDock.height, 0.5));
    expect(directAgainEmoji.height, closeTo(focusedEmoji.height, 0.5));
    expect(directAgainEmoji.bottom, closeTo(focusedEmoji.bottom, 0.5));

    expect(tester.takeException(), isNull);
  });
}
