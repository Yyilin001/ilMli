import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';

/// Cloud-synced favorites list backed by `PersonalSyncPayload.favoriteSnapshot`
/// via `favoritesProvider`.
class FavoritesPage extends ConsumerStatefulWidget {
  const FavoritesPage({super.key});

  @override
  ConsumerState<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends ConsumerState<FavoritesPage> {
  final TextEditingController _queryController = TextEditingController();
  bool _loadingRemote = true;

  @override
  void initState() {
    super.initState();
    unawaited(_syncRemote());
  }

  Future<void> _syncRemote() async {
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) {
      if (mounted) setState(() => _loadingRemote = false);
      return;
    }
    try {
      final list = await settings.listFavorites();
      if (!mounted) return;
      final notifier = ref.read(favoritesProvider.notifier);
      for (final item in list) {
        notifier.apply(item.favoriteId, item);
      }
    } catch (_) {
      // Keep live-synced favorites if HTTP fetch fails.
    } finally {
      if (mounted) setState(() => _loadingRemote = false);
    }
  }

  Future<void> _deleteFavorite(LiveFavoriteRecord fav) async {
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) return;
    try {
      await settings.deleteFavorite(fav.favoriteId);
      ref.read(favoritesProvider.notifier).apply(fav.favoriteId, null);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除收藏')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除收藏失败：$e')),
      );
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _queryController.text.trim().toLowerCase();
    final items = ref.watch(favoritesProvider).values.toList()
      ..sort((a, b) => b.savedAtMs.compareTo(a.savedAtMs));
    final filtered = query.isEmpty
        ? items
        : items
              .where(
                (f) =>
                    f.text.toLowerCase().contains(query) ||
                    f.senderName.toLowerCase().contains(query) ||
                    f.sourceName.toLowerCase().contains(query),
              )
              .toList();

    return Scaffold(
      key: const Key('favorites-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('我的收藏'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              key: const Key('favorites-search-input'),
              controller: _queryController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '搜索收藏内容、发送者或来源会话',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                filled: true,
                fillColor: kImBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: _loadingRemote && filtered.isEmpty
                ? const Center(child: CircularProgressIndicator(color: kImGreen))
                : filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.star_border_rounded,
                          size: 48,
                          color: kImMuted.withValues(alpha: 0.45),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          items.isEmpty ? '暂无云端收藏记录' : '没有匹配的收藏内容',
                          style: const TextStyle(fontSize: 14, color: kImMuted),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final fav = filtered[index];
                      final dt = DateTime.fromMillisecondsSinceEpoch(
                        fav.savedAtMs,
                      );
                      final dateLabel =
                          '${dt.year}/${dt.month}/${dt.day} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                      final summary = fav.text.trim().isNotEmpty
                          ? fav.text.trim()
                          : (fav.attachmentCount > 0
                                ? '[${fav.attachmentCount} 个附件]'
                                : '[空内容]');
                      return IosAlignedCard(
                        padding: const EdgeInsets.all(14),
                        child: InkWell(
                          onTap: () {
                            unawaited(
                              Clipboard.setData(ClipboardData(text: summary)),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已复制收藏内容')),
                            );
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                summary,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: kImInk,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      [
                                        if (fav.senderName.isNotEmpty)
                                          fav.senderName,
                                        if (fav.sourceName.isNotEmpty)
                                          fav.sourceName,
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: kImMuted,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    dateLabel,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: kImMuted,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: '删除收藏',
                                    constraints: const BoxConstraints(
                                      minWidth: 28,
                                      minHeight: 28,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: kImMuted,
                                    ),
                                    onPressed: () =>
                                        unawaited(_deleteFavorite(fav)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
