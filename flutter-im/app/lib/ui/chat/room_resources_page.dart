import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus, XFile;
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';

/// Room media & file resources page backed by
/// `POST /api/rooms/{roomID}/resources/query`.
class RoomResourcesPage extends ConsumerStatefulWidget {
  const RoomResourcesPage({
    super.key,
    required this.slotId,
    required this.roomTitle,
  });

  final int slotId;
  final String roomTitle;

  @override
  ConsumerState<RoomResourcesPage> createState() => _RoomResourcesPageState();
}

class _RoomResourcesPageState extends ConsumerState<RoomResourcesPage> {
  static const _categories = <(String, String)>[
    ('all', '全部'),
    ('image', '图片'),
    ('video', '视频'),
    ('file', '文件'),
  ];

  String _category = 'all';
  bool _loading = true;
  String? _error;
  List<RoomResourceSummary> _items = const <RoomResourceSummary>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final roomId = ref
        .read(liveRuntimeProvider.notifier)
        .roomIdForSlot(widget.slotId);
    final client = ref.read(imAccountSettingsClientProvider);
    if (roomId == null || client == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '当前会话未绑定云端房间';
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await client.queryRoomResources(
        roomId: roomId,
        category: _category,
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '加载聊天文件失败：$e';
        _loading = false;
      });
    }
  }

  IconData _iconFor(String contentType) {
    final lower = contentType.toLowerCase();
    if (lower.startsWith('image/')) return Icons.image_outlined;
    if (lower.startsWith('video/')) return Icons.videocam_outlined;
    if (lower.startsWith('audio/')) return Icons.graphic_eq_rounded;
    return Icons.insert_drive_file_outlined;
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '未知大小';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _download(RoomResourceSummary item) async {
    final roomId = ref
        .read(liveRuntimeProvider.notifier)
        .roomIdForSlot(widget.slotId);
    final media = await ref.read(imMediaRemoteServiceProvider.future);
    if (media == null || roomId == null) return;
    try {
      final file = await media.downloadMediaToCache(
        mediaId: item.mediaId,
        roomId: roomId,
        messageId: item.messageId,
      );
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: item.displayName),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('拉取资源失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('room-resources-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: Text('${widget.roomTitle} · 文件与媒体'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (key, label) in _categories)
                  ChoiceChip(
                    key: ValueKey('room-res-$key'),
                    label: Text(label),
                    selected: _category == key,
                    onSelected: (_) {
                      if (_category == key) return;
                      setState(() => _category = key);
                      unawaited(_load());
                    },
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kImGreen))
                : _error != null
                ? Center(
                    child: Text(_error!, style: const TextStyle(color: kImMuted)),
                  )
                : _items.isEmpty
                ? const Center(
                    child: Text(
                      '暂无相关聊天文件或媒体',
                      style: TextStyle(fontSize: 13, color: kImMuted),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final dt = DateTime.fromMillisecondsSinceEpoch(
                        item.createdAtMs,
                      );
                      final dateLabel = item.createdAtMs > 0
                          ? '${dt.year}/${dt.month}/${dt.day}'
                          : '';
                      return IosAlignedCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: kImGreen.withValues(alpha: 0.12),
                            foregroundColor: kImGreen,
                            child: Icon(_iconFor(item.contentType), size: 20),
                          ),
                          title: Text(
                            item.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: kImInk,
                            ),
                          ),
                          subtitle: Text(
                            [
                              _formatSize(item.byteCount),
                              if (dateLabel.isNotEmpty) dateLabel,
                            ].join(' · '),
                            style: const TextStyle(fontSize: 12, color: kImMuted),
                          ),
                          trailing: IconButton(
                            tooltip: '下载',
                            icon: const Icon(
                              Icons.download_rounded,
                              color: kImGreen,
                            ),
                            onPressed: () => unawaited(_download(item)),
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
