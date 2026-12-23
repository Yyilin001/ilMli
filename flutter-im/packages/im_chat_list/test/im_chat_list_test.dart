import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:im_chat_list/im_chat_list.dart';

void main() {
  test(
    'ChatListController manages anchor, unseen count, and pagination guards',
    () async {
      final controller = ChatListController<String>();
      addTearDown(controller.dispose);

      expect(controller.isAtLatest, isTrue);
      expect(controller.anchorKey, isNull);
      expect(controller.unseenNewerCount, 0);

      // Arriving items while at latest do not increment unseen count.
      controller.recordNewerItemsArrived(3);
      expect(controller.unseenNewerCount, 0);

      // Jumping to an item promotes it as anchor and marks not-at-latest.
      controller.jumpToItem('msg-42', alignment: 0.35);
      expect(controller.anchorKey, 'msg-42');
      expect(controller.isAtLatest, isFalse);

      controller.recordNewerItemsArrived(2);
      expect(controller.unseenNewerCount, 2);

      // jumpToLatest resets anchor, unseen count, and at-latest flag.
      controller.jumpToLatest();
      expect(controller.anchorKey, isNull);
      expect(controller.unseenNewerCount, 0);
      expect(controller.isAtLatest, isTrue);

      // Re-entrancy guard prevents concurrent duplicate older loads.
      final completer = Completer<void>();
      var calls = 0;
      final first = controller.triggerLoadOlder(() {
        calls += 1;
        return completer.future;
      });
      final second = controller.triggerLoadOlder(() async {
        calls += 1;
      });
      expect(controller.isLoadingOlder, isTrue);
      expect(calls, 1);
      completer.complete();
      await Future.wait([first, second]);
      expect(controller.isLoadingOlder, isFalse);
    },
  );

  testWidgets(
    'Short list aligns to top, preserves tap hit-testing, and transitions smoothly when full',
    (tester) async {
      final controller = ChatListController<String>();
      addTearDown(controller.dispose);

      String? tappedId;
      Widget buildList(List<String> items) => Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 390,
          height: 600,
          child: BidirectionalChatListView<String, String>(
            items: items,
            itemKey: (id) => id,
            controller: controller,
            alignShortListToTop: true,
            itemBuilder: (_, id, _) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => tappedId = id,
              child: SizedBox(height: 50, child: Text(id)),
            ),
          ),
        ),
      );

      // 1. Short list (2 items = 100px < 600px viewport) aligns near top.
      await tester.pumpWidget(buildList(['m2', 'm1']));
      await tester.pumpAndSettle();

      final m1Top = tester.getTopLeft(find.text('m1')).dy;
      final m2Top = tester.getTopLeft(find.text('m2')).dy;
      expect(m1Top, lessThan(80));
      expect(m2Top, greaterThan(m1Top));

      // Tap hit-testing must match painted top-aligned coordinates.
      await tester.tap(find.text('m1'));
      await tester.pump();
      expect(tappedId, 'm1');

      await tester.tap(find.text('m2'));
      await tester.pump();
      expect(tappedId, 'm2');

      // 2. Growing past viewport height transitions smoothly to bottom-anchored latest.
      final fullItems = [for (var i = 20; i >= 1; i--) 'm$i'];
      await tester.pumpWidget(buildList(fullItems));
      await tester.pumpAndSettle();

      // Newest item 'm20' sits near the bottom of the 600px viewport.
      final newestBottom = tester.getBottomLeft(find.text('m20')).dy;
      expect(newestBottom, greaterThan(500));
    },
  );

  testWidgets(
    'O(1) jumpToItem places target near requested alignment in mixed-height list',
    (tester) async {
      final controller = ChatListController<String>();
      addTearDown(controller.dispose);

      final items = [for (var i = 80; i >= 1; i--) 'msg-$i'];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 390,
            height: 500,
            child: BidirectionalChatListView<String, String>(
              items: items,
              itemKey: (id) => id,
              controller: controller,
              itemBuilder: (_, id, index) => SizedBox(
                // Mixed heights: simulate text (44px) vs image (140px).
                height: index.isEven ? 44 : 140,
                child: Text(id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.jumpToItem('msg-40', alignment: 0.3);
      await tester.pumpAndSettle();

      expect(find.text('msg-40'), findsOneWidget);
      final targetY = tester.getTopLeft(find.text('msg-40')).dy;
      // Should sit in upper-middle band of the 500px viewport.
      expect(targetY, greaterThanOrEqualTo(0));
      expect(targetY, lessThan(320));

      // jumpToLatest returns cleanly to the newest message 'msg-80'.
      controller.jumpToLatest();
      await tester.pumpAndSettle();
      expect(find.text('msg-80'), findsOneWidget);
    },
  );

  testWidgets(
    'Preserves top-visible reading row across keyboard viewport resize',
    (tester) async {
      final controller = ChatListController<String>();
      addTearDown(controller.dispose);

      final items = [for (var i = 60; i >= 1; i--) 'row-$i'];
      double viewportHeight = 600;
      late StateSetter updateHeight;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            updateHeight = setState;
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 390,
                  height: viewportHeight,
                  child: BidirectionalChatListView<String, String>(
                    items: items,
                    itemKey: (id) => id,
                    controller: controller,
                    preserveReadingPosition: true,
                    itemBuilder: (_, id, _) =>
                        SizedBox(height: 60, child: Text(id)),
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Scroll into history and lock anchor.
      controller.jumpToItem('row-30', alignment: 0.5);
      await tester.pumpAndSettle();

      // Find the top-most visible row before keyboard shrinks viewport.
      String? topRowId;
      double topRowDy = double.infinity;
      for (final id in items) {
        final finder = find.text(id);
        if (finder.evaluate().isNotEmpty) {
          final dy = tester.getTopLeft(finder).dy;
          if (dy >= 0 && dy < topRowDy) {
            topRowDy = dy;
            topRowId = id;
          }
        }
      }
      expect(topRowId, isNotNull);

      // Simulate keyboard opening: resize the SAME viewport from 600px -> 340px.
      updateHeight(() => viewportHeight = 340);
      await tester.pumpAndSettle();

      expect(find.text(topRowId!), findsOneWidget);
      final afterDy = tester.getTopLeft(find.text(topRowId)).dy;
      expect((afterDy - topRowDy).abs(), lessThan(2.0));
    },
  );

  testWidgets(
    'Preserves reading position when an item above dynamically grows in height',
    (tester) async {
      final controller = ChatListController<String>();
      addTearDown(controller.dispose);

      final items = [for (var i = 60; i >= 1; i--) 'item-$i'];
      var expandedHeight = 60.0;
      late StateSetter triggerReflow;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            triggerReflow = setState;
            return Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                width: 390,
                height: 500,
                child: BidirectionalChatListView<String, String>(
                  items: items,
                  itemKey: (id) => id,
                  controller: controller,
                  preserveReadingPosition: true,
                  itemBuilder: (_, id, _) => SizedBox(
                    // Simulate an image above the reading row expanding asynchronously.
                    height: id == 'item-28' ? expandedHeight : 60,
                    child: Text(id),
                  ),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      controller.jumpToItem('item-30', alignment: 0.5);
      await tester.pumpAndSettle();

      // Record the top-most visible reading row before item-30 expands.
      String? topRowId;
      double topRowDy = double.infinity;
      for (final id in items) {
        final finder = find.text(id);
        if (finder.evaluate().isNotEmpty) {
          final dy = tester.getTopLeft(finder).dy;
          if (dy >= 0 && dy < topRowDy) {
            topRowDy = dy;
            topRowId = id;
          }
        }
      }
      expect(topRowId, isNotNull);

      // Expand item-28 (below the top reading row) from 60px -> 180px.
      triggerReflow(() => expandedHeight = 180.0);
      await tester.pumpAndSettle();

      // Top-most reading row must remain stationary without jumping.
      final afterDy = tester.getTopLeft(find.text(topRowId!)).dy;
      expect((afterDy - topRowDy).abs(), lessThan(2.0));
    },
  );

  testWidgets(
    'Triggers onLoadOlder once near top edge and handles empty / single item safely',
    (tester) async {
      final controller = ChatListController<String>();
      addTearDown(controller.dispose);

      // Empty list renders without error.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 390,
            height: 500,
            child: BidirectionalChatListView<String, String>(
              items: const [],
              itemKey: (id) => id,
              controller: controller,
              itemBuilder: (_, id, _) => Text(id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Single item renders cleanly near top.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 390,
            height: 500,
            child: BidirectionalChatListView<String, String>(
              items: const ['only-1'],
              itemKey: (id) => id,
              controller: controller,
              itemBuilder: (_, id, _) => SizedBox(height: 44, child: Text(id)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('only-1'), findsOneWidget);

      // Full list triggers onLoadOlder when scrolled near older boundary.
      var olderLoads = 0;
      final items = [for (var i = 30; i >= 1; i--) 'item-$i'];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 390,
            height: 500,
            child: BidirectionalChatListView<String, String>(
              items: items,
              itemKey: (id) => id,
              controller: controller,
              onLoadOlder: () async {
                olderLoads += 1;
              },
              itemBuilder: (_, id, _) => SizedBox(height: 60, child: Text(id)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.scrollController.jumpTo(
        controller.scrollController.position.maxScrollExtent,
      );
      await tester.pumpAndSettle();
      expect(olderLoads, greaterThanOrEqualTo(1));
    },
  );
}
