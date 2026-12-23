import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../settings/personal_qr_card.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/qr_scanner_page.dart';
import '../shared/user_avatar.dart';

/// Add-Friend & Unified QR/Invite page aligned with redesigned iOS `AddFriendView.swift`,
/// styled in `flutter-im`'s own teal/sage palette.
class AddFriendPage extends ConsumerStatefulWidget {
  const AddFriendPage({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<AddFriendPage> createState() => _AddFriendPageState();
}

class _AddFriendPageState extends ConsumerState<AddFriendPage> {
  final TextEditingController _queryController = TextEditingController();
  bool _searching = false;
  bool _submittingAction = false;
  PublicIdentity? _resolved;
  GroupInvitePreviewInfo? _invitePreview;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    final init = widget.initialQuery?.trim();
    if (init != null && init.isNotEmpty) {
      _queryController.text = init;
      Future.microtask(_search);
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final raw = _queryController.text.trim();
    if (raw.isEmpty) return;

    // Support direct paste of `iim://add-friend?...` or 43-char group invite secret.
    final qr = ImQrCodePayload.parse(raw);
    if (qr is GroupInviteQrPayload) {
      final groupClient = ref.read(imGroupOperationClientProvider);
      if (groupClient == null) {
        setState(() {
          _resolved = null;
          _invitePreview = null;
          _statusMessage = '已识别群聊邀请码（${qr.rawValue.length} 字符），请先登录服务端';
        });
        return;
      }
      setState(() {
        _searching = true;
        _resolved = null;
        _invitePreview = null;
        _statusMessage = null;
      });
      try {
        final preview = await groupClient.previewInvite(qr.rawValue);
        if (!mounted) return;
        setState(() => _invitePreview = preview);
      } catch (e) {
        if (!mounted) return;
        setState(() => _statusMessage = '解析群邀请失败：$e');
      } finally {
        if (mounted) setState(() => _searching = false);
      }
      return;
    }

    final targetRaw = qr is AddFriendQrPayload ? qr.handle : raw;
    final handle = PublicHandle.tryParse(targetRaw);
    if (handle == null) {
      setState(() {
        _resolved = null;
        _invitePreview = null;
        _statusMessage = '请输入合法的公开 ID（3–32 位字母、数字或下划线）';
      });
      return;
    }

    final api = ref.read(imAccountApiClientProvider);
    if (api == null) {
      setState(() {
        _resolved = null;
        _invitePreview = null;
        _statusMessage = '当前未连接到真实服务端';
      });
      return;
    }

    setState(() {
      _searching = true;
      _statusMessage = null;
      _resolved = null;
      _invitePreview = null;
    });
    try {
      final identity = await api.resolvePublicHandle(handle);
      if (!mounted) return;
      setState(() {
        _resolved = identity;
        _statusMessage = identity == null ? '未找到公开账号 ${handle.displayHandle}' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _statusMessage = '查找失败：$error');
    } finally {
      if (mounted) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _sendFriendRequest() async {
    final target = _resolved;
    final social = ref.read(imSocialOperationClientProvider);
    if (target == null || social == null || _submittingAction) return;
    setState(() {
      _submittingAction = true;
      _statusMessage = null;
    });
    try {
      await social.sendFriendRequest(target.userId);
      final myUserId = ref
          .read(imSessionControllerProvider)
          .state
          .session
          ?.identity
          .userId;
      ref
          .read(liveRuntimeProvider.notifier)
          .applyLocalRelationshipState(
            target.userId,
            state: 'pending',
            requestedByUserId: myUserId,
          );
      if (!mounted) return;
      setState(() => _statusMessage = '已向 ${target.displayName} 发送好友申请');
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '发送好友申请失败：$e');
    } finally {
      if (mounted) setState(() => _submittingAction = false);
    }
  }

  Future<void> _startDirectChat() async {
    final target = _resolved;
    if (target == null || _submittingAction) return;
    setState(() {
      _submittingAction = true;
      _statusMessage = null;
    });
    try {
      await ref
          .read(liveRuntimeProvider.notifier)
          .openDirectRoomAndSelect(target.userId);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = '发起私聊失败：$e');
    } finally {
      if (mounted) setState(() => _submittingAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.read(imSessionControllerProvider).state.session;
    final myHandle = session?.identity.handle.displayHandle ?? '@im_user';
    final myName = session?.identity.displayName ?? '我';

    return Scaffold(
      key: const Key('add-friend-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('添加好友'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        actions: [
          IconButton(
            key: const Key('add-friend-scan-btn'),
            tooltip: '扫一扫',
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () async {
              final scanned = await Navigator.of(context).push<String>(
                MaterialPageRoute<String>(
                  builder: (_) => const QrScannerPage(),
                ),
              );
              if (scanned != null && scanned.isNotEmpty && mounted) {
                _queryController.text = scanned;
                unawaited(_search());
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          IosAlignedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: kImGreen.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.person_add_alt_1_rounded,
                        color: kImGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '通过公开账号查找',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: kImInk,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            '输入对方完整公开 ID（如 @alice）或粘贴 iim:// 链接',
                            style: TextStyle(fontSize: 12, color: kImMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: kImBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: TextField(
                          key: const Key('add-friend-input'),
                          controller: _queryController,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => unawaited(_search()),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(
                              Icons.alternate_email_rounded,
                              size: 18,
                              color: kImMuted,
                            ),
                            hintText: '搜索公开账号',
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('add-friend-search-btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: kImGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(74, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _searching ? null : _search,
                      child: _searching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('查找'),
                    ),
                  ],
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusMessage!,
                    key: const Key('add-friend-status'),
                    style: const TextStyle(fontSize: 12, color: kImMuted),
                  ),
                ],
                if (_resolved != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kImBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            UserAvatar(
                              name: _resolved!.displayName,
                              userId: _resolved!.userId.rawValue,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _resolved!.displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: kImInk,
                                    ),
                                  ),
                                  Text(
                                    _resolved!.handle.displayHandle,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: kImMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonal(
                                key: const Key('add-friend-send-request-btn'),
                                onPressed: _submittingAction ? null : _sendFriendRequest,
                                child: const Text('加为好友'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                key: const Key('add-friend-start-chat-btn'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: kImGreen,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: _submittingAction ? null : _startDirectChat,
                                child: const Text('发消息'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (_invitePreview != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kImBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: kImGreen,
                          foregroundColor: Colors.white,
                          child: Icon(Icons.groups_rounded),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _invitePreview!.roomTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: kImInk,
                                ),
                              ),
                              Text(
                                _invitePreview!.isAlreadyMember
                                    ? '你已在该群聊中'
                                    : (_invitePreview!.requestState != null
                                          ? '申请状态：${_invitePreview!.requestState}'
                                          : '有效群聊邀请'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: kImMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!_invitePreview!.isAlreadyMember &&
                            _invitePreview!.requestState == null)
                          FilledButton(
                            key: const Key('submit-group-join-request-btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: kImGreen,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _submittingAction
                                ? null
                                : () async {
                                    final groupClient = ref.read(
                                      imGroupOperationClientProvider,
                                    );
                                    if (groupClient == null) return;
                                    final preview = _invitePreview!;
                                    setState(() => _submittingAction = true);
                                    try {
                                      await groupClient.submitJoinRequest(
                                        roomId: preview.roomId,
                                        inviteId: preview.inviteId,
                                        token: _queryController.text.trim(),
                                      );
                                      if (!mounted) return;
                                      setState(
                                        () => _statusMessage = '入群申请已提交，等待管理员审批',
                                      );
                                    } catch (e) {
                                      if (!mounted) return;
                                      setState(
                                        () => _statusMessage = '提交入群申请失败：$e',
                                      );
                                    } finally {
                                      if (mounted) {
                                        setState(() => _submittingAction = false);
                                      }
                                    }
                                  },
                            child: const Text('申请加入'),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          IosAlignedCard(
            child: Row(
              children: [
                const Icon(Icons.qr_code_2_rounded, color: kImGreen, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '我的公开账号',
                        style: TextStyle(fontSize: 12, color: kImMuted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        myHandle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: kImInk,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () {
                    unawaited(Clipboard.setData(ClipboardData(text: myHandle)));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已复制公开账号')),
                    );
                  },
                  child: const Text('复制'),
                ),
                IconButton(
                  tooltip: '我的二维码名片',
                  onPressed: () => unawaited(
                    showPersonalQrCardSheet(
                      context,
                      displayName: myName,
                      handle: myHandle,
                    ),
                  ),
                  icon: const Icon(Icons.qr_code_rounded, color: kImGreen),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const IosAlignedCard(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.search_rounded, color: kImGreen),
                  title: Text(
                    '精确匹配公开 ID',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '支持带或不带 @ 前缀输入，不区分大小写。',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.verified_user_outlined, color: kImGreen),
                  title: Text(
                    '隐私保护边界',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '仅当对方开启「允许被添加好友」时，才可被查找到并接收申请。',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
