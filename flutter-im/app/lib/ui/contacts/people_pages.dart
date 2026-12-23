part of '../workspace.dart';

extension _SectionPresentation on WorkspaceSection {
  String get label => switch (this) {
    WorkspaceSection.messages => '消息',
    WorkspaceSection.contacts => '联系人',
    WorkspaceSection.me => '我',
  };
  IconData get icon => switch (this) {
    WorkspaceSection.messages => Icons.chat_bubble_outline_rounded,
    WorkspaceSection.contacts => Icons.people_outline_rounded,
    WorkspaceSection.me => Icons.person_outline_rounded,
  };
}

class _NavigationIcon extends StatelessWidget {
  const _NavigationIcon({required this.tab, this.color});
  final WorkspaceSection tab;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final icon = Icon(tab.icon, color: color);
    if (tab == WorkspaceSection.contacts) {
      return Consumer(
        builder: (_, ref, _) {
          final myUserId = ref
              .read(imSessionControllerProvider)
              .state
              .session
              ?.identity
              .userId;
          final pendingIncoming = ref
              .watch(relationshipsProvider)
              .values
              .where(
                (r) =>
                    r.state == 'pending' &&
                    (myUserId == null || r.requestedByUserId != myUserId),
              )
              .length;
          return Badge(
            key: const Key('contacts-pending-badge'),
            isLabelVisible: pendingIncoming > 0,
            label: Text(pendingIncoming > 99 ? '99+' : '$pendingIncoming'),
            child: icon,
          );
        },
      );
    }
    if (tab != WorkspaceSection.messages) return icon;
    return Consumer(
      builder: (_, ref, _) {
        final showBadge = ref.watch(
          appSettingsProvider.select((s) => s.unreadBadge),
        );
        if (!showBadge) return icon;
        final unread = ref.watch(totalUnreadProvider);
        return Semantics(
          label: unread == 0 ? '没有未读消息' : '$unread 条未读消息',
          child: Badge(
            key: const Key('total-unread-badge'),
            isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: icon,
          ),
        );
      },
    );
  }
}

void _showContactProfile(
  BuildContext context,
  int id, {
  ValueChanged<int>? onMessage,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/profile/$id'),
        builder: (pageContext) => ContactProfilePage(
          id: id,
          onMessage: (targetId) {
            if (onMessage == null) {
              final container = ProviderScope.containerOf(
                pageContext,
                listen: false,
              );
              Navigator.of(pageContext).pop();
              if (container.read(selectedConversationProvider) != targetId) {
                container
                    .read(selectedConversationProvider.notifier)
                    .select(targetId);
              }
            } else {
              onMessage(targetId);
            }
          },
        ),
      ),
    ),
  );
}

void _showMyProfile(BuildContext context) => unawaited(
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/me/profile'),
      builder: (_) => const MyProfilePage(),
    ),
  ),
);

void _editMyProfile(BuildContext context) => unawaited(
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/me/edit'),
      builder: (_) => const EditProfilePage(),
    ),
  ),
);

class ContactsPane extends ConsumerStatefulWidget {
  const ContactsPane({
    super.key,
    required this.onOpen,
    this.searchPage = false,
  });
  final ValueChanged<int> onOpen;
  final bool searchPage;
  @override
  ConsumerState<ContactsPane> createState() => _ContactsPaneState();
}

