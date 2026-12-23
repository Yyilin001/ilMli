import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart' show MediaId, MessageId, RoomId;
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/models.dart';
import '../../state/protocol_bridge.dart';

const _kGreen = Color(0xFF147D64);
const _kInk = Color(0xFF1D352E);
const _kMuted = Color(0xFF6B7B75);

/// Global voice message playback & recording arbiter.
///
/// Mirrors iOS `VoiceMessagePlaybackController` audio arbitration:
/// incoming/active RTC calls immediately halt voice playback & recording.
final class VoiceMessageAudioArbiter {
  VoiceMessageAudioArbiter._();
  static final VoiceMessageAudioArbiter instance = VoiceMessageAudioArbiter._();

  AudioPlayer? _player;
  final ValueNotifier<String?> activeMediaId = ValueNotifier<String?>(null);
  VoidCallback? _onAbortRecording;

  void registerActiveRecorder(VoidCallback? onAbort) {
    _onAbortRecording = onAbort;
  }

  /// Halts all voice playback & recording when an RTC call rings or connects.
  Future<void> suspendForRtcCall() async {
    _onAbortRecording?.call();
    _onAbortRecording = null;
    await stopPlayback();
  }

  Future<void> stopPlayback() async {
    activeMediaId.value = null;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<void> togglePlay({
    required String mediaId,
    required Future<File> Function() resolveFile,
  }) async {
    if (activeMediaId.value == mediaId) {
      await stopPlayback();
      return;
    }
    await stopPlayback();
    final file = await resolveFile();
    final player = _player ??= AudioPlayer();
    activeMediaId.value = mediaId;
    try {
      await player.setFilePath(file.path);
      unawaited(
        player.playerStateStream
            .firstWhere((s) => s.processingState == ProcessingState.completed)
            .then((_) {
              if (activeMediaId.value == mediaId) {
                activeMediaId.value = null;
              }
            })
            .catchError((_) {}),
      );
      await player.play();
    } catch (_) {
      if (activeMediaId.value == mediaId) {
        activeMediaId.value = null;
      }
    }
  }
}

/// Interactive voice message bubble with waveform bars & duration label.
class VoiceMessageBubble extends ConsumerStatefulWidget {
  const VoiceMessageBubble({
    super.key,
    required this.voice,
    required this.mine,
  });

  final VoiceMessageData voice;
  final bool mine;

  @override
  ConsumerState<VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends ConsumerState<VoiceMessageBubble> {
  bool _loading = false;

  Future<void> _onTap() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await VoiceMessageAudioArbiter.instance.togglePlay(
        mediaId: widget.voice.remoteMediaId,
        resolveFile: () async {
          final mediaService = await ref.read(
            imMediaRemoteServiceProvider.future,
          );
          if (mediaService == null) {
            throw StateError('媒体服务不可用');
          }
          return mediaService.downloadMediaToCache(
            mediaId: MediaId(widget.voice.remoteMediaId),
            roomId: RoomId(widget.voice.roomId),
            messageId: MessageId(widget.voice.messageId),
            tier: MediaCacheTier.original,
            contentType: widget.voice.contentType,
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('语音播放失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secs = ((widget.voice.durationMs ?? 1000) / 1000).ceil().clamp(1, 300);
    final width = (110.0 + secs * 2.5).clamp(110.0, 210.0);
    return ValueListenableBuilder<String?>(
      valueListenable: VoiceMessageAudioArbiter.instance.activeMediaId,
      builder: (context, activeId, _) {
        final playing = activeId == widget.voice.remoteMediaId;
        final fg = widget.mine ? Colors.white : _kInk;
        final bg = widget.mine ? _kGreen : Colors.white;
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _onTap,
          child: Container(
            width: width,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
              border: widget.mine
                  ? null
                  : Border.all(color: const Color(0xFFE5ECE8)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loading)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  )
                else
                  Icon(
                    playing
                        ? Icons.stop_circle_outlined
                        : Icons.play_arrow_rounded,
                    size: 20,
                    color: fg,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final h in const [6.0, 12.0, 16.0, 10.0, 14.0, 8.0, 12.0])
                        Container(
                          width: 2.5,
                          height: playing ? h : (h * 0.72),
                          decoration: BoxDecoration(
                            color: fg.withValues(alpha: playing ? 1.0 : 0.65),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$secs"',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: widget.mine ? Colors.white : _kMuted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Modal bottom sheet for recording an AAC/M4A voice message (`record` plugin).
Future<({String path, int durationMs})?> showVoiceRecorderSheet(
  BuildContext context,
) {
  return showModalBottomSheet<({String path, int durationMs})>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => const _VoiceRecorderSheetBody(),
  );
}

class _VoiceRecorderSheetBody extends StatefulWidget {
  const _VoiceRecorderSheetBody();

  @override
  State<_VoiceRecorderSheetBody> createState() =>
      _VoiceRecorderSheetBodyState();
}

class _VoiceRecorderSheetBodyState extends State<_VoiceRecorderSheetBody> {
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _timer;
  int _elapsedMs = 0;
  bool _recording = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    await VoiceMessageAudioArbiter.instance.stopPlayback();
    try {
      final permitted = await _recorder.hasPermission();
      if (!permitted) {
        if (mounted) setState(() => _error = '请在系统设置中授予麦克风权限');
        return;
      }
      final tmp = await getTemporaryDirectory();
      final outPath =
          '${tmp.path}${Platform.pathSeparator}voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
        ),
        path: outPath,
      );
      VoiceMessageAudioArbiter.instance.registerActiveRecorder(() {
        unawaited(_cancel());
      });
      if (!mounted) return;
      setState(() => _recording = true);
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) setState(() => _elapsedMs += 200);
      });
    } catch (e) {
      if (mounted) setState(() => _error = '启动录音失败：$e');
    }
  }

  Future<void> _finish() async {
    _timer?.cancel();
    VoiceMessageAudioArbiter.instance.registerActiveRecorder(null);
    final path = await _recorder.stop();
    if (!mounted) return;
    if (path != null && _elapsedMs >= 400) {
      Navigator.of(context).pop((path: path, durationMs: _elapsedMs));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _cancel() async {
    _timer?.cancel();
    VoiceMessageAudioArbiter.instance.registerActiveRecorder(null);
    try {
      await _recorder.cancel();
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    VoiceMessageAudioArbiter.instance.registerActiveRecorder(null);
    unawaited(_recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secs = (_elapsedMs / 1000).toStringAsFixed(1);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error ?? (_recording ? '正在录音 · ${secs}s' : '准备录音...'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _error != null ? Colors.red : _kInk,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                OutlinedButton.icon(
                  onPressed: _cancel,
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('取消'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _recording ? _finish : null,
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('发送语音'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
