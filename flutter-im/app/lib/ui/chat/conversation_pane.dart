part of '../workspace.dart';

class ConversationPane extends ConsumerStatefulWidget {
  const ConversationPane({
    super.key,
    this.mobile = false,
    this.searchPage = false,
    this.onOpen,
  });
  final bool mobile;
  final bool searchPage;
  final ValueChanged<int>? onOpen;
  @override
  ConsumerState<ConversationPane> createState() => _ConversationPaneState();
}

class _ConversationPaneState extends ConsumerState<ConversationPane> {
  String get query => ref.read(conversationListProvider).query;
  bool get unreadOnly => ref.read(conversationListProvider).unreadOnly;
  final scroll = ScrollController();
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final _slotWidgets = <int, Widget>{};

  @override
  void initState() {
    super.initState();
    search.text = query;
    searchFocus.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {});

  Future<void> _openSearch() async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await _openDirectorySearch(
      context,
      GlobalMessageSearchPage(
        heroTag: _SearchBarTag.conversations,
        embeddedInDirectoryRoute: true,
        onOpen: widget.onOpen,
      ),
      '/search/conversations',
    );
  }

  void _rememberSearch() => _rememberDirectoryQuery(
    context,
    ref,
    SearchDirectory.conversations,
    search.text,
  );

  void _openResult(int id) {
    _rememberSearch();
    if (widget.onOpen case final open?) {
      open(id);
    } else {
      ref.read(selectedConversationProvider.notifier).select(id);
    }
  }

  void _cancelSearch() {
    if (widget.searchPage) {
      Navigator.of(context).pop();
      return;
    }
    _rememberSearch();
    search.clear();
    _filter(text: '');
    searchFocus.unfocus();
  }

  void _filter({String? text, bool? unread}) => ref
      .read(conversationListProvider.notifier)
      .filter(query: text, unreadOnly: unread);

  PopupMenuItem<String> _styledPlusMenuItem({
    required String value,
    required IconData icon,
    required Color tint,
    required String label,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: tint),
          ),
          const SizedBox(width: 11),
          Text(
            label,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: ink,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  Widget _slot(int index) {
    final child =
        _slotWidgets.remove(index) ??
        _ConversationSlot(
          key: ValueKey(index),
          index: index,
          mobile: widget.mobile,
          onOpen: _openResult,
        );
    _slotWidgets[index] = child;
    // Widget configuration reuse is bounded; render elements remain lazy.
    if (_slotWidgets.length > 256) _slotWidgets.remove(_slotWidgets.keys.first);
    return child;
  }

  @override
  void dispose() {
    scroll.dispose();
    searchFocus.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(conversationListProvider.select((s) => (s.query, s.unreadOnly)));
    final searching =
        widget.searchPage ||
        (!widget.mobile && (searchFocus.hasFocus || query.isNotEmpty));
    return _SearchScope(
      active: searching && !widget.searchPage,
      onPageExit: widget.searchPage ? _rememberSearch : null,
      onCancel: _cancelSearch,
      child: Column(
        children: [
          if (!searching)
            Padding(
              padding: EdgeInsets.fromLTRB(20, widget.mobile ? 12 : 20, 12, 10),
              child: Row(
                children: [
                  Text(
                    '消息',
                    style: TextStyle(
                      fontSize: widget.mobile ? 30 : 20,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!widget.mobile)
                    Consumer(
                      builder: (_, ref, _) => Text(
                        number(ref.watch(totalConversationCountProvider)),
                        style: const TextStyle(fontSize: 11, color: muted),
                      ),
                    ),
                  const Spacer(),
                  IconButton(
                    onPressed: ref
                        .read(conversationListProvider.notifier)
                        .markAllRead,
                    tooltip: '全部标为已读',
                    icon: const Icon(
                      Icons.done_all_rounded,
                      size: 19,
                      color: green,
                    ),
                  ),
                  PopupMenuButton<String>(
                    key: const Key('messages-plus-menu'),
                      tooltip: '更多操作',
                      offset: const Offset(0, 44),
                      color: Colors.white,
                      surfaceTintColor: Colors.transparent,
                      elevation: 12,
                      shadowColor: const Color(0x240E241E),
                      menuPadding: const EdgeInsets.symmetric(vertical: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(
                          color: Color(0xFFE4ECE9),
                          width: 0.8,
                        ),
                      ),
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: green,
                        size: 23,
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'scan-qr':
                            unawaited(() async {
                              final scanned = await Navigator.of(
                                context,
                              ).push<String>(
                                MaterialPageRoute<String>(
                                  builder: (_) => const QrScannerPage(),
                                ),
                              );
                              if (scanned != null &&
                                  scanned.isNotEmpty &&
                                  context.mounted) {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        AddFriendPage(initialQuery: scanned),
                                  ),
                                );
                              }
                            }());
                          case 'create-group':
                            unawaited(
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const CreateGroupPage(),
                                ),
                              ),
                            );
                          case 'add-friend':
                            unawaited(
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AddFriendPage(),
                                ),
                              ),
                            );
                          case 'my-qr':
                            final session = ref
                                .read(imSessionControllerProvider)
                                .state
                                .session;
                            final myProfile = ref.read(myProfileProvider);
                            unawaited(
                              showPersonalQrCardSheet(
                                context,
                                displayName:
                                    session?.identity.displayName ??
                                    myProfile.name,
                                handle:
                                    session?.identity.handle.rawValue ??
                                    myProfile.handle,
                              ),
                            );
                          case 'server':
                            unawaited(
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const ServerAccountPage(),
                                ),
                              ),
                            );
                        }
                      },
                      itemBuilder: (_) => [
                        _styledPlusMenuItem(
                          value: 'create-group',
                          icon: Icons.group_add_rounded,
                          tint: green,
                          label: '发起群聊',
                        ),
                        _styledPlusMenuItem(
                          value: 'add-friend',
                          icon: Icons.person_add_alt_1_rounded,
                          tint: const Color(0xFF2563EB),
                          label: '添加好友',
                        ),
                        _styledPlusMenuItem(
                          value: 'scan-qr',
                          icon: Icons.qr_code_scanner_rounded,
                          tint: const Color(0xFF0D9488),
                          label: '扫一扫',
                        ),
                        _styledPlusMenuItem(
                          value: 'my-qr',
                          icon: Icons.qr_code_2_rounded,
                          tint: const Color(0xFFD97706),
                          label: '我的二维码',
                        ),
                        const PopupMenuDivider(height: 9),
                        _styledPlusMenuItem(
                          value: 'server',
                          icon: Icons.cloud_done_outlined,
                          tint: muted,
                          label: '云端连接与同步',
                        ),
                      ],
                    ),
                ],
              ),
            ),
          if (widget.mobile && !widget.searchPage)
            _SearchEntry(
              entryKey: const Key('open-chat-search'),
              tag: _SearchBarTag.conversations,
              hint: '搜索会话或聊天记录',
              onTap: _openSearch,
            )
          else
            _DirectorySearchField(
              autofocus: widget.searchPage,
              fieldKey: const Key('search'),
              tag: _SearchBarTag.conversations,
              onSubmitted: _rememberSearch,
              controller: search,
              focus: searchFocus,
              active: searching,
              hint: searching || !widget.mobile ? '搜索会话名称、备注或编号' : '搜索',
              onChanged: (text) => _filter(text: text),
              onCancel: _cancelSearch,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 13, 18, 10),
            child: Row(
              children: [
                _Filter(
                  label: '全部',
                  mobile: widget.mobile,
                  selected: !unreadOnly,
                  onTap: () {
                    searchFocus.unfocus();
                    _filter(unread: false);
                  },
                ),
                const SizedBox(width: 7),
                _Filter(
                  label: '未读',
                  mobile: widget.mobile,
                  selected: unreadOnly,
                  onTap: () {
                    searchFocus.unfocus();
                    _filter(unread: true);
                  },
                ),
                const Spacer(),
                const Icon(Icons.swap_vert_rounded, size: 17, color: muted),
              ],
            ),
          ),
          if (searching && query.isNotEmpty)
            const _SearchResultsLabel('会话搜索结果'),
          Expanded(
            child: searching && query.isEmpty
                ? _RecentSearchPanel(
                    directory: SearchDirectory.conversations,
                    hint: '输入会话名称、备注或编号',
                    controller: search,
                    focus: searchFocus,
                    onChanged: (text) => _filter(text: text),
                  )
                : Consumer(
                    builder: (_, ref, _) {
                      final count = ref.watch(conversationCountProvider);
                      if (count == 0) {
                        final live = ref.watch(liveRuntimeProvider);
                        return Center(
                          child: Text(
                            live.isSyncing ? '正在同步真实会话...' : '暂无会话',
                            style: const TextStyle(color: muted),
                          ),
                        );
                      }
                      return NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n.depth == 0 && n is ScrollUpdateNotification) {
                            ref
                                .read(conversationListProvider.notifier)
                                .freeze(n.metrics.pixels > 20);
                          }
                          return false;
                        },
                        child: Scrollbar(
                          controller: scroll,
                          child: ListView.builder(
                            key: const Key('conversation-list'),
                            controller: scroll,
                            itemExtent: 82,
                            scrollCacheExtent: const ScrollCacheExtent.pixels(
                              164,
                            ),
                            itemCount: count,
                            itemBuilder: (_, index) => _slot(index),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (!searching)
            Consumer(
              builder: (_, ref, _) {
                final frozen = ref.watch(
                  conversationListProvider.select((s) => s.frozen),
                );
                if (widget.mobile && !frozen) return const SizedBox.shrink();
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: line)),
                  ),
                  child: Text(
                    frozen ? '回到顶部，恢复会话排序' : '仅渲染可见会话 · 逐条即时更新',
                    style: TextStyle(
                      fontSize: 10,
                      color: frozen ? green : muted,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _Filter extends StatelessWidget {
  const _Filter({
    this.mobile = false,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool mobile;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(7),
    onTap: onTap,
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: mobile ? 10 : 7),
      decoration: BoxDecoration(
        color: selected ? mint : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? green : muted,
          fontSize: mobile ? 14 : 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    ),
  );
}

class _ConversationRow extends ConsumerWidget {
  const _ConversationRow({
    super.key,
    this.mobile = false,
    required this.item,
    required this.selected,
  });
  final bool mobile;
  final Conversation item;
  final bool selected;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Container(
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: mobile ? line : Colors.transparent,
          width: .5,
        ),
        left: BorderSide(
          color: selected ? green : Colors.transparent,
          width: mobile ? 0 : 3,
        ),
      ),
    ),
    padding: EdgeInsets.fromLTRB(mobile ? 20 : 14, 15, 20, 15),
    child: Row(
      children: [
        ChatAvatar(
          id: item.id,
          name: item.displayName,
          group: item.isGroup,
          size: mobile ? 50 : 43,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: mobile ? 16 : 12,
                        color: ink,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    clockLabel(item.updatedAt),
                    style: TextStyle(fontSize: mobile ? 11 : 9, color: muted),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ref.watch(contactDeletedProvider(item.id))
                          ? '联系人已删除 · 聊天记录已保留'
                          : ref.watch(
                              appSettingsProvider.select(
                                (s) => s.messagePreview,
                              ),
                            )
                          ? item.preview
                          : '消息内容已隐藏',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: mobile ? 14 : 11,
                        color: muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (item.muted) ...[
                    const Icon(
                      Icons.notifications_off_outlined,
                      size: 13,
                      color: muted,
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (item.unread > 0)
                    Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: item.muted ? muted : green,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.unread > 99 ? '99+' : '${item.unread}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white,
                        ),
                      ),
                    )
                  else if (item.pinned)
                    const Icon(Icons.push_pin_rounded, size: 12, color: muted),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.id,
    required this.name,
    this.group = false,
    this.size = 43,
    this.userId,
  });
  final int id;
  final String name;
  final bool group;
  final double size;
  final String? userId;

  Widget _buildInitialAvatar() {
    final trimmed = name.trim();
    final initial =
        trimmed.isNotEmpty ? trimmed.substring(0, 1).toUpperCase() : '?';
    const palette = <Color>[
      Color(0xFF147D64),
      Color(0xFF2B6CB0),
      Color(0xFF5A67D8),
      Color(0xFFD69E2E),
      Color(0xFFDD6B20),
      Color(0xFF319795),
    ];
    final seed = (userId != null && userId!.isNotEmpty)
        ? userId!.toUpperCase().hashCode.abs()
        : (id.abs() + name.hashCode.abs());
    final bg = palette[seed % palette.length];
    return ColoredBox(
      color: bg,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasProviderScope =
        context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
        null;
    if (!hasProviderScope) {
      return _buildAvatarFrame(_buildInitialAvatar());
    }
    return Consumer(
      builder: (context, ref, _) {
        // Subscribe unconditionally so discovering peerUserId or finishing
        // avatar download always triggers an immediate repaint.
        ref.watch(liveDirectoryRevisionProvider);
        final avatarFiles = ref.watch(avatarFileCacheProvider);
        final groupAvatarFiles = ref.watch(groupAvatarFileCacheProvider);
        File? avatarFile;
        if (group && id >= 0) {
          final roomId = ref
              .read(liveRuntimeProvider.notifier)
              .roomIdForSlot(id);
          if (roomId != null) {
            avatarFile = groupAvatarFiles[roomId.rawValue.toUpperCase()];
          }
        } else {
          final resolvedUserId =
              userId?.toUpperCase() ??
              (id == MyProfile.avatarId
                  ? ref
                        .read(imSessionControllerProvider)
                        .state
                        .session
                        ?.identity
                        .userId
                        .rawValue
                        .toUpperCase()
                  : (id >= 0
                        ? ref
                              .read(liveRuntimeProvider.notifier)
                              .peerUserIdForSlot(id)
                        : null));
          avatarFile = resolvedUserId != null
              ? avatarFiles[resolvedUserId]
              : null;
        }
        final Widget content = avatarFile != null
            ? Image.file(
                avatarFile,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                semanticLabel: '$name头像',
              )
            : _buildInitialAvatar();
        return _buildAvatarFrame(content);
      },
    );
  }

  Widget _buildAvatarFrame(Widget content) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .3),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            content,
            if (group)
              Align(
                alignment: Alignment.bottomRight,
                child: ColoredBox(
                  color: Colors.black54,
                  child: Icon(Icons.forum_rounded, color: Colors.white, size: size * .35),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

