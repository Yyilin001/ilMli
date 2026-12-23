import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Complete group management page aligned with iOS `GroupManagementStore`:
/// group avatar, announcement, member moderation (admin/mute/kick/transfer),
/// invite link creation/revocation, add member, leave group, and dissolve group.
class GroupManagementPage extends ConsumerStatefulWidget {
  const GroupManagementPage({
    super.key,
    required this.slotId,
    required this.roomTitle,
  });

  final int slotId;
  final String roomTitle;

  @override
  ConsumerState<GroupManagementPage> createState() =>
      _GroupManagementPageState();
}

class _GroupManagementPageState extends ConsumerState<GroupManagementPage> {
  bool _loading = true;
  bool _busy = false;
  List<LiveRoomMemberInfo> _members = const <LiveRoomMemberInfo>[];
  List<GroupInviteLinkInfo> _invites = const <GroupInviteLinkInfo>[];
  List<GroupJoinRequestInfo> _joinRequests = const <GroupJoinRequestInfo>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  RoomId? get _roomId =>
      ref.read(liveRuntimeProvider.notifier).roomIdForSlot(widget.slotId);

  UserId? get _myUserId =>
      ref.read(imSessionControllerProvider).state.session?.identity.userId;

  String get _myRole {
    final myId = _myUserId;
    if (myId == null) return 'member';
    for (final m in _members) {
      if (m.userId == myId) return m.role;
    }
    return 'member';
  }

