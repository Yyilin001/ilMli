part of '../workspace.dart';

/// Phone navigation keeps the conversation list mounted underneath the chat,
/// preserving its search and scroll position across back-button/edge gestures.
class _MobileWorkspace extends ConsumerStatefulWidget {
  const _MobileWorkspace();

  @override
  ConsumerState<_MobileWorkspace> createState() => _MobileWorkspaceState();
}

// A phone in landscape still uses one pane. Read the window before the
// Scaffold deducts the keyboard, so typing never changes the column count.
bool _usesChatSidebar(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return defaultTargetPlatform == TargetPlatform.iOS &&
      size.shortestSide >= 600;
}

class _MobileWorkspaceState extends ConsumerState<_MobileWorkspace> {
  bool _opening = false;
  final _visited = {WorkspaceSection.messages};

  @override
  void initState() {
    super.initState();
    // Initial navigation only; incoming messages never wait for this callback.
    Future.microtask(() {
      if (mounted) {
        ref.read(selectedConversationProvider.notifier).select(null);
      }
    });
    ref.listenManual(pendingChatNavigationProvider, (_, target) {
      if (target == null || !target.openRoute || !mounted) return;
      Future.microtask(() {
        if (!mounted) return;
        ref
            .read(workspaceSectionProvider.notifier)
            .select(WorkspaceSection.messages);
        if (_usesChatSidebar(context)) {
          ref.read(selectedConversationProvider.notifier).select(target.slotId);
          return;
        }
        // If this conversation is already open on the stack, keep it mounted;
        // _ChatPaneState's listener will locate the target message directly.
        if (_opening &&
            ref.read(selectedConversationProvider) == target.slotId) {
          return;
        }
        if (_opening) {
          Navigator.of(context).popUntil((r) => r.isFirst);
          _opening = false;
        }
        _open(target.slotId);
      });
    });
  }

