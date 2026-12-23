part of '../workspace.dart';

class ChatPane extends ConsumerWidget {
  const ChatPane({super.key, this.mobile = false, this.onBack});
  final bool mobile;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(selectedConversationProvider);
    return id == null
        ? const Center(
            child: Text('选择一个会话，开始交流', style: TextStyle(color: muted)),
          )
        : _ConversationChatPane(
            key: ValueKey(id),
            id: id,
            mobile: mobile,
            onBack: onBack,
          );
  }
}

class _ComposerActionButton extends StatelessWidget {
  const _ComposerActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.outlined = false,
    this.turns = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool outlined;
  final double turns;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final diameter = outlined ? 28.0 : 32.0;
    final faceColor = enabled ? green : const Color(0xFFE9EEEB);
    final symbolColor = outlined
        ? green
        : enabled
        ? Colors.white
        : const Color(0xFFA0AEA7);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      icon: Container(
        width: diameter,
        height: diameter,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: outlined ? null : faceColor,
          border: outlined ? Border.all(color: faceColor, width: 1.5) : null,
        ),
        child: AnimatedRotation(
          turns: turns,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: Icon(icon, size: outlined ? 20 : 22, color: symbolColor),
        ),
      ),
    );
  }
}

class _ConversationChatPane extends ConsumerStatefulWidget {
  const _ConversationChatPane({
    super.key,
    required this.id,
    required this.mobile,
    this.onBack,
  });
  final int id;
  final bool mobile;
  final VoidCallback? onBack;
  @override
  ConsumerState<_ConversationChatPane> createState() => _ChatPaneState();
}

enum _ComposerBottomTray { attachments, emoji }

/// 跨会话记住实测系统键盘（扣除底部安全区后）的高度，确保直接展开表情与聚焦后切表情高度与底部完全一致。
double _rememberedKeyboardHeight = defaultTargetPlatform == TargetPlatform.iOS
    ? 295.0
    : 280.0;