  Future<void> _load() async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    final members = await ref
        .read(liveRuntimeProvider.notifier)
        .listRoomMembers(widget.slotId);
    final invites = roomId != null && groupClient != null
        ? await groupClient.listActiveInvites(roomId)
        : const <GroupInviteLinkInfo>[];
    final joinRequests = roomId != null && groupClient != null
        ? await groupClient.listJoinRequests(roomId)
        : const <GroupJoinRequestInfo>[];
    if (joinRequests.isNotEmpty) {
      unawaited(
        ref.read(liveRuntimeProvider.notifier).prefetchUserProfiles([
          for (final r in joinRequests) r.applicantUserId,
        ]),
      );
    }
    if (!mounted) return;
    setState(() {
      _members = members;
      _invites = invites;
      _joinRequests = joinRequests;
      _loading = false;
    });
  }

  Future<void> _runAction(String successMsg, Future<void> Function() fn) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await fn();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(successMsg)));
      unawaited(_load());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('操作失败：$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editRolePermissions() async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    if (roomId == null || groupClient == null) return;
    const allPerms = <(String, String)>[
      ('sendMessages', '发送消息'),
      ('manageInvitations', '管理群邀请'),
      ('manageAnnouncements', '发布群公告'),
      ('pinMessages', '置顶消息'),
      ('removeMessages', '移除违规消息'),
      ('muteMembers', '禁言成员'),
      ('removeMembers', '移出成员'),
    ];
    final selected = <String>{'sendMessages', 'manageInvitations', 'pinMessages'};
    final confirmed = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('管理员权限策略'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (key, label) in allPerms)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: kImGreen,
                    title: Text(label),
                    value: selected.contains(key),
                    onChanged: (v) {
                      setDialogState(() {
                        if (v == true) {
                          selected.add(key);
                        } else {
                          selected.remove(key);
                        }
                      });
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(selected.toList()),
              child: const Text('保存策略'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == null || !mounted) return;
    await _runAction(
      '管理员权限策略已更新',
      () => groupClient.setRolePermissions(
        roomId: roomId,
        role: 'admin',
        permissions: confirmed,
      ),
    );
  }

  Future<void> _editAnnouncement() async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    if (roomId == null || groupClient == null) return;
    final controller = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('发布群公告'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(hintText: '输入公告内容（留空将清除公告）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('发布'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (submitted == null || !mounted) return;
    await _runAction(
      submitted.trim().isEmpty ? '已清除群公告' : '群公告已发布',
      () => groupClient.setGroupAnnouncement(roomId: roomId, body: submitted),
    );
  }

  Future<void> _uploadGroupAvatar() async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    final media = await ref.read(imMediaRemoteServiceProvider.future);
    if (roomId == null || groupClient == null || media == null) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    await _runAction('群头像已更新', () async {
      final rawBytes = await picked.readAsBytes();
      final encoded = encodeAvatarJpegs(rawBytes);
      final mediaId = await media.uploadGroupAvatar(
        roomId: roomId,
        bytes: encoded.jpeg256,
        thumbnail128Bytes: encoded.jpeg128,
        pixelWidth: 256,
        pixelHeight: 256,
      );
      await groupClient.setGroupAvatar(roomId: roomId, mediaId: mediaId);
      final cachedFile = await media.writeAvatarBytesToCache(
        cacheKey: 'group_${roomId.rawValue.toUpperCase()}_${mediaId.rawValue}',
        bytes: encoded.jpeg256,
      );
      ref
          .read(liveRuntimeProvider.notifier)
          .applyGroupAvatar(
            roomId,
            mediaId.rawValue,
            localFile: cachedFile,
          );
    });
  }

  Future<void> _addFriendToGroup() async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    if (roomId == null || groupClient == null) return;
    final existing = {for (final m in _members) m.userId.rawValue.toUpperCase()};
    final accepted = ref
        .read(relationshipsProvider)
        .values
        .where(
          (r) =>
              r.state == 'accepted' &&
              !existing.contains(r.targetUserId.rawValue.toUpperCase()),
        )
        .toList();
    if (accepted.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('没有可邀请的新好友')));
      return;
    }
    final presentations = ref.read(userPresentationCacheProvider);
    final chosen = await showModalBottomSheet<UserId>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                '选择好友加入群聊',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            for (final rel in accepted)
              ListTile(
                title: Text(
                  presentations[rel.targetUserId.rawValue.toUpperCase()]
                          ?.preferredName ??
                      '好友 ${rel.targetUserId.rawValue.substring(0, 6)}',
                ),
                onTap: () => Navigator.of(ctx).pop(rel.targetUserId),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await _runAction(
      '已邀请该好友加入群聊',
      () => groupClient.addMember(roomId: roomId, targetUserId: chosen),
    );
  }

  Future<void> _showMemberActions(
    LiveRoomMemberInfo member,
    String displayName,
  ) async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    if (roomId == null || groupClient == null) return;
    if (member.userId == _myUserId) return;
    final isOwner = _myRole == 'owner';
    final isAdmin = _myRole == 'admin';
    if (!isOwner && !isAdmin) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '管理 $displayName',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (isOwner && member.role != 'owner')
              ListTile(
                leading: const Icon(Icons.shield_outlined, color: kImGreen),
                title: Text(member.role == 'admin' ? '取消管理员' : '设为管理员'),
                onTap: () => Navigator.of(ctx).pop(
                  member.role == 'admin' ? 'demote' : 'promote',
                ),
              ),
            ListTile(
              leading: const Icon(Icons.volume_off_outlined, color: Colors.orange),
              title: const Text('禁言 1 小时'),
              onTap: () => Navigator.of(ctx).pop('mute'),
            ),
            ListTile(
              leading: const Icon(
                Icons.person_remove_outlined,
                color: Colors.redAccent,
              ),
              title: const Text('移出群聊'),
              onTap: () => Navigator.of(ctx).pop('kick'),
            ),
            if (isOwner && member.role != 'owner')
              ListTile(
                leading: const Icon(
                  Icons.swap_horiz_rounded,
                  color: Colors.deepOrange,
                ),
                title: const Text('转让群主给该成员'),
                onTap: () => Navigator.of(ctx).pop('transfer'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'promote':
        await _runAction(
          '已设为管理员',
          () => groupClient.changeMemberRole(
            roomId: roomId,
            targetUserId: member.userId,
            role: 'admin',
          ),
        );
      case 'demote':
        await _runAction(
          '已取消管理员',
          () => groupClient.changeMemberRole(
            roomId: roomId,
            targetUserId: member.userId,
            role: 'member',
          ),
        );
      case 'mute':
        await _runAction(
          '已禁言 1 小时',
          () => groupClient.muteMember(
            roomId: roomId,
            targetUserId: member.userId,
          ),
        );
      case 'kick':
        await _runAction(
          '已将该成员移出群聊',
          () => groupClient.removeMemberByModerator(
            roomId: roomId,
            targetUserId: member.userId,
          ),
        );
      case 'transfer':
        await _runAction(
          '已转让群主',
          () => groupClient.transferOwnership(
            roomId: roomId,
            targetUserId: member.userId,
          ),
        );
    }
  }

  Future<void> _confirmLeaveOrDissolve({required bool dissolve}) async {
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);
    if (roomId == null || groupClient == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(dissolve ? '解散群聊？' : '退出群聊？'),
        content: Text(
          dissolve
              ? '解散后所有成员将无法继续发送消息，此操作不可撤销。'
              : '退出后将不再接收该群的新消息。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              dissolve ? '确认解散' : '确认退出',
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _runAction(
      dissolve ? '群聊已解散' : '已退出群聊',
      () => dissolve
          ? groupClient.dissolveGroup(roomId)
          : groupClient.leaveGroup(roomId),
    );
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final presentations = ref.watch(userPresentationCacheProvider);
    final isOwner = _myRole == 'owner';
    final isAdmin = _myRole == 'admin';
    final canManage = isOwner || isAdmin;
    final roomId = _roomId;
    final groupClient = ref.read(imGroupOperationClientProvider);

    return Scaffold(
      key: const Key('group-management-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: Text('${widget.roomTitle} · 群聊管理'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kImGreen))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (canManage) ...[
                  IosAlignedCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(
                            Icons.campaign_outlined,
                            color: kImGreen,
                          ),
                          title: const Text('群公告'),
                          subtitle: const Text('发布或清除群内公告'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _busy ? null : _editAnnouncement,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(
                            Icons.image_outlined,
                            color: kImGreen,
                          ),
                          title: const Text('更换群头像'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _busy ? null : _uploadGroupAvatar,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(
                            Icons.person_add_outlined,
                            color: kImGreen,
                          ),
                          title: const Text('邀请好友加入群聊'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _busy ? null : _addFriendToGroup,
                        ),
                        if (isOwner) ...[
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          ListTile(
                            leading: const Icon(
                              Icons.tune_rounded,
                              color: kImGreen,
                            ),
                            title: const Text('管理员权限策略'),
                            subtitle: const Text('细粒度配置管理员可执行的操作'),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _busy ? null : _editRolePermissions,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                IosAlignedCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '群邀请链接',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: kImInk,
                              ),
                            ),
                          ),
                          if (canManage && roomId != null && groupClient != null)
                            TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _runAction(
                                      '已生成新群邀请码',
                                      () => groupClient.createInvite(
                                        roomId: roomId,
                                      ),
                                    ),
                              icon: const Icon(Icons.add_link_rounded, size: 18),
                              label: const Text('生成'),
                            ),
                        ],
                      ),
                      if (_invites.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '暂无有效群邀请码',
                            style: TextStyle(fontSize: 12, color: kImMuted),
                          ),
                        )
                      else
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
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: '复制',
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 18,
                                    color: kImGreen,
                                  ),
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
                                ),
                                if (canManage &&
                                    roomId != null &&
                                    groupClient != null)
                                  IconButton(
                                    tooltip: '撤销',
                                    icon: const Icon(
                                      Icons.link_off_rounded,
                                      size: 18,
                                      color: Colors.redAccent,
                                    ),
                                    onPressed: _busy
                                        ? null
                                        : () => _runAction(
                                            '已撤销该邀请码',
                                            () => groupClient.revokeInvite(
                                              roomId: roomId,
                                              inviteId: inv.inviteId,
                                            ),
                                          ),
                                  ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (canManage && _joinRequests.isNotEmpty) ...[
                  IosAlignedCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '待审批入群申请 (${_joinRequests.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: kImInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final req in _joinRequests)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              presentations[req.applicantUserId.rawValue
                                          .toUpperCase()]
                                      ?.preferredName ??
                                  '用户 ${req.applicantUserId.rawValue.substring(0, 6)}',
                            ),
                            subtitle: req.note != null && req.note!.isNotEmpty
                                ? Text(
                                    req.note!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: _busy || roomId == null || groupClient == null
                                      ? null
                                      : () => _runAction(
                                          '已拒绝入群申请',
                                          () => groupClient.decideJoinRequest(
                                            roomId: roomId,
                                            requestId: req.requestId,
                                            approve: false,
                                          ),
                                        ),
                                  child: const Text(
                                    '拒绝',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: kImGreen,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: _busy || roomId == null || groupClient == null
                                      ? null
                                      : () => _runAction(
                                          '已通过入群申请',
                                          () => groupClient.decideJoinRequest(
                                            roomId: roomId,
                                            requestId: req.requestId,
                                            approve: true,
                                          ),
                                        ),
                                  child: const Text('同意'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                IosAlignedCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '群成员 (${_members.length})${canManage ? ' · 点击成员管理' : ''}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: kImInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final m in _members) ...[
                        Builder(
                          builder: (context) {
                            final name =
                                presentations[m.userId.rawValue.toUpperCase()]
                                    ?.preferredName ??
                                '成员 ${m.userId.rawValue.substring(0, 6)}';
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: UserAvatar(
                                name: name,
                                userId: m.userId.rawValue,
                              ),
                              title: Text(name),
                              trailing: Text(
                                m.role == 'owner'
                                    ? '群主'
                                    : (m.role == 'admin' ? '管理员' : '成员'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: kImMuted,
                                ),
                              ),
                              onTap: canManage && m.userId != _myUserId
                                  ? () => _showMemberActions(m, name)
                                  : null,
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                IosAlignedCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      if (!isOwner)
                        ListTile(
                          leading: const Icon(
                            Icons.exit_to_app_rounded,
                            color: Colors.redAccent,
                          ),
                          title: const Text(
                            '退出群聊',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                          onTap: _busy
                              ? null
                              : () => _confirmLeaveOrDissolve(dissolve: false),
                        ),
                      if (isOwner)
                        ListTile(
                          leading: const Icon(
                            Icons.delete_forever_outlined,
                            color: Colors.redAccent,
                          ),
                          title: const Text(
                            '解散群聊',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                          onTap: _busy
                              ? null
                              : () => _confirmLeaveOrDissolve(dissolve: true),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
