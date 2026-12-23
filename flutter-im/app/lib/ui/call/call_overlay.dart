import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart' show CallState;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../platform/livekit_call_controller.dart';
import '../../state/protocol_bridge.dart' show avatarFileCacheProvider;
import '../shared/user_avatar.dart' show UserAvatar;

/// Full-screen iOS-aligned dark graphite call stage + edge-snapping minimized PiP.
///
/// Matches iOS `CallOverlayHost.swift`:
/// - Starts full-screen immediately upon outgoing or incoming call (`_isFullscreen = true`).
/// - Ambient blurred peer avatar backdrop over graphite dark gradient; full-bleed remote
///   video + vignette overlays when video is active.
/// - Distinct incoming ringing dock (Decline + Accept), outgoing ringing dock, and active
///   call dock (Mute, Speaker, Camera toggle, Hangup), plus live `MM:SS` timer.
/// - Minimizes into a draggable edge-snapping PiP capsule on demand.
class CallFloatingOverlay extends ConsumerStatefulWidget {
  const CallFloatingOverlay({
    super.key,
    required this.call,
    required this.peerDisplayName,
    this.liveKitController,
    this.onAccept,
    required this.onToggleMute,
    required this.onToggleSpeaker,
    this.onToggleCamera,
    this.onSwitchCamera,
    this.onRequestUpgradeToVideo,
    this.onRespondVideoUpgrade,
    this.onDowngradeToAudio,
    required this.onHangup,
  });

  final ImActiveCallSnapshot call;
  final String peerDisplayName;
  final LiveKitCallMediaController? liveKitController;
  final VoidCallback? onAccept;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleSpeaker;
  final VoidCallback? onToggleCamera;
  final VoidCallback? onSwitchCamera;
  final VoidCallback? onRequestUpgradeToVideo;
  final ValueChanged<bool>? onRespondVideoUpgrade;
  final VoidCallback? onDowngradeToAudio;
  final VoidCallback onHangup;

  @override
  ConsumerState<CallFloatingOverlay> createState() =>
      _CallFloatingOverlayState();
}

