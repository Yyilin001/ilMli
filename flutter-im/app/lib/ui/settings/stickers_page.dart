import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';

/// Cloud custom stickers page backed by `GET/DELETE /api/me/stickers`.
class StickersPage extends ConsumerStatefulWidget {
  const StickersPage({super.key});

  @override
  ConsumerState<StickersPage> createState() => _StickersPageState();
}

class _StickersPageState extends ConsumerState<StickersPage> {
  bool _loading = true;
  List<AccountStickerSummary> _stickers = const <AccountStickerSummary>[];
  final Map<String, Uint8List> _bytesCache = <String, Uint8List>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final list = await settings.listStickers();
      if (!mounted) return;
      setState(() {
        _stickers = list;
        _loading = false;
      });
      for (final s in list.take(24)) {
        if (_bytesCache.containsKey(s.stickerId)) continue;
        unawaited(_fetchBytes(settings, s.stickerId));
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchBytes(
    ImAccountSettingsClient settings,
    String stickerId,
  ) async {
    final data = await settings.downloadStickerBytes(stickerId);
    if (data != null && mounted) {
      setState(() => _bytesCache[stickerId] = data);
    }
  }

  Future<void> _delete(AccountStickerSummary sticker) async {
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) return;
    try {
      await settings.deleteSticker(sticker.stickerId);
      if (!mounted) return;
      setState(() {
        _stickers = _stickers
            .where((s) => s.stickerId != sticker.stickerId)
            .toList();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已删除表情')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除表情失败：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('stickers-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('我的表情包'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kImGreen))
          : _stickers.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '暂无自定义表情\n长按聊天中的图片选择「存为表情」即可同步到云端',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: kImMuted, height: 1.6),
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _stickers.length,
              itemBuilder: (context, index) {
                final item = _stickers[index];
                final bytes = _bytesCache[item.stickerId];
                return GestureDetector(
                  onLongPress: () => unawaited(_delete(item)),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE7ECE9)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: bytes != null
                        ? Image.memory(bytes, fit: BoxFit.contain)
                        : const Center(
                            child: Icon(
                              Icons.emoji_emotions_outlined,
                              color: kImMuted,
                            ),
                          ),
                  ),
                );
              },
            ),
    );
  }
}
