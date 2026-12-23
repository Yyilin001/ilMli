import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart' show MediaId, MessageId, RoomId;
import 'package:im_thumbhash/im_thumbhash.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/models.dart';
import '../../state/protocol_bridge.dart';

const _kGreen = Color(0xFF147D64);
const _kInk = Color(0xFF1D352E);
const _kMuted = Color(0xFF6B7B75);

/// In-memory cache of downloaded video files so scrolling never reloads/flashes.
final Map<String, File> _resolvedVideoFiles = <String, File>{};

/// Borderless muted auto-playing video bubble aligned with iOS `IMApp`.
class VideoMessageBubble extends ConsumerStatefulWidget {
  const VideoMessageBubble({super.key, required this.video});

  final VideoMessageData video;

  @override
  ConsumerState<VideoMessageBubble> createState() => _VideoMessageBubbleState();
}

class _VideoMessageBubbleState extends ConsumerState<VideoMessageBubble> {
  ui.Image? _thumbImage;
  File? _videoFile;
  VideoPlayerController? _controller;
  bool _failed = false;
  double _downloadProgress = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_decodeThumb());
    final cached = _resolvedVideoFiles[widget.video.remoteMediaId];
    if (cached != null && cached.existsSync()) {
      _videoFile = cached;
      unawaited(_initInlinePlayer(cached));
    } else {
      unawaited(_downloadAndPlay());
    }
  }

  Future<void> _decodeThumb() async {
    final hash = widget.video.thumbHashBytes;
    if (hash == null || hash.length < 5) return;
    try {
      final decoded = ThumbHash.thumbHashToRgba(hash);
      if (decoded == null) return;
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        decoded.rgba,
        decoded.width,
        decoded.height,
        ui.PixelFormat.rgba8888,
        c.complete,
      );
      final img = await c.future;
      if (mounted) {
        setState(() => _thumbImage = img);
      } else {
        img.dispose();
      }
    } catch (_) {}
  }

  Future<void> _downloadAndPlay() async {
    try {
      final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
      if (mediaService == null || !mounted) return;
      final file = await mediaService.downloadMediaToCache(
        mediaId: MediaId(widget.video.remoteMediaId),
        roomId: RoomId(widget.video.roomId),
        messageId: MessageId(widget.video.messageId),
        tier: MediaCacheTier.original,
        contentType: widget.video.contentType,
        onProgress: (received, total) {
          if (!mounted || total <= 0) return;
          final next = (received / total).clamp(0.0, 1.0);
          if ((next - _downloadProgress).abs() >= 0.05) {
            setState(() => _downloadProgress = next);
          }
        },
      );
      _resolvedVideoFiles[widget.video.remoteMediaId] = file;
      if (!mounted) return;
      setState(() {
        _videoFile = file;
        _failed = false;
      });
      await _initInlinePlayer(file);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _initInlinePlayer(File file) async {
    try {
      final ctrl = VideoPlayerController.file(
        file,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await ctrl.initialize();
      await ctrl.setVolume(0);
      await ctrl.setLooping(true);
      await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _controller = ctrl);
    } catch (_) {
      // Fallback to tap-to-play card if inline decoder unavailable (e.g. headless tests).
    }
  }

  @override
  void dispose() {
    unawaited(_controller?.dispose());
    _thumbImage?.dispose();
    super.dispose();
  }

  void _openFullscreen() {
    final file = _videoFile;
    if (file == null) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _FullscreenVideoPage(file: file),
        ),
      ),
    );
  }

  String _formatDuration(int? ms) {
    if (ms == null || ms <= 0) return '视频';
    final secs = (ms / 1000).round();
    final m = secs ~/ 60;
    final s = secs % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availW = constraints.maxWidth.isFinite
            ? max(1.0, constraints.maxWidth)
            : 220.0;
        final width = min(220.0, availW);
        final naturalH = width / max(0.01, widget.video.aspectRatio);
        final height = naturalH.clamp(80.0, 320.0);
        final ctrl = _controller;

        return GestureDetector(
          onTap: _openFullscreen,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_thumbImage != null)
                    RawImage(image: _thumbImage, fit: BoxFit.cover)
                  else
                    const ColoredBox(color: Color(0xFF1C2623)),
                  if (ctrl != null && ctrl.value.isInitialized)
                    FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: ctrl.value.size.width > 0
                            ? ctrl.value.size.width
                            : width,
                        height: ctrl.value.size.height > 0
                            ? ctrl.value.size.height
                            : height,
                        child: VideoPlayer(ctrl),
                      ),
                    ),
                  if (_failed)
                    Center(
                      child: IconButton(
                        onPressed: () {
                          setState(() => _failed = false);
                          unawaited(_downloadAndPlay());
                        },
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                        ),
                      ),
                    )
                  else if (ctrl == null)
                    Center(
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: Colors.black45,
                          shape: BoxShape.circle,
                        ),
                        child: _videoFile == null
                            ? Padding(
                                padding: const EdgeInsets.all(10),
                                child: CircularProgressIndicator(
                                  value: _downloadProgress > 0
                                      ? _downloadProgress
                                      : null,
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                      ),
                    ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.volume_off_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _formatDuration(widget.video.durationMs),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FullscreenVideoPage extends StatefulWidget {
  const _FullscreenVideoPage({required this.file});
  final File file;

  @override
  State<_FullscreenVideoPage> createState() => _FullscreenVideoPageState();
}

class _FullscreenVideoPageState extends State<_FullscreenVideoPage> {
  late final VideoPlayerController _controller = VideoPlayerController.file(
    widget.file,
  );
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    await _controller.initialize();
    await _controller.setLooping(true);
    await _controller.play();
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('视频播放'),
      ),
      body: Center(
        child: _ready
            ? GestureDetector(
                onTap: () {
                  setState(() {
                    if (_controller.value.isPlaying) {
                      unawaited(_controller.pause());
                    } else {
                      unawaited(_controller.play());
                    }
                  });
                },
                child: AspectRatio(
                  aspectRatio: _controller.value.aspectRatio > 0
                      ? _controller.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(_controller),
                ),
              )
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}

/// File attachment bubble with tap-to-download and formatted size.
class FileMessageBubble extends ConsumerStatefulWidget {
  const FileMessageBubble({
    super.key,
    required this.file,
    required this.mine,
  });

  final FileMessageData file;
  final bool mine;

  @override
  ConsumerState<FileMessageBubble> createState() => _FileMessageBubbleState();
}

class _FileMessageBubbleState extends ConsumerState<FileMessageBubble> {
  bool _downloading = false;
  File? _downloaded;

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '文件';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
      if (mediaService == null) return;
      final local = await mediaService.downloadMediaToCache(
        mediaId: MediaId(widget.file.remoteMediaId),
        roomId: RoomId(widget.file.roomId),
        messageId: MessageId(widget.file.messageId),
        tier: MediaCacheTier.original,
        contentType: widget.file.contentType,
      );
      if (!mounted) return;
      setState(() => _downloaded = local);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已下载至本地缓存：${widget.file.displayName}')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('下载失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _download,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 236),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE5ECE8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _kGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: _downloading
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _kGreen,
                      ),
                    )
                  : Icon(
                      _downloaded != null
                          ? Icons.file_download_done_rounded
                          : Icons.insert_drive_file_rounded,
                      color: _kGreen,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.file.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _downloaded != null
                        ? '${_formatBytes(widget.file.byteCount)} · 已缓存'
                        : _formatBytes(widget.file.byteCount),
                    style: const TextStyle(fontSize: 11, color: _kMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