class _CallFloatingOverlayState extends ConsumerState<CallFloatingOverlay>
    with SingleTickerProviderStateMixin {
  /// Always enter fullscreen immediately on a new call (matches iOS `isMinimized = false`).
  bool _isFullscreen = true;
  bool _isCollapsedToEdge = false;
  bool _dockedRight = true;
  double _topOffset = 88;
  double? _dragLeft;
  bool _chromeHidden = false;

  Timer? _durationTimer;
  DateTime? _activeSince;
  int _elapsedSeconds = 0;

  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..repeat();

  @override
  void initState() {
    super.initState();
    _syncActiveTimer();
  }

  @override
  void didUpdateWidget(covariant CallFloatingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.call.callId != widget.call.callId) {
      _isFullscreen = true;
      _isCollapsedToEdge = false;
      _chromeHidden = false;
      _activeSince = null;
      _elapsedSeconds = 0;
    }
    _syncActiveTimer();
  }

  void _syncActiveTimer() {
    if (widget.call.state == CallState.active) {
      _activeSince = widget.call.connectedAt ?? _activeSince ?? DateTime.now();
      _elapsedSeconds = DateTime.now()
          .difference(_activeSince!)
          .inSeconds
          .clamp(0, 86400 * 7);
      _durationTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _activeSince == null) return;
        setState(() {
          _elapsedSeconds = DateTime.now()
              .difference(_activeSince!)
              .inSeconds
              .clamp(0, 86400 * 7);
        });
      });
    } else {
      _durationTimer?.cancel();
      _durationTimer = null;
      _activeSince = null;
      _elapsedSeconds = 0;
    }
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  String get _formattedDuration {
    final hours = _elapsedSeconds ~/ 3600;
    final mins = ((_elapsedSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final secs = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mins:$secs';
    }
    return '$mins:$secs';
  }

  bool get _isIncomingRinging =>
      widget.call.state == CallState.ringing && !widget.call.isOutgoing;

  bool get _isOutgoingRinging =>
      widget.call.state == CallState.ringing && widget.call.isOutgoing;

  String get _statusSubtitle {
    if (_isOutgoingRinging) {
      return widget.call.kind.isVideo ? '等待对方接受视频邀请…' : '正在等待对方接听…';
    }
    if (_isIncomingRinging) {
      return widget.call.kind.isVideo ? '邀请你进行视频通话' : '邀请你进行语音通话';
    }
    if (widget.call.state == CallState.connecting) {
      return '正在连接…';
    }
    if (widget.call.state == CallState.active) {
      return _formattedDuration;
    }
    return '';
  }

  void _onPanUpdate(DragUpdateDetails details, Size bounds) {
    setState(() {
      final currentLeft =
          _dragLeft ?? (_dockedRight ? bounds.width - 136 : 12);
      _dragLeft = (currentLeft + details.delta.dx).clamp(
        8.0,
        bounds.width - 68.0,
      );
      _topOffset = (_topOffset + details.delta.dy).clamp(
        48.0,
        bounds.height - 160.0,
      );
    });
  }

  void _onPanEnd(Size bounds) {
    final left = _dragLeft ?? (_dockedRight ? bounds.width - 136 : 12);
    setState(() {
      _dockedRight = left + 64 >= bounds.width / 2;
      _dragLeft = null;
    });
  }

  void _onFloatingTap() {
    if (_isCollapsedToEdge) {
      setState(() => _isCollapsedToEdge = false);
      return;
    }
    setState(() => _isFullscreen = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_isFullscreen) {
      return _buildFullscreenCall(context);
    }
    return _buildMinimizedPip(context);
  }

  Widget _buildMinimizedPip(BuildContext context) {
    final statusText = widget.call.state == CallState.active
        ? _formattedDuration
        : (_isIncomingRinging
              ? '来电中…'
              : (_isOutgoingRinging ? '等待接听…' : '连接中…'));

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounds = constraints.biggest;
        final width = _isCollapsedToEdge ? 46.0 : 132.0;
        final targetLeft =
            _dragLeft ?? (_dockedRight ? bounds.width - width - 10 : 10.0);

        return Stack(
          children: [
            AnimatedPositioned(
              duration: _dragLeft == null
                  ? const Duration(milliseconds: 220)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              left: targetLeft,
              top: _topOffset,
              child: GestureDetector(
                key: const Key('call-floating-pip'),
                onTap: _onFloatingTap,
                onPanUpdate: (d) => _onPanUpdate(d, bounds),
                onPanEnd: (_) => _onPanEnd(bounds),
                child: Container(
                  width: width,
                  padding: EdgeInsets.symmetric(
                    horizontal: _isCollapsedToEdge ? 10 : 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF15191E),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.32),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: _isCollapsedToEdge
                      ? const Icon(
                          Icons.call_rounded,
                          key: Key('call-pip-collapsed-icon'),
                          color: Color(0xFF34C759),
                          size: 22,
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(
                                  widget.call.kind.isVideo
                                      ? Icons.videocam_rounded
                                      : Icons.call_rounded,
                                  color: const Color(0xFF34C759),
                                  size: 16,
                                ),
                                GestureDetector(
                                  key: const Key('call-pip-collapse-btn'),
                                  onTap: () => setState(
                                    () => _isCollapsedToEdge = true,
                                  ),
                                  child: const Icon(
                                    Icons.chevron_right_rounded,
                                    color: Colors.white70,
                                    size: 18,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.peerDisplayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              statusText,
                              style: const TextStyle(
                                color: Color(0xFF34C759),
                                fontSize: 11,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFullscreenCall(BuildContext context) {
    final lkCtrl = widget.liveKitController;
    final remoteTrack = lkCtrl?.remoteVideoTrack;
    final localTrack = lkCtrl?.localVideoTrack;
    final isVideoActive = widget.call.kind.isVideo && remoteTrack != null;
    final showChrome =
        !isVideoActive || widget.call.state != CallState.active || !_chromeHidden;
    final peerKey = widget.call.peerUserId.rawValue.toUpperCase();
    final avatarFile = ref.watch(avatarFileCacheProvider)[peerKey];

    return Material(
      key: const Key('call-fullscreen-view'),
      color: const Color(0xFF0A0A0A),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Background stage: remote video or blurred peer avatar over graphite gradient
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (isVideoActive && widget.call.state == CallState.active) {
                setState(() => _chromeHidden = !_chromeHidden);
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF212121),
                        Color(0xFF141414),
                        Color(0xFF0A0A0A),
                      ],
                    ),
                  ),
                ),
                if (isVideoActive)
                  lk.VideoTrackRenderer(remoteTrack)
                else if (avatarFile != null) ...[
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                    child: Transform.scale(
                      scale: 1.18,
                      child: Image.file(avatarFile, fit: BoxFit.cover),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x9E000000),
                          Color(0xB80F0F0F),
                          Color(0xDB000000),
                        ],
                      ),
                    ),
                  ),
                ] else
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0, -0.32),
                        radius: 0.9,
                        colors: [Color(0x18FFFFFF), Color(0x00000000)],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 2. Top/bottom dark vignettes when video fills the screen
          if (isVideoActive && showChrome)
            IgnorePointer(
              child: Column(
                children: [
                  Container(
                    height: 160,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x8A000000),
                          Color(0x2E000000),
                          Color(0x00000000),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    height: 220,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x00000000),
                          Color(0x3D000000),
                          Color(0xA8000000),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 3. Local camera PiP in video mode
          if (widget.call.kind.isVideo &&
              widget.call.isCameraEnabled &&
              localTrack != null)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 66,
              right: 16,
              width: 104,
              height: 148,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: lk.VideoTrackRenderer(localTrack),
              ),
            ),

          // 4. Foreground chrome: Top bar + Voice center stage + Bottom control dock
          SafeArea(
            child: Column(
              children: [
                if (showChrome)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: _buildTopBar(isVideoActive: isVideoActive),
                  ),
                const Spacer(),
                if (!isVideoActive) ...[
                  _buildVoiceCenterStage(),
                  const Spacer(),
                ],
                if (widget.call.pendingIncomingVideoUpgrade &&
                    widget.onRespondVideoUpgrade != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: _buildVideoUpgradePromptCard(),
                  ),
                if (showChrome)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    child: _isIncomingRinging
                        ? _buildIncomingDock()
                        : _buildActiveDock(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar({required bool isVideoActive}) {
    final canMinimize = widget.call.state == CallState.active ||
        widget.call.state == CallState.connecting;
    final canSwitchCamera = widget.call.kind.isVideo &&
        widget.call.isCameraEnabled &&
        widget.onSwitchCamera != null;

    return Row(
      children: [
        if (canMinimize)
          _CallGlassCircleButton(
            key: const Key('call-minimize-btn'),
            tooltip: '缩小通话窗口',
            icon: Icons.close_fullscreen_rounded,
            onTap: () => setState(() => _isFullscreen = false),
          )
        else
          const SizedBox(width: 42, height: 42),
        const Spacer(),
        if (isVideoActive)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF34C759),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  widget.peerDisplayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_statusSubtitle.isNotEmpty) ...[
                  const Text(' · ', style: TextStyle(color: Colors.white54)),
                  Text(
                    _statusSubtitle,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                if (widget.liveKitController?.videoQualityLabel
                    case final quality?) ...[
                  const SizedBox(width: 6),
                  Container(
                    key: const Key('call-video-quality-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      quality,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          Text(
            widget.call.kind.isVideo ? '视频通话' : '语音通话',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.58),
              fontSize: 13,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
          ),
        const Spacer(),
        if (canSwitchCamera)
          _CallGlassCircleButton(
            tooltip: '切换前后摄像头',
            icon: Icons.cameraswitch_rounded,
            onTap: widget.onSwitchCamera!,
          )
        else
          const SizedBox(width: 42, height: 42),
      ],
    );
  }

  Widget _buildVoiceCenterStage() {
    final isRingingOrConnecting = widget.call.state == CallState.ringing ||
        widget.call.state == CallState.connecting;
    const avatarSize = 114.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: avatarSize + 44,
            height: avatarSize + 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (isRingingOrConnecting)
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (_, _) {
                      final t = _pulseController.value;
                      return Container(
                        width: avatarSize + 42 * t,
                        height: avatarSize + 42 * t,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28 + 10 * t),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: (1 - t) * 0.28,
                            ),
                            width: 1.5,
                          ),
                        ),
                      );
                    },
                  ),
                Container(
                  width: avatarSize,
                  height: avatarSize,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.42),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: UserAvatar(
                    name: widget.peerDisplayName,
                    userId: widget.call.peerUserId.rawValue,
                    radius: avatarSize / 2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.peerDisplayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.call.state == CallState.active) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF34C759),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
              ],
              Text(
                _statusSubtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.76),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Incoming ringing dock matching iOS `incomingCallActions`: Decline (red) + Accept (green).
  Widget _buildIncomingDock() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _CallControlButton(
            key: const Key('call-reject-btn'),
            icon: Icons.call_end_rounded,
            label: '拒绝',
            size: 70,
            background: const Color(0xFFFF3B30),
            onTap: widget.onHangup,
          ),
          const SizedBox(width: 84),
          _CallControlButton(
            key: const Key('call-accept-btn'),
            icon: widget.call.kind.isVideo
                ? Icons.videocam_rounded
                : Icons.call_rounded,
            label: '接听',
            size: 70,
            background: const Color(0xFF34C759),
            onTap: widget.onAccept ?? () {},
          ),
        ],
      ),
    );
  }

  /// Outgoing / active call dock matching iOS `iosActiveCallDock`:
  /// top row of glass controls + centered 68px red hangup button below.
  Widget _buildActiveDock() {
    final isVideo = widget.call.kind.isVideo;
    final canUpgrade = !isVideo &&
        widget.call.state == CallState.active &&
        widget.onRequestUpgradeToVideo != null;
    final canDowngrade = isVideo && widget.onDowngradeToAudio != null;
    final buttonCount = isVideo
        ? (canDowngrade ? 4 : 3)
        : (canUpgrade ? 3 : 2);
    final buttonSize = buttonCount >= 4 ? 56.0 : 62.0;
    final spacing = buttonCount >= 4 ? 18.0 : (buttonCount == 3 ? 28.0 : 48.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _CallControlButton(
              icon: widget.call.isMuted
                  ? Icons.mic_off_rounded
                  : Icons.mic_rounded,
              label: widget.call.isMuted ? '已静音' : '静音',
              size: buttonSize,
              active: widget.call.isMuted,
              onTap: widget.onToggleMute,
            ),
            SizedBox(width: spacing),
            _CallControlButton(
              icon: widget.call.isSpeakerOn
                  ? Icons.volume_up_rounded
                  : Icons.hearing_rounded,
              label: widget.call.isSpeakerOn ? '扬声器' : '听筒',
              size: buttonSize,
              active: widget.call.isSpeakerOn,
              onTap: widget.onToggleSpeaker,
            ),
            if (isVideo && widget.onToggleCamera != null) ...[
              SizedBox(width: spacing),
              _CallControlButton(
                icon: widget.call.isCameraEnabled
                    ? Icons.videocam_rounded
                    : Icons.videocam_off_rounded,
                label: widget.call.isCameraEnabled ? '摄像头' : '已关闭',
                size: buttonSize,
                active: !widget.call.isCameraEnabled,
                onTap: widget.onToggleCamera!,
              ),
            ],
            if (canDowngrade) ...[
              SizedBox(width: spacing),
              _CallControlButton(
                icon: Icons.call_rounded,
                label: '切语音',
                size: buttonSize,
                onTap: widget.onDowngradeToAudio!,
              ),
            ] else if (canUpgrade) ...[
              SizedBox(width: spacing),
              _CallControlButton(
                icon: Icons.videocam_rounded,
                label: widget.call.awaitingVideoUpgradeResponse ? '等待中' : '切视频',
                size: buttonSize,
                active: widget.call.awaitingVideoUpgradeResponse,
                onTap: widget.onRequestUpgradeToVideo!,
              ),
            ],
          ],
        ),
        const SizedBox(height: 30),
        _CallControlButton(
          key: const Key('call-hangup-btn'),
          icon: Icons.call_end_rounded,
          label: _isOutgoingRinging ? '取消' : '挂断',
          size: 68,
          showLabel: false,
          background: const Color(0xFFFF3B30),
          onTap: widget.onHangup,
        ),
      ],
    );
  }

  Widget _buildVideoUpgradePromptCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '对方邀请开启视频',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  '接受后将同时打开你的摄像头',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.14),
              shape: const StadiumBorder(),
            ),
            onPressed: () => widget.onRespondVideoUpgrade?.call(false),
            child: const Text('拒绝'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF34C759),
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            onPressed: () => widget.onRespondVideoUpgrade?.call(true),
            child: const Text('开启'),
          ),
        ],
      ),
    );
  }
}

class _CallGlassCircleButton extends StatelessWidget {
  const _CallGlassCircleButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

class _CallControlButton extends StatelessWidget {
  const _CallControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 64,
    this.active = false,
    this.showLabel = true,
    this.background,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final bool active;
  final bool showLabel;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final bg = background ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.14));
    final fg = background != null
        ? Colors.white
        : (active ? const Color(0xFF101318) : Colors.white);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: bg,
          shape: CircleBorder(
            side: background == null && !active
                ? BorderSide(color: Colors.white.withValues(alpha: 0.18))
                : BorderSide.none,
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, color: fg, size: size * 0.42),
            ),
          ),
        ),
        if (showLabel) ...[
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}
