import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_im/core/chat_engine.dart';
import 'package:flutter_im/core/models.dart';
import 'package:flutter_im/state/im_providers.dart';
import 'package:flutter_im/state/live_runtime.dart';
import 'package:flutter_im/ui/workspace.dart';
import 'package:material_ui/material_ui.dart';

Uint8List _encodeTestPng(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(42, 138, 112));
  return Uint8List.fromList(img.encodePng(image));
}

Uint8List _encodeTestGif(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(210, 90, 48));
  return Uint8List.fromList(img.encodeGif(image));
}

void main() {
  test('composerOptionsTrayHeight matches iOS compact 1-row and 2-row heights', () {
    expect(
      composerOptionsTrayHeight(
        supportsCamera: true,
        hasVideo: true,
        hasFile: true,
        hasMention: false,
        hasCall: false,
      ),
      105.0,
    );
    expect(
      composerOptionsTrayHeight(
        supportsCamera: true,
        hasVideo: true,
        hasFile: true,
        hasMention: false,
        hasCall: true,
      ),
      200.0,
    );
    expect(
      composerOptionsTrayHeight(
        supportsCamera: true,
        hasVideo: true,
        hasFile: true,
        hasMention: true,
        hasCall: false,
      ),
      200.0,
    );
  });

  test(
    'prepareStagedPhotoForComposer prepares standard JPEG + thumbnail off-main-isolate and preserves raw file',
    () async {
      final dir = await Directory.systemTemp.createTemp('im_staged_photo_test_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final rawFile = File('${dir.path}/oversized.png');
      await rawFile.writeAsBytes(_encodeTestPng(3000, 1800), flush: true);

      final prepared = await prepareStagedPhotoForComposer(
        rawFile,
        tempDirectory: dir,
      );

      expect(prepared.isGif, isFalse);
      expect(prepared.width, 3000);
      expect(prepared.height, 1800);
      expect(prepared.rawFile.path, rawFile.path);
      expect(prepared.thumbnailBytes, isNotNull);
      expect(prepared.thumbnailBytes!, isNotEmpty);
      expect(prepared.ownsStandardFile, isTrue);
      expect(prepared.standardFile.path, isNot(rawFile.path));
      expect(await prepared.standardFile.exists(), isTrue);

      final decodedStd = img.decodeImage(
        await prepared.standardFile.readAsBytes(),
      );
      expect(decodedStd, isNotNull);
      expect(decodedStd!.width, 2560);
      expect(decodedStd.height, 1536);

      await prepared.disposeTempFiles();
      expect(await prepared.standardFile.exists(), isFalse);
      expect(await rawFile.exists(), isTrue);
    },
  );

  test('prepareStagedPhotoForComposer preserves GIF verbatim', () async {
    final dir = await Directory.systemTemp.createTemp('im_staged_gif_test_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final gifFile = File('${dir.path}/anim.gif');
    await gifFile.writeAsBytes(_encodeTestGif(64, 64), flush: true);

    final prepared = await prepareStagedPhotoForComposer(
      gifFile,
      tempDirectory: dir,
    );

    expect(prepared.isGif, isTrue);
    expect(prepared.ownsStandardFile, isFalse);
    expect(prepared.standardFile.path, gifFile.path);
    expect(prepared.standardByteCount, prepared.rawByteCount);
    expect(prepared.thumbnailBytes, isNotNull);
  });

  testWidgets(
    'StagedAttachmentStrip keeps locked 116px height across preparing, original toggle, preview and removal',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('im_strip_widget_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final thumbBytes = _encodeTestPng(32, 32);
      final rawFile = File('${dir.path}/photo.jpg')
        ..writeAsBytesSync(thumbBytes);
      final docFile = File('${dir.path}/report.pdf')
        ..writeAsBytesSync(List<int>.filled(4096, 1));

      var originalPhotos = false;
      String? previewedId;
      var items = <StagedMediaItem>[
        StagedMediaItem(
          id: 'p1',
          kind: StagedMediaKind.photo,
          displayName: 'photo.jpg',
          rawFile: rawFile,
          rawByteCount: 3 * 1024 * 1024,
          standardFile: rawFile,
          standardByteCount: 420 * 1024,
          thumbnailBytes: thumbBytes,
          isPreparing: true,
        ),
        StagedMediaItem(
          id: 'f1',
          kind: StagedMediaKind.file,
          displayName: 'report.pdf',
          rawFile: docFile,
          rawByteCount: 4096,
        ),
      ];

      late StateSetter hostSetState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                hostSetState = setState;
                return StagedAttachmentStrip(
                  items: items,
                  originalPhotos: originalPhotos,
                  isSending: false,
                  onToggleOriginal: () =>
                      setState(() => originalPhotos = !originalPhotos),
                  onRemove: (id) => setState(
                    () => items = items.where((e) => e.id != id).toList(),
                  ),
                  onPreviewPhoto: (item) => previewedId = item.id,
                );
              },
            ),
          ),
        ),
      );

      final stripFinder = find.byKey(const Key('staged-attachment-strip'));
      expect(tester.getSize(stripFinder).height, 116.0);
      expect(find.text('已选 2 项'), findsOneWidget);

      // Transition from preparing to ready: height stays locked at 116px.
      hostSetState(() {
        items = [items[0].copyWith(isPreparing: false), items[1]];
      });
      await tester.pump();
      expect(tester.getSize(stripFinder).height, 116.0);
      expect(find.text('420 KB'), findsOneWidget);
      expect(find.text('report.pdf'), findsOneWidget);

      // Toggle 原图 ON: height stays locked at 116px, status & size update immediately.
      await tester.tap(find.byKey(const Key('staged-original-toggle')));
      await tester.pumpAndSettle();
      expect(tester.getSize(stripFinder).height, 116.0);
      expect(find.text('原图 · 保留原始画质与拍摄信息'), findsOneWidget);
      expect(find.text('3.0 MB'), findsOneWidget);

      // Tap photo card -> preview callback triggers.
      await tester.tap(find.byKey(const ValueKey('staged-card-p1')));
      await tester.pump();
      expect(previewedId, 'p1');

      // Remove document card -> height still locked at 116px.
      await tester.tap(find.byKey(const ValueKey('staged-remove-f1')));
      await tester.pump();
      expect(tester.getSize(stripFinder).height, 116.0);
      expect(find.text('report.pdf'), findsNothing);
    },
  );

  testWidgets(
    'mobile chat unified bottom dock stays jump-free across real Face ID iPhone padding collapse and all keyboard/tray transitions',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      const homeIndicator = 34.0;

      // Mirrors real iOS MediaQuery behavior: viewPadding.bottom stays 34 while
      // padding.bottom collapses to max(0, 34 - viewInsets.bottom) as keyboard moves!
      void setRealIosKeyboard(double kb) {
        tester.view.viewPadding = const FakeViewPadding(
          top: 59,
          bottom: homeIndicator,
        );
        tester.view.viewInsets = FakeViewPadding(bottom: kb);
        tester.view.padding = FakeViewPadding(
          top: 59,
          bottom: kb >= homeIndicator ? 0 : homeIndicator - kb,
        );
      }

      setRealIosKeyboard(0);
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
      addTearDown(() {
        container.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewPadding();
        tester.view.resetPadding();
        tester.view.resetViewInsets();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Workspace()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('测试会话'));
      await tester.pumpAndSettle();

      final dock = find.byKey(const Key('chat-unified-bottom-dock'));
      final composer = find.byKey(const Key('mobile-composer-bar'));
      final plus = find.byKey(const Key('chat-attachments'));

      // 1. Closed state: dock holds exact Home Indicator inset (34px).
      expect(tester.getSize(dock).height, 34.0);
      expect(tester.getBottomLeft(composer).dy, closeTo(852 - 34, 0.5));

      // 2. Keyboard opens frame-by-frame (crossing the 34px Home Indicator threshold):
      //    zero jump at kb=17, kb=34, kb=120, kb=336.
      for (final kb in [17.0, 34.0, 120.0, 240.0, 336.0]) {
        setRealIosKeyboard(kb);
        await tester.pump();
        final expected = kb > 34 ? kb : 34.0;
        expect(tester.getSize(dock).height, closeTo(expected, 0.5));
        expect(tester.getBottomLeft(composer).dy, closeTo(852 - expected, 0.5));
      }

      // 3. Keyboard (336) -> Tap `+` (105 + 34 = 139): composer does NOT spike upward
      //    and smoothly animates down from 336 -> 139 even if keyboard drops abruptly!
      final composerBottomAtKb = tester.getBottomLeft(composer).dy;
      await tester.tap(plus);
      await tester.pump();
      expect(tester.getSize(dock).height, closeTo(336.0, 0.5));
      expect(tester.getBottomLeft(composer).dy, closeTo(composerBottomAtKb, 0.5));

      setRealIosKeyboard(0);
      await tester.pump(const Duration(milliseconds: 60));
      final midHeight = tester.getSize(dock).height;
      expect(midHeight, allOf(lessThan(330.0), greaterThan(145.0)));

      await tester.pumpAndSettle();
      expect(tester.getSize(dock).height, closeTo(139.0, 0.5));
      expect(find.byKey(const Key('attachment-panel')), findsOneWidget);

      // 4. `+` (139) -> Tap TextField -> Keyboard rises (0 -> 17 -> 34 -> 90 -> 180 -> 336):
      //    dock MUST NEVER dip below 139!
      await tester.tap(find.byKey(const Key('composer')));
      await tester.pump();
      expect(tester.getSize(dock).height, closeTo(139.0, 0.5));

      for (final kb in [17.0, 34.0, 90.0, 139.0, 180.0, 260.0, 336.0]) {
        setRealIosKeyboard(kb);
        await tester.pump(const Duration(milliseconds: 16));
        final expected = kb > 139.0 ? kb : 139.0;
        expect(tester.getSize(dock).height, closeTo(expected, 0.5));
      }
      await tester.pumpAndSettle();
      expect(tester.getSize(dock).height, closeTo(336.0, 0.5));
      expect(find.byKey(const Key('attachment-panel')), findsNothing);

      // 5. Dismiss keyboard cleanly -> back to 34px.
      setRealIosKeyboard(0);
      await tester.pumpAndSettle();
      expect(tester.getSize(dock).height, closeTo(34.0, 0.5));

      // 6. Hardware-keyboard fallback: open `+` (139), tap composer with NO soft keyboard ->
      //    after grace timer + animation, panel cleanly unmounts and dock returns to 34px.
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(tester.getSize(dock).height, closeTo(139.0, 0.5));
      await tester.tap(find.byKey(const Key('composer')));
      await tester.pump(const Duration(milliseconds: 360));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-panel')), findsNothing);
      expect(tester.getSize(dock).height, closeTo(34.0, 0.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'live chatroom emoji panel matches exact dock height and bottom whether opened directly or from focused keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      const homeIndicator = 34.0;

      void setRealIosKeyboard(double kb) {
        tester.view.viewPadding = const FakeViewPadding(
          top: 59,
          bottom: homeIndicator,
        );
        tester.view.viewInsets = FakeViewPadding(bottom: kb);
        tester.view.padding = FakeViewPadding(
          top: 59,
          bottom: kb >= homeIndicator ? 0 : homeIndicator - kb,
        );
      }

      setRealIosKeyboard(0);
      final container = ProviderContainer();
      addTearDown(() {
        container.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewPadding();
        tester.view.resetPadding();
        tester.view.resetViewInsets();
      });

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
          name: 'ECS Bob',
          preview: '你好',
          updatedAt: DateTime(2026, 12, 16),
          unread: 0,
        ),
      );
      container.read(selectedConversationProvider.notifier).select(0);
      await tester.pumpAndSettle();

      final dock = find.byKey(const Key('chat-unified-bottom-dock'));
      final emojiToggle = find.byKey(const Key('composer-emoji-toggle'));
      final emojiPanel = find.byKey(const Key('emoji-picker-panel'));
      final composerField = find.byKey(const Key('composer'));

      // Path A: Focus keyboard (329px), then tap Emoji, then simulate intermediate
      // dismissing keyboard frames (270 -> 210 -> 185 -> 110 -> 34 -> 0) which used
      // to overwrite _lastKeyboardHeight and leave a blank gap below the emoji panel!
      await tester.tap(composerField);
      await tester.pump();
      for (final kb in [180.0, 280.0, 329.0]) {
        setRealIosKeyboard(kb);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.tap(emojiToggle);
      await tester.pump();
      for (final kb in [270.0, 210.0, 185.0, 110.0, 34.0, 0.0]) {
        setRealIosKeyboard(kb);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      final focusedDockRect = tester.getRect(dock);
      final focusedEmojiRect = tester.getRect(emojiPanel);
      expect(focusedDockRect.height, closeTo(329.0, 0.5));
      expect(focusedEmojiRect.height, closeTo(focusedDockRect.height, 0.5));
      expect(focusedEmojiRect.bottom, closeTo(852.0, 0.5));

      // Dismiss emoji panel cleanly (simulate back/tap chat area)
      await tester.tapAt(const Offset(200, 200));
      await tester.pumpAndSettle();
      expect(emojiPanel, findsNothing);

      // Path B: Open emoji directly (without keyboard focus):
      // height & bottom edge must be 100% identical to Path A!
      await tester.tap(emojiToggle);
      await tester.pumpAndSettle();

      final directDockRect = tester.getRect(dock);
      final directEmojiRect = tester.getRect(emojiPanel);
      expect(directDockRect.height, closeTo(focusedDockRect.height, 0.5));
      expect(directEmojiRect.height, closeTo(focusedEmojiRect.height, 0.5));
      expect(directEmojiRect.bottom, closeTo(852.0, 0.5));
      expect(tester.takeException(), isNull);
    },
  );
}