class _ContactsPaneState extends ConsumerState<ContactsPane> {
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    search.text = ref.read(contactFilterProvider).query;
    searchFocus.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {});

  Future<void> _openSearch() async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final offset = scroll.hasClients ? scroll.offset : 0.0;
    await _openDirectorySearch(
      context,
      ContactsPane(searchPage: true, onOpen: widget.onOpen),
      '/search/contacts',
    );
    if (!mounted) return;
    ref.read(contactFilterProvider.notifier).filter(query: '');
    _restoreDirectoryOffset(scroll, offset);
  }

  SearchDirectory get _directory => ref.read(contactFilterProvider).groups
      ? SearchDirectory.groups
      : SearchDirectory.friends;
  void _rememberSearch() =>
      _rememberDirectoryQuery(context, ref, _directory, search.text);

  void _cancelSearch() {
    if (widget.searchPage) {
      Navigator.of(context).pop();
      return;
    }
    _rememberSearch();
    search.clear();
    _filter(query: '');
    searchFocus.unfocus();
  }

  @override
  void dispose() {
    searchFocus.dispose();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _filter({String? query, bool? groups}) {
    ref
        .read(contactFilterProvider.notifier)
        .filter(query: query, groups: groups);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(contactFilterProvider);
    final groups = filter.groups;
    final mobile = _usesMobileWorkspace(MediaQuery.sizeOf(context).width);
    final searching =
        widget.searchPage ||
        (!mobile && (searchFocus.hasFocus || filter.query.isNotEmpty));
    final directory = ref.watch(contactDirectoryProvider);
    return _SearchScope(
      active: searching && !widget.searchPage,
      onPageExit: widget.searchPage ? _rememberSearch : null,
      onCancel: _cancelSearch,
      child: Material(
        color: Colors.white,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '联系人',
                                style: TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${number(directory.friends.length)} 位好友 · ${number(directory.groups.length)} 个群聊',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const Key('contacts-qr-button'),
                          tooltip: '我的二维码名片',
                          onPressed: () {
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
                          },
                          icon: const Icon(
                            Icons.qr_code_rounded,
                            color: green,
                          ),
                        ),
                        IconButton(
                          key: const Key('contacts-add-friend'),
                          tooltip: '添加好友',
                          onPressed: () => unawaited(
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AddFriendPage(),
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.person_add_alt_1_rounded,
                            color: green,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (mobile && !widget.searchPage)
                  _SearchEntry(
                    entryKey: const Key('open-contact-search'),
                    tag: _SearchBarTag.contacts,
                    hint: '搜索昵称、备注或账号',
                    onTap: _openSearch,
                  )
                else
                  _DirectorySearchField(
                    autofocus: widget.searchPage,
                    fieldKey: const Key('contact-search'),
                    tag: _SearchBarTag.contacts,
                    onSubmitted: _rememberSearch,
                    controller: search,
                    focus: searchFocus,
                    active: searching,
                    hint: '搜索昵称、备注或账号',
                    onChanged: (text) => _filter(query: text),
                    onCancel: _cancelSearch,
                  ),
                if (!searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Consumer(
                                builder: (_, ref, _) {
                                  final myUserId = ref
                                      .read(imSessionControllerProvider)
                                      .state
                                      .session
                                      ?.identity
                                      .userId;
                                  final pendingIncoming = ref
                                      .watch(relationshipsProvider)
                                      .values
                                      .where(
                                        (r) =>
                                            r.state == 'pending' &&
                                            (myUserId == null ||
                                                r.requestedByUserId != myUserId),
                                      )
                                      .length;
                                  return _ContactsQuickCard(
                                    key: const Key('contacts-new-friends'),
                                    icon: Icons.person_add_alt_1_rounded,
                                    iconBg: const Color(0xFFE97A2E),
                                    label: '新的朋友',
                                    badgeCount: pendingIncoming,
                                    selected: false,
                                    onTap: () => unawaited(
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FriendRequestsPage(),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _ContactsQuickCard(
                                key: const Key('contacts-my-groups'),
                                icon: Icons.groups_rounded,
                                iconBg: green,
                                label: '我的群组',
                                selected: false,
                                onTap: () {
                                  searchFocus.unfocus();
                                  unawaited(
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => const MyGroupsPage(),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          '我的好友',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
                    child: Row(
                      children: [
                        _Filter(
                          mobile: true,
                          label: '好友',
                          selected: !groups,
                          onTap: () {
                            searchFocus.unfocus();
                            _filter(groups: false);
                          },
                        ),
                        const SizedBox(width: 8),
                        _Filter(
                          mobile: true,
                          label: '群聊',
                          selected: groups,
                          onTap: () {
                            searchFocus.unfocus();
                            _filter(groups: true);
                          },
                        ),
                      ],
                    ),
                  ),
                if (searching && filter.query.isNotEmpty)
                  _SearchResultsLabel(groups ? '群聊搜索结果' : '好友搜索结果'),
                Expanded(
                  child: searching && filter.query.isEmpty
                      ? _RecentSearchPanel(
                          directory: _directory,
                          hint: groups ? '输入群名称或账号' : '输入昵称、备注或账号',
                          controller: search,
                          focus: searchFocus,
                          onChanged: (text) => _filter(query: text),
                        )
                      : Consumer(
                          builder: (_, ref, _) {
                            final index = ref.watch(contactIndexProvider);
                            if (index.rows.isEmpty) {
                              return const Center(
                                child: Text(
                                  '没有找到联系人',
                                  key: Key('contacts-empty'),
                                  style: TextStyle(color: muted, fontSize: 15),
                                ),
                              );
                            }
                            return Row(
                              children: [
                                Expanded(
                                  child: ListView.builder(
                                    key: const Key('contacts-list'),
                                    controller: scroll,
                                    keyboardDismissBehavior:
                                        ScrollViewKeyboardDismissBehavior
                                            .onDrag,
                                    itemExtentBuilder: (row, _) =>
                                        index.rows[row].extent,
                                    itemCount: index.rows.length,
                                    itemBuilder: (_, row) {
                                      final entry = index.rows[row];
                                      final c = entry.contact;
                                      if (c == null) {
                                        return Container(
                                          key: ValueKey(
                                            'contact-section-${entry.letter}',
                                          ),
                                          alignment: Alignment.centerLeft,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                          ),
                                          color: const Color(0xFFF3F6F4),
                                          child: Text(
                                            entry.letter!,
                                            style: const TextStyle(
                                              color: green,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        );
                                      }
                                      return ListTile(
                                        key: ValueKey(
                                          c.userId != null
                                              ? 'contact-user-${c.userId}'
                                              : 'contact-${c.id}',
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 6,
                                            ),
                                        leading: !c.isGroup && c.userId != null
                                            ? UserAvatar(
                                                userId: c.userId,
                                                name: c.name,
                                                radius: 24,
                                              )
                                            : ChatAvatar(
                                                id: c.id,
                                                name: c.name,
                                                group: c.isGroup,
                                                size: 48,
                                              ),
                                        title: Text(
                                          c.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: ink,
                                          ),
                                        ),
                                        subtitle: c.handle.isEmpty
                                            ? null
                                            : Text(
                                                c.handle,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: muted,
                                                ),
                                              ),
                                        trailing: const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 20,
                                          color: muted,
                                        ),
                                        onTap: () {
                                          _rememberSearch();
                                          if (c.id >= 0) {
                                            widget.onOpen(c.id);
                                          } else if (c.userId != null) {
                                            _showUnopenedFriendSheet(
                                              context,
                                              ref,
                                              userId: c.userId!,
                                              name: c.name,
                                              handle: c.handle,
                                              onOpen: widget.onOpen,
                                            );
                                          }
                                        },
                                      );
                                    },
                                  ),
                                ),
                                if (!searching)
                                  _ContactAlphabet(
                                    available: index.letterOffsets.keys.toSet(),
                                    onSelect: (letter) {
                                      FocusManager.instance.primaryFocus
                                          ?.unfocus();
                                      if (scroll.hasClients) {
                                        scroll.jumpTo(
                                          index.letterOffsets[letter]!.clamp(
                                            0.0,
                                            max(
                                              0.0,
                                              index.totalExtent -
                                                  scroll
                                                      .position
                                                      .viewportDimension,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _showUnopenedFriendSheet(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required String name,
  required String handle,
  required ValueChanged<int> onOpen,
}) {
  final targetUserId = UserId(userId);
  FocusManager.instance.primaryFocus?.unfocus();
  unawaited(
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        var busy = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD9E2DE),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 20),
                    UserAvatar(
                      userId: userId,
                      name: name,
                      radius: 34,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    if (handle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        handle,
                        style: const TextStyle(fontSize: 13, color: muted),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: busy
                            ? null
                            : () async {
                                setSheetState(() => busy = true);
                                try {
                                  final slotId = await ref
                                      .read(liveRuntimeProvider.notifier)
                                      .openDirectRoomAndSelect(targetUserId);
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                  if (slotId != null) {
                                    onOpen(slotId);
                                  }
                                } catch (e) {
                                  setSheetState(() => busy = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('发起聊天失败：$e')),
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                        label: Text(busy ? '正在打开会话…' : '发消息'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final social = ref.read(
                                      imSocialOperationClientProvider,
                                    );
                                    if (social == null) return;
                                    setSheetState(() => busy = true);
                                    try {
                                      await social.blockUser(targetUserId);
                                      ref
                                          .read(liveRuntimeProvider.notifier)
                                          .applyLocalUserBlock(
                                            targetUserId,
                                            isBlocked: true,
                                          );
                                      if (sheetCtx.mounted) {
                                        Navigator.of(sheetCtx).pop();
                                      }
                                    } catch (e) {
                                      setSheetState(() => busy = false);
                                    }
                                  },
                            child: const Text('拉黑'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB54040),
                            ),
                            onPressed: busy
                                ? null
                                : () async {
                                    final social = ref.read(
                                      imSocialOperationClientProvider,
                                    );
                                    if (social == null) return;
                                    setSheetState(() => busy = true);
                                    try {
                                      await social.removeFriend(targetUserId);
                                      ref
                                          .read(liveRuntimeProvider.notifier)
                                          .applyLocalRelationshipState(
                                            targetUserId,
                                            state: 'none',
                                          );
                                      if (sheetCtx.mounted) {
                                        Navigator.of(sheetCtx).pop();
                                      }
                                    } catch (e) {
                                      setSheetState(() => busy = false);
                                    }
                                  },
                            child: const Text('删除好友'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class _ContactAlphabet extends StatelessWidget {
  const _ContactAlphabet({required this.available, required this.onSelect});
  final Set<String> available;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 28,
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ#'.split(''))
              Semantics(
                label: '跳到 $letter',
                button: true,
                enabled: available.contains(letter),
                child: SizedBox(
                  height: 18,
                  width: 28,
                  child: InkWell(
                    key: ValueKey('contact-letter-$letter'),
                    onTap: available.contains(letter)
                        ? () => onSelect(letter)
                        : null,
                    child: Center(
                      child: Text(
                        letter,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: available.contains(letter)
                              ? green
                              : const Color(0xFFC5CECA),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ContactsQuickCard extends StatelessWidget {
  const _ContactsQuickCard({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final Color iconBg;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? mint : const Color(0xFFF3F6F5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? green.withValues(alpha: 0.45) : line,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: Colors.white, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
              if (badgeCount > 0)
                Container(
                  key: const Key('new-friends-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD93F3F),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class PersonalPane extends ConsumerWidget {
  const PersonalPane({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    final session = ref.read(imSessionControllerProvider).state.session;
    final displayName = session?.identity.displayName ?? profile.name;
    final rawHandle = session?.identity.handle.rawValue ?? profile.handle;
    final displayHandle =
        session?.identity.handle.displayHandle ?? profile.handle;
    return ColoredBox(
      color: const Color(0xFFF5F7F6),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            key: const Key('personal-page'),
            padding: const EdgeInsets.all(20),
            children: [
              const Row(
                children: [
                  Expanded(
                    child: Text(
                      '我的',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ),
                  _SettingsButton(),
                ],
              ),
              const SizedBox(height: 24),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('my-profile-card'),
                  onTap: () => _showMyProfile(context),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        ChatAvatar(
                          id: MyProfile.avatarId,
                          name: displayName,
                          size: 64,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                displayHandle,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '我的二维码名片',
                          onPressed: () => unawaited(
                            showPersonalQrCardSheet(
                              context,
                              displayName: displayName,
                              handle: rawHandle,
                            ),
                          ),
                          icon: const Icon(
                            Icons.qr_code_rounded,
                            color: green,
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: muted),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              LiveAccountCards(
                displayName: displayName,
                handle: rawHandle,
                onEditProfile: () => _editMyProfile(context),
                onOpenSettings: () => _showAppSettings(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: line),
    ),
    child: Column(children: children),
  );
}

class _ProfileInfo extends StatelessWidget {
  const _ProfileInfo({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 85,
          child: Text(
            label,
            style: const TextStyle(fontSize: 15, color: muted),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '未填写' : value,
            style: const TextStyle(fontSize: 15, color: ink, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.id,
    required this.name,
    required this.handle,
    this.group = false,
  });
  final int id;
  final String name, handle;
  final bool group;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      children: [
        ChatAvatar(id: id, name: name, group: group, size: 80),
        const SizedBox(height: 16),
        Text(
          name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                handle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, color: muted),
              ),
            ),
            IconButton(
              tooltip: '复制账号',
              icon: const Icon(Icons.copy_rounded, size: 17, color: muted),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: handle));
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('账号已复制')));
                }
              },
            ),
          ],
        ),
      ],
    ),
  );
}

class _ProfileScaffold extends StatelessWidget {
  const _ProfileScaffold({
    required this.title,
    required this.children,
    this.actions,
  });
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F7F6),
    appBar: AppBar(
      title: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      centerTitle: true,
      actions: actions,
    ),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: children,
          ),
        ),
      ),
    ),
  );
}

class ContactProfilePage extends ConsumerWidget {
  const ContactProfilePage({
    super.key,
    required this.id,
    required this.onMessage,
  });
  final int id;
  final ValueChanged<int> onMessage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(contactProfileProvider(id));
    final notes = ref.watch(contactNotesProvider(id));
    final c = profile.contact;
    return _ProfileScaffold(
      title: c.isGroup ? '群聊资料' : '个人资料',
      actions: [
        IconButton(
          key: const Key('contact-profile-settings'),
          tooltip: '资料设置',
          icon: const Icon(Icons.more_horiz_rounded, color: ink),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              settings: RouteSettings(name: '/contact/$id/settings'),
              builder: (_) => ContactOptionsPage(
                id: id,
                onDeleted: () {
                  if (context.mounted &&
                      ModalRoute.of(context)?.isCurrent == true &&
                      Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ),
          ),
        ),
      ],
      children: [
        _ProfileHeader(
          id: id,
          name: c.name,
          handle: c.handle,
          group: c.isGroup,
        ),
        if (notes.deleted) ...[
          const Text(
            '已删除该联系人',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: muted),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('profile-restore-contact'),
            onPressed: () => _restoreContact(context, ref, id),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('重新添加联系人', style: TextStyle(fontSize: 16)),
          ),
          TextButton(
            key: const Key('profile-view-deleted-chat'),
            onPressed: () => onMessage(id),
            child: const Text('查看已有聊天记录'),
          ),
        ] else
          FilledButton.icon(
            key: const Key('profile-send-message'),
            onPressed: () => onMessage(id),
            style: FilledButton.styleFrom(
              backgroundColor: green,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
            ),
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
            label: Text(
              c.isGroup ? '进入群聊' : '发消息',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        if (c.isGroup) ...[
          const _SettingsHeading('群成员'),
          _InfoCard(
            children: [
              _SettingsLink(
                id: 'contact-live-group-members',
                icon: Icons.groups_outlined,
                title: '查看群成员与群邀请码',
                subtitle: '查看成员角色或修改我在本群的昵称',
                onTap: () => unawaited(
                  showGroupMembersSheet(
                    context,
                    ref,
                    slotId: id,
                    roomTitle: c.name,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (!c.isGroup) ...[
          const _SettingsHeading('备注'),
          _InfoCard(
            children: [
              if (notes.deleted)
                _ProfileInfo(label: '原备注', value: notes.remark)
              else
                _SettingsLink(
                  id: 'contact-edit-notes',
                  icon: Icons.edit_note_rounded,
                  title: notes.remark.isEmpty ? '设置备注' : notes.remark,
                  subtitle: '仅自己可见，同步至云端',
                  onTap: () => _editContactNotes(context, id),
                ),
            ],
          ),
        ],
        const _SettingsHeading('基本资料'),
        _InfoCard(
          children: [
            _ProfileInfo(
              label: c.isGroup ? '群名称' : '昵称',
              value: c.originalName,
            ),
          ],
        ),
      ],
    );
  }
}

class MyProfilePage extends ConsumerWidget {
  const MyProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(myProfileProvider);
    final session = ref.read(imSessionControllerProvider).state.session;
    final displayName = session?.identity.displayName ?? p.name;
    final displayHandle = session?.identity.handle.displayHandle ?? p.handle;
    return _ProfileScaffold(
      title: '我的资料',
      actions: const [_SettingsButton()],
      children: [
        _ProfileHeader(
          id: MyProfile.avatarId,
          name: displayName,
          handle: displayHandle,
        ),
        _InfoCard(
          children: [
            _ProfileInfo(label: '昵称', value: displayName),
            _ProfileInfo(label: '公开账号', value: displayHandle),
          ],
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('profile-edit'),
          onPressed: () => unawaited(
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LiveProfileEditPage(
                  initialDisplayName: displayName,
                  onLocalFallback: () => _editMyProfile(context),
                ),
              ),
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: green,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
          ),
          icon: const Icon(Icons.edit_outlined, size: 20),
          label: const Text('编辑资料', style: TextStyle(fontSize: 16)),
        ),
      ],
    );
  }
}

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});
  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, region, bio;
  @override
  void initState() {
    super.initState();
    final p = ref.read(myProfileProvider);
    name = TextEditingController(text: p.name);
    region = TextEditingController(text: p.region);
    bio = TextEditingController(text: p.bio);
  }

  @override
  void dispose() {
    name.dispose();
    region.dispose();
    bio.dispose();
    super.dispose();
  }

  void _save() {
    if (!form.currentState!.validate()) return;
    ref
        .read(myProfileProvider.notifier)
        .save(name: name.text, region: region.text, bio: bio.text);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => _ProfileScaffold(
    title: '编辑资料',
    actions: [
      TextButton(
        key: const Key('save-profile'),
        onPressed: _save,
        child: const Text('保存', style: TextStyle(fontSize: 16, color: green)),
      ),
    ],
    children: [
      const SizedBox(height: 24),
      Form(
        key: form,
        child: Column(
          children: [
            _field('昵称', 'profile-name', name, 24, required: true),
          ],
        ),
      ),
    ],
  );
  Widget _field(
    String label,
    String key,
    TextEditingController controller,
    int limit, {
    bool required = false,
    int lines = 1,
  }) => TextFormField(
    key: Key(key),
    controller: controller,
    maxLength: limit,
    minLines: lines,
    maxLines: lines,
    validator: (value) =>
        required && (value?.trim().isEmpty ?? true) ? '请输入昵称' : null,
    style: const TextStyle(fontSize: 16, color: ink),
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.all(16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: line),
      ),
    ),
  );
}