class _ChatPaneState extends ConsumerState<_ConversationChatPane>
    with SingleTickerProviderStateMixin {
  final input = TextEditingController();
  final _messagesKey = GlobalKey<_MessageListState>();
  late final ScrollController scroll;
  final inputFocus = FocusNode();
  _ComposerBottomTray? _activeTray;
  _ComposerBottomTray? _keptTray;
  Timer? _focusGraceTimer;
  late final AnimationController _trayController;
  double _trayAnimBegin = 0.0;
  double _trayAnimEnd = 0.0;
  Curve _trayAnimCurve = Curves.easeOutCubic;
  double _lastKeyboardHeight = _rememberedKeyboardHeight;
  double _lastKeyboardInset = 0.0;
  double _lastBaseBottom = 0.0;
  double _lastAttachmentsHeight = 105.0;
  final List<StagedMediaItem> _stagedMedia = <StagedMediaItem>[];
  bool _originalPhotos = false;
  bool _sendingStaged = false;
  int _stagedSequence = 0;
  int _activePrepTasks = 0;
  final List<String> _pendingPrepIds = <String>[];
  int get id => widget.id;

  bool get _attachmentsOpen => _activeTray == _ComposerBottomTray.attachments;
  bool get _emojiOpen => _activeTray == _ComposerBottomTray.emoji;
  _ComposerBottomTray? get _displayedTray => _activeTray ?? _keptTray;

  double get _currentTrayHeight {
    final t = _trayAnimCurve.transform(_trayController.value);
    return _trayAnimBegin + (_trayAnimEnd - _trayAnimBegin) * t;
  }

  double get _emojiTrayHeight => _lastKeyboardHeight.clamp(240.0, 380.0);

  double _heightForTray(_ComposerBottomTray? tray) => switch (tray) {
    _ComposerBottomTray.attachments => _lastAttachmentsHeight,
    _ComposerBottomTray.emoji => _emojiTrayHeight,
    null => 0.0,
  };

  void _snapTrayHeight(double height) {
    _trayController.stop();
    _trayAnimBegin = height;
    _trayAnimEnd = height;
    _trayAnimCurve = Curves.linear;
    _trayController.value = 1.0;
  }

  void _animateTrayTo(
    double target, {
    Curve curve = Curves.easeOutCubic,
    Duration duration = const Duration(milliseconds: 260),
  }) {
    final current = _currentTrayHeight;
    if ((current - target).abs() < 0.5) {
      _snapTrayHeight(target);
      if (target <= 0.5 && _activeTray == null && _keptTray != null) {
        _keptTray = null;
      }
      return;
    }
    _trayAnimBegin = current;
    _trayAnimEnd = target;
    _trayAnimCurve = curve;
    _trayController
      ..duration = duration
      ..forward(from: 0.0);
  }

  void _handleTrayAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _activeTray == null &&
        _keptTray != null &&
        mounted) {
      setState(() => _keptTray = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _trayController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1.0,
    )..addStatusListener(_handleTrayAnimationStatus);
    scroll = ScrollController(
      initialScrollOffset: 0.0,
      keepScrollOffset: false,
    );
    inputFocus.addListener(_handleInputFocus);
    input.text = ref.read(draftProvider(id));
    ref.listenManual(draftProvider(id), (_, text) {
      if (input.text != text) input.text = text;
    });
    ref.listenManual(pendingChatNavigationProvider, (_, target) {
      if (target == null || target.slotId != id || !mounted) return;
      if (target.targetServerMessageId != null || target.targetSequence != null) {
        unawaited(
          _messagesKey.currentState?.locateMessage(
            serverMessageId: target.targetServerMessageId,
            sequence: target.targetSequence,
          ),
        );
        ref
            .read(pendingChatNavigationProvider.notifier)
            .clearIfMatches(target.requestId);
      }
    });
    Future.microtask(() {
      if (!mounted) return;
      final pending = ref.read(pendingChatNavigationProvider);
      if (pending != null &&
          pending.slotId == id &&
          (pending.targetServerMessageId != null ||
              pending.targetSequence != null)) {
        unawaited(
          _messagesKey.currentState?.locateMessage(
            serverMessageId: pending.targetServerMessageId,
            sequence: pending.targetSequence,
          ),
        );
        ref
            .read(pendingChatNavigationProvider.notifier)
            .clearIfMatches(pending.requestId);
      } else {
        if (pending != null && pending.slotId == id) {
          ref
              .read(pendingChatNavigationProvider.notifier)
              .clearIfMatches(pending.requestId);
        }
        _messagesKey.currentState?.showLatest();
      }
      final runtime = ref.read(liveRuntimeProvider.notifier);
      _liveRuntime = runtime;
      unawaited(runtime.markRoomRead(id));
      unawaited(runtime.subscribeRoomActivity(id));
    });
    input.addListener(_handleTypingInput);
  }

  Timer? _typingIdleTimer;
  int _lastTypingSentAtMs = 0;
  bool _isReportingTyping = false;
  LiveRuntimeNotifier? _liveRuntime;

  void _handleTypingInput() {
    if (!mounted) return;
    final hasText = input.text.trim().isNotEmpty;
    if (!hasText) {
      _stopTypingReport();
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!_isReportingTyping || (nowMs - _lastTypingSentAtMs) >= 3000) {
      _isReportingTyping = true;
      _lastTypingSentAtMs = nowMs;
      unawaited(_liveRuntime?.reportTyping(id, true));
    }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 4), _stopTypingReport);
  }

  void _stopTypingReport() {
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    if (!_isReportingTyping) return;
    _isReportingTyping = false;
    _lastTypingSentAtMs = 0;
    unawaited(_liveRuntime?.reportTyping(id, false));
  }

  void _openHistory() {
    unawaited(_messagesKey.currentState?.openHistory());
  }

  final Set<UserId> _pendingMentionUserIds = <UserId>{};

  static const int _maxStagedAttachments = 9;
  static const int _maxConcurrentPhotoPreps = 3;

  bool get _hasPreparingStaged =>
      _stagedMedia.any((item) => item.isPreparing);

  bool get _canSendStaged =>
      !_sendingStaged && !_hasPreparingStaged;

  void _scrollToLatest() {
    if (!scroll.hasClients) return;
    final minExtent = scroll.position.minScrollExtent;
    scroll.jumpTo(minExtent.isFinite ? minExtent : 0);
  }

  void _disposeStagedTempFiles(Iterable<StagedMediaItem> items) {
    for (final item in items) {
      unawaited(item.disposeTempFiles());
    }
  }

  void _removeStagedMedia(String itemId) {
    if (_sendingStaged) return;
    final index = _stagedMedia.indexWhere((item) => item.id == itemId);
    if (index < 0) return;
    final removed = _stagedMedia[index];
    _pendingPrepIds.remove(itemId);
    setState(() {
      _stagedMedia.removeAt(index);
      if (!_stagedMedia.any((item) => item.kind == StagedMediaKind.photo)) {
        _originalPhotos = false;
      }
    });
    unawaited(removed.disposeTempFiles());
  }

  void _toggleOriginalPhotos() {
    if (_sendingStaged || _hasPreparingStaged) return;
    setState(() => _originalPhotos = !_originalPhotos);
  }

  void _previewStagedPhoto(StagedMediaItem item) {
    unawaited(
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => StagedPhotoPreviewDialog(
            item: item,
            originalPhotos: _originalPhotos,
          ),
        ),
      ),
    );
  }

  void _enqueuePhotoFiles(List<File> files) {
    if (files.isEmpty || !mounted) return;
    final remaining = _maxStagedAttachments - _stagedMedia.length;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('最多同时暂存 9 个待发送附件')),
      );
      return;
    }
    final accepted = files.take(remaining).toList();
    final newItems = <StagedMediaItem>[];
    for (final file in accepted) {
      final itemId = 'staged_${++_stagedSequence}_${DateTime.now().microsecondsSinceEpoch}';
      final fileName = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : 'photo.jpg';
      newItems.add(
        StagedMediaItem(
          id: itemId,
          kind: StagedMediaKind.photo,
          displayName: fileName,
          rawFile: file,
          rawByteCount: 0,
          isGif: fileName.toLowerCase().endsWith('.gif'),
          isPreparing: true,
        ),
      );
      _pendingPrepIds.add(itemId);
    }
    setState(() => _stagedMedia.addAll(newItems));
    _pumpPhotoPrepQueue();
    if (files.length > remaining) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已超出 9 项上限，仅加入前几项')),
      );
    }
  }

  void _pumpPhotoPrepQueue() {
    while (_activePrepTasks < _maxConcurrentPhotoPreps &&
        _pendingPrepIds.isNotEmpty) {
      final nextId = _pendingPrepIds.removeAt(0);
      final idx = _stagedMedia.indexWhere((item) => item.id == nextId);
      if (idx < 0) continue;
      final item = _stagedMedia[idx];
      _activePrepTasks++;
      unawaited(_prepareSinglePhoto(item));
    }
  }

  Future<void> _prepareSinglePhoto(StagedMediaItem item) async {
    try {
      final prepared = await prepareStagedPhotoForComposer(item.rawFile);
      if (!mounted) {
        await prepared.disposeTempFiles();
        return;
      }
      final idx = _stagedMedia.indexWhere((e) => e.id == item.id);
      if (idx < 0) {
        await prepared.disposeTempFiles();
        return;
      }
      setState(() {
        _stagedMedia[idx] = _stagedMedia[idx].copyWith(
          standardFile: prepared.standardFile,
          ownsStandardFile: prepared.ownsStandardFile,
          rawByteCount: prepared.rawByteCount,
          standardByteCount: prepared.standardByteCount,
          width: prepared.width,
          height: prepared.height,
          isGif: prepared.isGif,
          thumbnailBytes: prepared.thumbnailBytes,
          isPreparing: false,
        );
      });
    } catch (_) {
      if (!mounted) return;
      final idx = _stagedMedia.indexWhere((e) => e.id == item.id);
      if (idx >= 0) {
        var fallbackLen = 0;
        try {
          fallbackLen = await item.rawFile.length();
        } catch (_) {}
        if (!mounted) return;
        final curIdx = _stagedMedia.indexWhere((e) => e.id == item.id);
        if (curIdx >= 0) {
          setState(() {
            _stagedMedia[curIdx] = _stagedMedia[curIdx].copyWith(
              rawByteCount: fallbackLen,
              standardByteCount: fallbackLen,
              isPreparing: false,
            );
          });
        }
      }
    } finally {
      _activePrepTasks = max(0, _activePrepTasks - 1);
      if (mounted) _pumpPhotoPrepQueue();
    }
  }

  Future<void> _stageVideoFile(File file) async {
    if (!mounted) return;
    if (_stagedMedia.length >= _maxStagedAttachments) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('最多同时暂存 9 个待发送附件')),
      );
      return;
    }
    var length = 0;
    try {
      length = await file.length();
    } catch (_) {}
    if (!mounted) return;
    final fileName = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'video.mp4';
    setState(() {
      _stagedMedia.add(
        StagedMediaItem(
          id: 'staged_${++_stagedSequence}_${DateTime.now().microsecondsSinceEpoch}',
          kind: StagedMediaKind.video,
          displayName: fileName,
          rawFile: file,
          rawByteCount: length,
        ),
      );
    });
  }

  Future<void> _stageDocumentFile(File file, String fileName) async {
    if (!mounted) return;
    if (_stagedMedia.length >= _maxStagedAttachments) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('最多同时暂存 9 个待发送附件')),
      );
      return;
    }
    var length = 0;
    try {
      length = await file.length();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _stagedMedia.add(
        StagedMediaItem(
          id: 'staged_${++_stagedSequence}_${DateTime.now().microsecondsSinceEpoch}',
          kind: StagedMediaKind.file,
          displayName: fileName,
          rawFile: file,
          rawByteCount: length,
        ),
      );
    });
  }

  void _send() {
    if (ref.read(contactDeletedProvider(id))) return;
    final text = input.text;
    final hasText = text.trim().isNotEmpty;
    final hasStaged = _stagedMedia.isNotEmpty;
    if (!hasText && !hasStaged) return;
    if (hasStaged) {
      if (!_canSendStaged) return;
      unawaited(_sendStagedAndText(text: hasText ? text : null));
      return;
    }
    final mentions = _pendingMentionUserIds.toList();
    _pendingMentionUserIds.clear();
    if (mentions.isNotEmpty) {
      final reply = ref.read(replyDraftProvider(id));
      ref.read(replyDraftProvider(id).notifier).clear();
      unawaited(
        ref
            .read(liveRuntimeProvider.notifier)
            .sendText(
              id,
              text,
              replyToMessageId: reply?.id,
              mentionUserIds: mentions,
            ),
      );
    } else {
      ref.read(messageActionsProvider).send(text);
    }
    _stopTypingReport();
    input.clear();
    ref.read(draftProvider(id).notifier).save('');
    _scrollToLatest();
    if (_activeTray == null) {
      inputFocus.requestFocus();
    }
  }

  Future<void> _sendStagedAndText({String? text}) async {
    if (_sendingStaged || !mounted) return;
    final itemsToSend = List<StagedMediaItem>.from(_stagedMedia);
    final sendOriginal = _originalPhotos;
    final reply = ref.read(replyDraftProvider(id));
    ref.read(replyDraftProvider(id).notifier).clear();
    final mentions = _pendingMentionUserIds.toList();
    _pendingMentionUserIds.clear();
    if (text != null) {
      input.clear();
      ref.read(draftProvider(id).notifier).save('');
      _stopTypingReport();
    }
    setState(() {
      _sendingStaged = true;
      for (var i = 0; i < _stagedMedia.length; i++) {
        _stagedMedia[i] = _stagedMedia[i].copyWith(isSending: true);
      }
    });
    final runtime = ref.read(liveRuntimeProvider.notifier);
    var firstReplyId = reply?.id;
    var remainingText = text?.trim();
    if (remainingText != null && remainingText.isEmpty) {
      remainingText = null;
    }
    try {
      final stagedPhotos = itemsToSend
          .where((item) => item.kind == StagedMediaKind.photo)
          .toList(growable: false);
      final stagedNonPhotos = itemsToSend
          .where((item) => item.kind != StagedMediaKind.photo)
          .toList(growable: false);

      // Pack all staged photos (plus optional text caption when there are no
      // other attachment kinds) into ONE single multi-image message aligned with iOS.
      if (stagedPhotos.isNotEmpty && mounted) {
        final photoCaption =
            stagedNonPhotos.isEmpty ? (remainingText ?? '') : '';
        await runtime.sendImageFiles(
          slotId: id,
          items: [
            for (final item in stagedPhotos)
              (
                file: item.effectiveFile(sendOriginal),
                width: item.width,
                height: item.height,
              ),
          ],
          text: photoCaption,
          replyToMessageId: firstReplyId,
          mentionUserIds: stagedNonPhotos.isEmpty ? mentions : const <UserId>[],
        );
        firstReplyId = null;
        if (stagedNonPhotos.isEmpty) {
          remainingText = null;
        }
      }

      for (final item in stagedNonPhotos) {
        if (!mounted) break;
        switch (item.kind) {
          case StagedMediaKind.photo:
            break;
          case StagedMediaKind.video:
            await runtime.sendVideoFile(
              slotId: id,
              filePath: item.rawFile.path,
              replyToMessageId: firstReplyId,
            );
          case StagedMediaKind.file:
            await runtime.sendDocumentFile(
              slotId: id,
              filePath: item.rawFile.path,
              fileName: item.displayName,
              replyToMessageId: firstReplyId,
            );
        }
        firstReplyId = null;
      }
      if (remainingText != null && mounted) {
        if (mentions.isNotEmpty) {
          await runtime.sendText(
            id,
            remainingText,
            replyToMessageId: firstReplyId,
            mentionUserIds: mentions,
          );
        } else {
          ref.read(messageActionsProvider).send(remainingText);
        }
      }
    } finally {
      _disposeStagedTempFiles(itemsToSend);
      if (mounted) {
        setState(() {
          _stagedMedia.clear();
          _originalPhotos = false;
          _sendingStaged = false;
        });
        _scrollToLatest();
      }
    }
  }

  void _cancelFocusGraceTimer() {
    _focusGraceTimer?.cancel();
    _focusGraceTimer = null;
  }

  void _closePanels() {
    _cancelFocusGraceTimer();
    if (_activeTray != null) {
      setState(() {
        _keptTray = _activeTray;
        _activeTray = null;
        _animateTrayTo(0.0, curve: Curves.easeOutCubic);
      });
    } else if (_keptTray != null) {
      setState(() {
        _animateTrayTo(0.0, curve: Curves.easeOutCubic);
      });
    }
  }

  void _handleInputFocus() {
    if (!inputFocus.hasFocus) return;
    if (_activeTray != null) {
      _cancelFocusGraceTimer();
      final keyboardUp = _lastKeyboardInset > _lastBaseBottom + 1;
      setState(() {
        if (keyboardUp) {
          _activeTray = null;
          _keptTray = null;
          _snapTrayHeight(0.0);
        } else {
          // 键盘正在升起：保持当前底槽高度不收缩，待系统键盘升起越过底槽后再静默卸载（零下沉、零回弹）；
          // 若 160ms 内未弹出软键盘（外接键盘或测试环境），再平滑收起底槽。
          _keptTray = _activeTray;
          _activeTray = null;
          _snapTrayHeight(_currentTrayHeight);
        }
      });
      if (!keyboardUp) {
        _focusGraceTimer = Timer(const Duration(milliseconds: 320), () {
          if (!mounted) return;
          if (_activeTray == null &&
              _keptTray != null &&
              _lastKeyboardInset <= _lastBaseBottom + 1) {
            setState(() {
              _animateTrayTo(0.0, curve: Curves.easeOutCubic);
            });
          }
        });
      }
    }
  }

  void _toggleTray(_ComposerBottomTray tray) {
    _cancelFocusGraceTimer();
    final nextTray = _activeTray == tray ? null : tray;
    final keyboardUp = _lastKeyboardInset > _lastBaseBottom + 1;
    if (nextTray != null && keyboardUp) {
      // 键盘当前已展开：直接从当前键盘高度以 250ms 系统键盘曲线平滑落向目标面板高度。
      // 这样即便在实时模式下 `+` 面板为 200px（仅比键盘矮 ~100px）、键盘第一帧即跌破目标高度，
      // 也能保证界面逐帧丝滑过渡而非单帧跳变；而等高的表情面板则保持静止零位移。
      final currentAboveSafe = max(0.0, _lastKeyboardInset - _lastBaseBottom);
      final targetAboveSafe = _heightForTray(nextTray);
      setState(() {
        _activeTray = nextTray;
        _keptTray = null;
        if ((currentAboveSafe - targetAboveSafe).abs() > 1.0) {
          _trayAnimBegin = currentAboveSafe;
          _trayAnimEnd = targetAboveSafe;
          _trayAnimCurve = const Cubic(0.38, 0.70, 0.125, 1.0);
          _trayController
            ..duration = const Duration(milliseconds: 250)
            ..forward(from: 0.0);
        } else {
          _snapTrayHeight(targetAboveSafe);
        }
      });
      inputFocus.unfocus();
      return;
    }
    if (nextTray != null) {
      inputFocus.unfocus();
    }
    setState(() {
      if (nextTray == null) {
        _keptTray = _activeTray;
        _activeTray = null;
        _animateTrayTo(0.0, curve: Curves.easeOutCubic);
      } else {
        _activeTray = nextTray;
        _keptTray = null;
        _animateTrayTo(_heightForTray(nextTray), curve: Curves.easeOutCubic);
      }
    });
  }

  void _toggleAttachments() => _toggleTray(_ComposerBottomTray.attachments);

  void _toggleEmoji() {
    if (_activeTray == _ComposerBottomTray.emoji) {
      // 表情面板激活态时图标为键盘，点击直接无缝切回键盘（零塌缩回弹）。
      inputFocus.requestFocus();
      return;
    }
    _toggleTray(_ComposerBottomTray.emoji);
  }

  void _insertEmoji(String emoji) {
    final value = input.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final nextText = value.text.replaceRange(start, end, emoji);
    final cursor = start + emoji.length;
    input.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursor),
    );
    ref.read(draftProvider(id).notifier).save(nextText);
  }

  Future<void> _pickMention() async {
    _closePanels();
    final picked = await showGroupMentionPickerSheet(
      context,
      ref,
      slotId: id,
    );
    if (picked == null || !mounted) return;
    _pendingMentionUserIds.add(picked.userId);
    _insertEmoji('@${picked.displayName} ');
    inputFocus.requestFocus();
  }

  Future<void> _sendStickerBytes(Uint8List bytes) async {
    _closePanels();
    try {
      final dir = await getTemporaryDirectory();
      final tmp = File(
        '${dir.path}/sticker_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await tmp.writeAsBytes(bytes, flush: true);
      final reply = ref.read(replyDraftProvider(id));
      ref.read(replyDraftProvider(id).notifier).clear();
      unawaited(
        ref
            .read(liveRuntimeProvider.notifier)
            .sendImageFile(
              slotId: id,
              file: tmp,
              width: 320,
              height: 320,
              replyToMessageId: reply?.id,
            ),
      );
      if (scroll.hasClients) {
      final minExtent = scroll.position.minScrollExtent;
      scroll.jumpTo(minExtent.isFinite ? minExtent : 0);
    }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('发送贴纸失败：$e')));
      }
    }
  }

  Future<void> _pickAndSendFile() async {
    _closePanels();
    try {
      final picked = await openFile();
      if (picked == null || !mounted) return;
      await _stageDocumentFile(File(picked.path), picked.name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('选择文件失败：$e')));
      }
    }
  }

  Future<void> _pickAndSendVideo() async {
    _closePanels();
    try {
      final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      await _stageVideoFile(File(picked.path));
    } catch (_) {}
  }

  Future<void> _startCall(CallKind kind) async {
    _closePanels();
    final roomId = ref.read(liveRuntimeProvider.notifier).roomIdForSlot(id);
    if (roomId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('当前会话尚未完成云端同步，暂时无法发起通话')),
        );
      }
      return;
    }
    final displayName = ref.read(contactDisplayNameProvider(id));
    final peerRaw = ref.read(liveRuntimeProvider.notifier).peerUserIdForSlot(id);
    final session = ref.read(imSessionControllerProvider).state.session;
    final peerUserId = peerRaw != null
        ? UserId(peerRaw)
        : (session?.identity.userId ?? UserId(roomId.rawValue));
    try {
      await ref
          .read(imCallStateMachineProvider)
          .startOutgoingCall(
            roomId: roomId,
            peerUserId: peerUserId,
            peerDisplayName: displayName,
            kind: kind,
          );
    } catch (_) {
      // ImCallStateMachine already surfaces an iOS-aligned top call toast for
      // permission denials, CALL_BUSY, CALL_PERMISSION_DENIED, and network errors.
    }
  }

  Future<void> _sendImage(ImageSource source) async {
    if (ref.read(contactDeletedProvider(id))) return;
    inputFocus.unfocus();
    _closePanels();
    try {
      final picker = ImagePicker();
      if (source == ImageSource.gallery) {
        final picked = await picker.pickMultiImage(
          limit: max(1, _maxStagedAttachments - _stagedMedia.length),
        );
        if (picked.isEmpty || !mounted) return;
        _enqueuePhotoFiles([for (final x in picked) File(x.path)]);
      } else {
        final picked = await picker.pickImage(source: ImageSource.camera);
        if (picked == null || !mounted) return;
        _enqueuePhotoFiles([File(picked.path)]);
      }
    } catch (error) {
      if (!mounted) return;
      final message = switch (error) {
        PlatformException(code: 'camera_access_denied') => '请在系统设置中允许应用使用相机。',
        PlatformException(code: 'camera_access_restricted') =>
          '此设备已限制相机使用，可从相册选择图片。',
        PlatformException(code: 'no_available_camera') => '未找到可用相机，可从相册选择图片。',
        _ => '选择图片失败，请重试。',
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  void dispose() {
    _cancelFocusGraceTimer();
    _trayController.removeStatusListener(_handleTrayAnimationStatus);
    _trayController.dispose();
    _disposeStagedTempFiles(_stagedMedia);
    input.removeListener(_handleTypingInput);
    _stopTypingReport();
    final runtime = _liveRuntime;
    if (runtime != null) {
      unawaited(runtime.unsubscribeRoomActivity(id));
    }
    input.dispose();
    scroll.dispose();
    inputFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Consumer(
    builder: (_, ref, _) {
      final conversation = ref.read(engineProvider).conversation(id);
      final displayName = ref.watch(contactDisplayNameProvider(id));
      final deleted = ref.watch(contactDeletedProvider(id));
      final showAttachments = _attachmentsOpen && !deleted;
      final showEmoji = _emojiOpen && !deleted;
      final anyPanelOpen = showAttachments || showEmoji;
      final mediaQuery = MediaQuery.of(context);
      // 必须读取 viewPadding.bottom（恒定为物理底部安全区，如 iPhone 34px），
      // 不可用会在键盘弹起时塌缩为 0 的 padding.bottom，否则每次切换都会跳动 34px！
      final baseBottom = widget.mobile
          ? max(mediaQuery.viewPadding.bottom, mediaQuery.padding.bottom)
          : 0.0;
      final keyboardInset = widget.mobile ? mediaQuery.viewInsets.bottom : 0.0;
      final keyboardAboveSafe = max(0.0, keyboardInset - baseBottom);
      final prevKeyboardInset = _lastKeyboardInset;
      _lastBaseBottom = baseBottom;
      _lastKeyboardInset = keyboardInset;
      // 仅在输入框处于聚焦态且键盘处于展开/稳态时采样键盘高度，
      // 绝不在收起键盘的半途帧（如 210px）覆盖 _lastKeyboardHeight，避免聚焦切表情时面板被截短导致底部出现空白！
      if (inputFocus.hasFocus &&
          keyboardInset >= prevKeyboardInset - 0.5 &&
          keyboardAboveSafe >= 200 &&
          (keyboardAboveSafe - _lastKeyboardHeight).abs() > 2) {
        _lastKeyboardHeight = keyboardAboveSafe;
        _rememberedKeyboardHeight = keyboardAboveSafe;
      }
      final supportsCamera = ref.watch(photoLibraryProvider).supportsCamera;
      final hasCallTile = !conversation.isGroup;
      final hasMentionTile = conversation.isGroup;
      final attachmentsHeight = _AttachmentPanel.fixedHeight(
        supportsCamera: supportsCamera,
        hasVideo: true,
        hasFile: true,
        hasMention: hasMentionTile,
        hasCall: hasCallTile,
      );
      _lastAttachmentsHeight = attachmentsHeight;

      // Flutter iOS 在 unfocus() 收起键盘时，部分场景会把 viewInsets.bottom 在单帧内从 ~329 直接归零，
      // 导致底槽瞬移跳变。检测到单帧骤降（> 140px 直落到底部）时，用与系统键盘一致的 250ms 曲线平滑过渡到目标高度。
      if (widget.mobile &&
          !deleted &&
          !_trayController.isAnimating &&
          prevKeyboardInset - keyboardInset > 140 &&
          keyboardInset <= baseBottom + 1) {
        final fromAboveSafe = max(0.0, prevKeyboardInset - baseBottom);
        final targetAboveSafe = _heightForTray(_activeTray);
        if ((fromAboveSafe - targetAboveSafe).abs() > 1.0) {
          _trayAnimBegin = fromAboveSafe;
          _trayAnimEnd = targetAboveSafe;
          _trayAnimCurve = const Cubic(0.38, 0.70, 0.125, 1.0);
          _trayController
            ..duration = const Duration(milliseconds: 250)
            ..forward(from: 0.0);
        }
      }

      if (keyboardInset > baseBottom + 1 &&
          _activeTray == null &&
          _keptTray != null) {
        _cancelFocusGraceTimer();
        final keptTotal = _currentTrayHeight > 0.5
            ? _currentTrayHeight + baseBottom
            : baseBottom;
        if (keyboardInset >= keptTotal - 1.0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_activeTray == null &&
                _keptTray != null &&
                _lastKeyboardInset >= keptTotal - 1.0) {
              setState(() {
                _keptTray = null;
                _snapTrayHeight(0.0);
              });
            }
          });
        }
      }
      final emojiHeight = _emojiTrayHeight;
      final displayedTray = deleted ? null : _displayedTray;
      final displayedTrayContentHeight = switch (displayedTray) {
        _ComposerBottomTray.attachments => attachmentsHeight,
        _ComposerBottomTray.emoji => emojiHeight,
        null => 0.0,
      };
      final attachmentButton = _ComposerActionButton(
        key: const Key('chat-attachments'),
        tooltip: showAttachments ? '收起附件' : '添加附件',
        icon: Icons.add_rounded,
        outlined: true,
        turns: showAttachments ? 0.125 : 0,
        onPressed: _toggleAttachments,
      );
      final header = Row(
        children: [
          Tooltip(
            message: '查看资料',
            child: InkWell(
              key: const Key('chat-profile'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showContactProfile(context, id),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: ChatAvatar(
                  id: id,
                  name: displayName,
                  group: conversation.isGroup,
                  size: widget.mobile ? 32 : 38,
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: widget.mobile ? 17 : 14,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 5),
                Consumer(
                  builder: (context, ref, _) {
                    final typingUsers =
                        ref.watch(roomTypingProvider)[id] ?? const <String>{};
                    final isTyping = typingUsers.isNotEmpty;
                    final presence = ref.watch(roomPresenceProvider)[id];
                    final String? subtitle = isTyping
                        ? (conversation.isGroup
                              ? (typingUsers.length == 1
                                    ? '有人正在输入…'
                                    : '多位成员正在输入…')
                              : '对方正在输入…')
                        : (conversation.isGroup
                              ? '群聊'
                              : (presence == null
                                    ? null
                                    : (presence ? '在线' : '离线')));
                    if (subtitle == null) {
                      return const SizedBox.shrink();
                    }
                    return Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: widget.mobile ? 12 : 10,
                        color: isTyping ||
                                (presence == true && !conversation.isGroup)
                            ? green
                            : muted,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (!conversation.isGroup && !deleted) ...[
            IconButton(
              key: const Key('chat-header-audio-call'),
              tooltip: '语音通话',
              onPressed: () => unawaited(_startCall(CallKind.audio)),
              icon: Icon(
                Icons.call_outlined,
                size: 21,
                color: widget.mobile ? ink : green,
              ),
            ),
            IconButton(
              key: const Key('chat-header-video-call'),
              tooltip: '视频通话',
              onPressed: () => unawaited(_startCall(CallKind.video)),
              icon: Icon(
                Icons.videocam_outlined,
                size: 23,
                color: widget.mobile ? ink : green,
              ),
            ),
          ],
          if (conversation.isGroup)
            IconButton(
              key: const Key('group-members-btn'),
              tooltip: '群成员与邀请',
              onPressed: () {
                unawaited(
                  showGroupMembersSheet(
                    context,
                    ref,
                    slotId: id,
                    roomTitle: conversation.displayName,
                  ),
                );
              },
              icon: Icon(
                Icons.groups_outlined,
                size: 21,
                color: widget.mobile ? null : green,
              ),
            ),
          IconButton(
            key: const Key('chat-settings'),
            tooltip: '聊天设置',
            icon: Icon(
              Icons.more_horiz_rounded,
              color: widget.mobile ? null : muted,
            ),
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: RouteSettings(name: '/conversation/$id/settings'),
                    builder: (_) =>
                        ChatSettingsPage(id: id, onHistory: _openHistory),
                  ),
                ),
              );
            },
          ),
        ],
      );
      return Column(
        children: [
          widget.mobile
              ? SizedBox(
                  height: kToolbarHeight,
                  child: AppBar(
                    primary: false,
                    centerTitle: false,
                    titleSpacing: 0,
                    leading: BackButton(
                      key: const Key('back'),
                      onPressed:
                          widget.onBack ??
                          () => ref
                              .read(selectedConversationProvider.notifier)
                              .select(null),
                    ),
                    title: header,
                  ),
                )
              : Container(
                  color: Theme.of(context).appBarTheme.backgroundColor,
                  padding: const EdgeInsets.fromLTRB(22, 18, 14, 18),
                  child: header,
                ),
          if (conversation.isGroup)
            Consumer(
              builder: (_, ref, _) {
                final announcement = ref.watch(roomAnnouncementProvider)[id];
                final pinnedMsgId = ref.watch(roomPinnedMessageProvider)[id];
                if ((announcement == null || announcement.isEmpty) &&
                    pinnedMsgId == null) {
                  return const SizedBox.shrink();
                }
                return Material(
                  color: const Color(0xFFF0F8F5),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: line)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (announcement != null && announcement.isNotEmpty)
                          Row(
                            children: [
                              const Icon(
                                Icons.campaign_rounded,
                                size: 15,
                                color: green,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '群公告：$announcement',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (pinnedMsgId != null)
                          Padding(
                            padding: EdgeInsets.only(
                              top: announcement != null && announcement.isNotEmpty
                                  ? 4
                                  : 0,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.push_pin_rounded,
                                  size: 14,
                                  color: green,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    '群内已置顶一条重要消息',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          Expanded(
            child: Consumer(
              builder: (_, ref, child) => GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: (anyPanelOpen || inputFocus.hasFocus)
                    ? () {
                        _closePanels();
                        if (inputFocus.hasFocus) inputFocus.unfocus();
                      }
                    : null,
                child: ColoredBox(
                  key: const Key('chat-background'),
                  color: ref.watch(chatBackgroundProvider(id)).color,
                  child: child!,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: _MessageList(
                      key: _messagesKey,
                      scroll: scroll,
                      conversation: conversation,
                      onDragStart: _closePanels,
                    ),
                  ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 65,
                    child: _NewerHistoryStatus(id: id),
                  ),
                  Consumer(
                    builder: (_, ref, _) {
                      final frozen = ref.watch(
                        chatSessionProvider(id).select((s) => s.frozen),
                      );
                      return frozen
                          ? Positioned(
                              right: 18,
                              bottom: 14,
                              child: FilledButton.tonalIcon(
                                onPressed: () =>
                                    _messagesKey.currentState?.showLatest(),
                                icon: const Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 15,
                                ),
                                key: const Key('latest-messages'),
                                label: Consumer(
                                  builder: (_, ref, _) {
                                    final count = ref.watch(
                                      chatSessionProvider(id)
                                          .select((s) => s.pending),
                                    );
                                    return Text(
                                      count == 0
                                          ? '回到最新消息'
                                          : '${number(count)} 条新消息 · 回到最新',
                                    );
                                  },
                                ),
                              ),
                            )
                          : const SizedBox.shrink();
                    },
                  ),
                ],
              ),
            ),
          ),
          if (deleted)
            _DeletedContactComposer(id: id)
          else ...[
            _ReplyDraftBanner(conversationId: id),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: _stagedMedia.isNotEmpty
                  ? StagedAttachmentStrip(
                      items: _stagedMedia,
                      originalPhotos: _originalPhotos,
                      isSending: _sendingStaged,
                      onToggleOriginal: _toggleOriginalPhotos,
                      onRemove: _removeStagedMedia,
                      onPreviewPhoto: _previewStagedPhoto,
                    )
                  : const SizedBox(width: double.infinity),
            ),
            if (widget.mobile)
              _MobileComposer(
                id: id,
                input: input,
                focus: inputFocus,
                onSend: _send,
                attachmentButton: attachmentButton,
                emojiOpen: showEmoji,
                onToggleEmoji: _toggleEmoji,
                hasStagedAttachments: _stagedMedia.isNotEmpty,
                canSendStaged: _canSendStaged,
              )
            else
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: line)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.edit_note_rounded,
                          color: muted,
                          size: 20,
                        ),
                        const SizedBox(width: 7),
                        const Text(
                          '写点什么，开启对话',
                          style: TextStyle(color: muted, fontSize: 10),
                        ),
                        const Spacer(),
                        if (!widget.mobile)
                          const Text(
                            'Enter 发送 · Shift + Enter 换行',
                            style: TextStyle(color: muted, fontSize: 9),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox.square(dimension: 48, child: attachmentButton),
                        const SizedBox(width: 10),
                        Expanded(
                          child: CallbackShortcuts(
                            bindings: {
                              const SingleActivator(LogicalKeyboardKey.enter):
                                  _send,
                            },
                            child: TextField(
                              key: const Key('composer'),
                              onChanged: (text) {
                                ref.read(draftProvider(id).notifier).save(text);
                              },
                              controller: input,
                              focusNode: inputFocus,
                              minLines: 1,
                              maxLines: 3,
                              maxLength: 2000,
                              textInputAction: TextInputAction.newline,
                              style: TextStyle(
                                fontSize:
                                    13 +
                                    ref.watch(
                                      appSettingsProvider.select(
                                        (s) => s.fontDelta,
                                      ),
                                    ),
                              ),
                              decoration: const InputDecoration(
                                hintText: '发送消息…',
                                counterText: '',
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox.square(
                          dimension: 48,
                          child: _ComposerActionButton(
                            tooltip: '发送消息',
                            icon: Icons.arrow_upward_rounded,
                            onPressed:
                                (_stagedMedia.isNotEmpty && !_canSendStaged)
                                ? null
                                : _send,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
          PopScope(
            canPop: !widget.mobile || !anyPanelOpen,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _closePanels();
            },
            child: AnimatedBuilder(
              animation: _trayController,
              builder: (_, _) {
                final animatedTray = deleted ? 0.0 : _currentTrayHeight;
                final trayTotal = animatedTray > 0.5
                    ? animatedTray + baseBottom
                    : baseBottom;
                final dockHeight = max(keyboardInset, trayTotal);
                return SizedBox(
                  key: const Key('chat-unified-bottom-dock'),
                  height: dockHeight,
                  width: double.infinity,
                  child: displayedTray == null
                      ? const ColoredBox(color: Colors.white)
                      : ClipRect(
                          child: ColoredBox(
                            color: Colors.white,
                            child: SingleChildScrollView(
                              physics: const NeverScrollableScrollPhysics(),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 140),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                layoutBuilder:
                                    (currentChild, previousChildren) => Stack(
                                      alignment: Alignment.topCenter,
                                      children: [
                                        ...previousChildren,
                                        ?currentChild,
                                      ],
                                    ),
                                child: displayedTray ==
                                        _ComposerBottomTray.attachments
                                    ? SizedBox(
                                        key: const ValueKey('tray-attachments'),
                                        height: attachmentsHeight,
                                        child: _AttachmentPanel(
                                          onPick: _sendImage,
                                          onPickVideo: _pickAndSendVideo,
                                          onPickFile: _pickAndSendFile,
                                          onMention: hasMentionTile
                                              ? _pickMention
                                              : null,
                                          onStartCall: hasCallTile
                                              ? _startCall
                                              : null,
                                        ),
                                      )
                                    : SizedBox(
                                        key: const ValueKey('tray-emoji'),
                                        height: max(
                                          dockHeight,
                                          displayedTrayContentHeight +
                                              baseBottom,
                                        ),
                                        child: _EmojiPickerPanel(
                                          height: max(
                                            dockHeight,
                                            displayedTrayContentHeight +
                                                baseBottom,
                                          ),
                                          bottomInset: baseBottom,
                                          onSelect: _insertEmoji,
                                          onSendStickerBytes: _sendStickerBytes,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
        ],
      );
    },
  );
}

class _ReplyDraftBanner extends ConsumerWidget {
  const _ReplyDraftBanner({required this.conversationId});
  final int conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(replyDraftProvider(conversationId));
    if (target == null) return const SizedBox.shrink();
    return Container(
      key: const Key('reply-draft-banner'),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF4F7F5),
        border: Border(top: BorderSide(color: line, width: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 28,
            decoration: BoxDecoration(
              color: green,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  target.isMine ? '回复 我' : '回复消息',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: green,
                  ),
                ),
                Text(
                  target.preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('reply-draft-cancel'),
            tooltip: '取消回复',
            onPressed: () =>
                ref.read(replyDraftProvider(conversationId).notifier).clear(),
            icon: const Icon(Icons.close_rounded, size: 18, color: muted),
          ),
        ],
      ),
    );
  }
}

