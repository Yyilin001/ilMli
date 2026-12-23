import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Bottom sheet showing live `ListRoomMembers` + active group invite links.
Future<void> showGroupMembersSheet(
  BuildContext context,
  WidgetRef ref, {
  required int slotId,
  required String roomTitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _GroupMembersSheetBody(
      slotId: slotId,
      roomTitle: roomTitle,
    ),
  );
}

class _GroupMembersSheetBody extends ConsumerStatefulWidget {
  const _GroupMembersSheetBody({
    required this.slotId,
    required this.roomTitle,
  });

  final int slotId;
  final String roomTitle;

  @override
  ConsumerState<_GroupMembersSheetBody> createState() =>
      _GroupMembersSheetBodyState();
}

class _GroupMembersSheetBodyState
    extends ConsumerState<_GroupMembersSheetBody> {
  List<LiveRoomMemberInfo>? _members;
  List<GroupInviteLinkInfo> _invites = const <GroupInviteLinkInfo>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final runtime = ref.read(liveRuntimeProvider.notifier);
    final members = await runtime.listRoomMembers(widget.slotId);
    final roomId = runtime.roomIdForSlot(widget.slotId);
    final groupClient = ref.read(imGroupOperationClientProvider);
    final invites = roomId != null && groupClient != null
        ? await groupClient.listActiveInvites(roomId)
        : const <GroupInviteLinkInfo>[];
    if (!mounted) return;
    setState(() {
      _members = members;
      _invites = invites;
      _loading = false;
    });
  }

  Future<void> _editMyGroupNickname() async {
    final roomId = ref
        .read(liveRuntimeProvider.notifier)
        .roomIdForSlot(widget.slotId);
    final settings = ref.read(imAccountSettingsClientProvider);
    if (roomId == null || settings == null) return;
    final controller = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('我在本群的昵称'),
        content: TextField(
          key: const Key('group-nickname-input'),
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(hintText: '输入新的群昵称（留空恢复默认）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('group-nickname-save'),
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (submitted == null || !mounted) return;
    try {
      await settings.setGroupNickname(roomId: roomId, nickname: submitted);
      final myUserId = ref
          .read(imSessionControllerProvider)
          .state
          .session
          ?.identity
          .userId;
      if (myUserId != null) {
        ref
            .read(liveRuntimeProvider.notifier)
            .applyGroupNickname(
              roomId: roomId,
              userId: myUserId,
              groupNickname: submitted,
            );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('本群昵称已更新')),
      );
      unawaited(_load());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('更新群昵称失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final presentations = ref.watch(userPresentationCacheProvider);
    final members = _members ?? const <LiveRoomMemberInfo>[];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.roomTitle} · 成员 (${members.length})',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: kImInk,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('edit-group-nickname-button'),
                    onPressed: _editMyGroupNickname,
                    icon: const Icon(Icons.badge_outlined, size: 16),
                    label: const Text('修改群昵称'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final m in members)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: UserAvatar(
                            name:
                                presentations[m.userId.rawValue.toUpperCase()]
                                    ?.preferredName ??
                                m.userId.rawValue,
                            userId: m.userId.rawValue,
                          ),
                          title: Text(
                            presentations[m.userId.rawValue.toUpperCase()]
                                    ?.preferredName ??
                                '成员 ${m.userId.rawValue.substring(0, 6)}',
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: kImBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              m.role == 'owner'
                                  ? '群主'
                                  : (m.role == 'admin' ? '管理员' : '成员'),
                              style: const TextStyle(
                                fontSize: 11,
                                color: kImMuted,
                              ),
                            ),
                          ),
                        ),
                      if (_invites.isNotEmpty) ...[
                        const Divider(height: 24),
                        const Text(
                          '有效群邀请码',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: kImInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final inv in _invites)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              inv.token,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                              ),
                            ),
                            subtitle: Text(
                              '已用 ${inv.approvedUseCount}/${inv.maximumApprovedUses}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: TextButton(
                              onPressed: () {
                                unawaited(
                                  Clipboard.setData(
                                    ClipboardData(text: inv.token),
                                  ),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('已复制群邀请码')),
                                );
                              },
                              child: const Text('复制'),
                            ),
                          ),
                      ],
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