  Widget _panes(
    BuildContext context, {
    required Widget list,
    required Widget chat,
  }) {
    final split = _usesChatSidebar(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final listWidth = (constraints.maxWidth * .34).clamp(222.0, 320.0);
        return Row(
          children: [
            if (split) ...[
              SizedBox(width: listWidth, child: list),
              const VerticalDivider(width: 1, color: line),
            ],
            Expanded(key: const ValueKey('conversation-detail'), child: chat),
          ],
        );
      },
    );
  }

  void _open(int id) {
    if (_opening) return;
    _opening = true;
    FocusManager.instance.primaryFocus?.unfocus();
    ref.read(selectedConversationProvider.notifier).select(id);
    final route = MaterialPageRoute<void>(
      settings: RouteSettings(name: '/conversation/$id'),
      builder: (routeContext) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: Colors.white,
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            bottom: false,
            child: _panes(
              routeContext,
              list: ConversationPane(
                mobile: true,
                onOpen: (target) {
                  Navigator.of(routeContext)
                      .popUntil((r) => r == ModalRoute.of(routeContext));
                  if (ref.read(selectedConversationProvider) != target) {
                    ref
                        .read(selectedConversationProvider.notifier)
                        .select(target);
                  }
                },
              ),
              chat: ChatPane(
                mobile: true,
                onBack: () => Navigator.of(routeContext).pop(),
              ),
            ),
          ),
        ),
      ),
    );
    unawaited(Navigator.of(context).push(route));
    // Keep the chat's selection until the interactive return transition ends.
    unawaited(
      route.completed.then((_) {
        _opening = false;
        if (mounted) {
          ref.read(selectedConversationProvider.notifier).select(null);
        }
      }),
    );
  }

  Widget _conversationHome(BuildContext context) {
    final list = ConversationPane(
      mobile: true,
      onOpen: _open,
    );
    if (!_usesChatSidebar(context)) return list;
    return _panes(
      context,
      list: list,
      chat: const Center(
        child: Text('选择一个会话，开始交流', style: TextStyle(color: muted)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final section = ref.watch(workspaceSectionProvider);
    _visited.add(section);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        bottomNavigationBar: NavigationBar(
          key: const Key('main-navigation'),
          height: 64,
          backgroundColor: Colors.white,
          indicatorColor: mint,
          selectedIndex: section.index,
          onDestinationSelected: (index) {
            FocusManager.instance.primaryFocus?.unfocus();
            ref
                .read(workspaceSectionProvider.notifier)
                .select(WorkspaceSection.values[index]);
          },
          destinations: [
            for (final tab in WorkspaceSection.values)
              NavigationDestination(
                key: Key('nav-${tab.name}'),
                icon: _NavigationIcon(tab: tab),
                label: tab == WorkspaceSection.me ? '我的' : tab.label,
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Consumer(
                builder: (_, ref, _) {
                  final live = ref.watch(liveRuntimeProvider);
                  if (live.error != null) {
                    return MaterialBanner(
                      content: Text('同步异常：${live.error}'),
                      actions: [
                        TextButton(
                          onPressed: ref
                              .read(liveRuntimeProvider.notifier)
                              .retrySync,
                          child: const Text('重试'),
                        ),
                      ],
                    );
                  }
                  if (live.isSyncing && live.roomCount == 0) {
                    return const LinearProgressIndicator(
                      minHeight: 2,
                      color: green,
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
              Expanded(
                child: IndexedStack(
                  index: section.index,
                  children: [
                    for (final tab in WorkspaceSection.values)
                      !_visited.contains(tab)
                          ? const SizedBox.shrink()
                          : TickerMode(
                              enabled: section == tab,
                              child: switch (tab) {
                                WorkspaceSection.messages => _conversationHome(
                                  context,
                                ),
                                WorkspaceSection.contacts => ContactsPane(
                                  onOpen: (id) => _showContactProfile(
                                    context,
                                    id,
                                    onMessage: _open,
                                  ),
                                ),
                                WorkspaceSection.me => const PersonalPane(),
                              },
                            ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileComposer extends ConsumerStatefulWidget {
  const _MobileComposer({
    required this.id,
    required this.input,
    required this.focus,
    required this.onSend,
    required this.attachmentButton,
    this.emojiOpen = false,
    this.onToggleEmoji,
    this.hasStagedAttachments = false,
    this.canSendStaged = true,
  });
  final int id;
  final TextEditingController input;
  final FocusNode focus;
  final VoidCallback onSend;
  final Widget attachmentButton;
  final bool emojiOpen;
  final VoidCallback? onToggleEmoji;
  final bool hasStagedAttachments;
  final bool canSendStaged;

  @override
  ConsumerState<_MobileComposer> createState() => _MobileComposerState();
}

class _MobileComposerState extends ConsumerState<_MobileComposer> {
  bool _recordingVoice = false;
  bool _cancelingVoice = false;
  DateTime? _voiceStartAt;

  void _startVoiceHold() {
    widget.focus.unfocus();
    setState(() {
      _recordingVoice = true;
      _cancelingVoice = false;
      _voiceStartAt = DateTime.now();
    });
  }

  void _updateVoiceDrag(double dy) {
    final shouldCancel = dy < -44;
    if (shouldCancel != _cancelingVoice) {
      setState(() => _cancelingVoice = shouldCancel);
    }
  }

  void _endVoiceHold() {
    if (!_recordingVoice) return;
    final canceled = _cancelingVoice;
    final duration = _voiceStartAt == null
        ? Duration.zero
        : DateTime.now().difference(_voiceStartAt!);
    setState(() {
      _recordingVoice = false;
      _cancelingVoice = false;
      _voiceStartAt = null;
    });
    if (!mounted) return;
    if (canceled) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已取消语音录制')));
    } else if (duration.inMilliseconds < 600) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('按住时间太短，未发送语音')));
    } else {
      final secs = max(1, duration.inSeconds);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已录制 $secs 秒语音（语音消息上传链路即将就绪）')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final fontDelta = ref.watch(appSettingsProvider.select((s) => s.fontDelta));
    return Container(
      key: const Key('mobile-composer-bar'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line, width: .5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_recordingVoice)
            Container(
              key: const Key('voice-recording-banner'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: _cancelingVoice
                    ? const Color(0xFFD14343).withValues(alpha: 0.12)
                    : mint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _cancelingVoice
                        ? Icons.close_rounded
                        : Icons.graphic_eq_rounded,
                    size: 18,
                    color: _cancelingVoice ? const Color(0xFFD14343) : green,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _cancelingVoice ? '松开手指，取消发送' : '正在按住说话 · 上滑取消',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _cancelingVoice ? const Color(0xFFD14343) : ink,
                    ),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox.square(dimension: 44, child: widget.attachmentButton),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F5F3),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0x12000000),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (widget.onToggleEmoji != null)
                        IconButton(
                          key: const Key('composer-emoji-toggle'),
                          tooltip: widget.emojiOpen ? '切回键盘' : '表情',
                          onPressed: widget.onToggleEmoji,
                          padding: const EdgeInsets.only(left: 6),
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 38,
                          ),
                          icon: Icon(
                            widget.emojiOpen
                                ? Icons.keyboard_alt_outlined
                                : Icons.sentiment_satisfied_alt_rounded,
                            size: 22,
                            color: widget.emojiOpen ? green : muted,
                          ),
                        ),
                      Expanded(
                        child: TextField(
                          key: const Key('composer'),
                          controller: widget.input,
                          focusNode: widget.focus,
                          onChanged: (text) => ref
                              .read(draftProvider(widget.id).notifier)
                              .save(text),
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 2000,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.newline,
                          style: TextStyle(
                            fontSize: 16 + fontDelta,
                            height: 1.4,
                            color: ink,
                          ),
                          decoration: InputDecoration(
                            hintText: '发送消息…',
                            counterText: '',
                            contentPadding: EdgeInsets.fromLTRB(
                              widget.onToggleEmoji != null ? 4 : 16,
                              11,
                              16,
                              11,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.input,
                  builder: (_, value, _) {
                    final showSend =
                        value.text.trim().isNotEmpty ||
                        widget.hasStagedAttachments;
                    final Widget trailingButton = showSend
                        ? SizedBox.square(
                            key: const ValueKey('composer-trailing-send'),
                            dimension: 44,
                            child: _ComposerActionButton(
                              key: const Key('send-message'),
                              tooltip: '发送消息',
                              icon: Icons.arrow_upward_rounded,
                              onPressed:
                                  (!widget.hasStagedAttachments ||
                                      widget.canSendStaged)
                                  ? widget.onSend
                                  : null,
                            ),
                          )
                        : SizedBox.square(
                            key: const ValueKey('composer-trailing-voice'),
                            dimension: 44,
                            child: GestureDetector(
                              key: const Key('composer-voice-button'),
                              onLongPressStart: (_) => _startVoiceHold(),
                              onLongPressMoveUpdate: (d) =>
                                  _updateVoiceDrag(d.localOffsetFromOrigin.dy),
                              onLongPressEnd: (_) => _endVoiceHold(),
                              onTap: () {
                                unawaited(() async {
                                  final recorded = await showVoiceRecorderSheet(
                                    context,
                                  );
                                  if (recorded == null || !context.mounted) {
                                    return;
                                  }
                                  final container = ProviderScope.containerOf(
                                    context,
                                    listen: false,
                                  );
                                  final slotId = container.read(
                                    selectedConversationProvider,
                                  );
                                  if (slotId == null) return;
                                  final reply = container.read(
                                    replyDraftProvider(slotId),
                                  );
                                  container
                                      .read(replyDraftProvider(slotId).notifier)
                                      .clear();
                                  await container
                                      .read(liveRuntimeProvider.notifier)
                                      .sendVoiceFile(
                                        slotId: slotId,
                                        filePath: recorded.path,
                                        durationMs: recorded.durationMs,
                                        replyToMessageId: reply?.id,
                                      );
                                }());
                              },
                              child: Tooltip(
                                message: '按住说话',
                                child: Center(
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _recordingVoice
                                          ? green
                                          : const Color(0xFFF2F5F3),
                                      border: Border.all(
                                        color: _recordingVoice ? green : line,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.mic_none_rounded,
                                      size: 20,
                                      color: _recordingVoice
                                          ? Colors.white
                                          : ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.85,
                          end: 1.0,
                        ).animate(animation),
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: trailingButton,
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
