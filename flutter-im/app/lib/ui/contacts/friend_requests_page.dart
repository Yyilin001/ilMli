import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';
import 'add_friend_page.dart';

/// Real `新的朋友` friend-requests page backed by `relationshipsProvider` and
/// `ImSocialOperationClient` (`acceptFriendRequest` / `rejectFriendRequest`).
class FriendRequestsPage extends ConsumerStatefulWidget {
  const FriendRequestsPage({super.key});

  @override
  ConsumerState<FriendRequestsPage> createState() => _FriendRequestsPageState();
}

class _FriendRequestsPageState extends ConsumerState<FriendRequestsPage> {
  final Set<String> _busyIds = <String>{};

  Future<void> _respond(UserId targetUserId, {required bool accept}) async {
    final social = ref.read(imSocialOperationClientProvider);
    if (social == null) return;
    final key = targetUserId.rawValue.toUpperCase();
    setState(() => _busyIds.add(key));
    try {
      if (accept) {
        await social.acceptFriendRequest(targetUserId);
      } else {
        await social.rejectFriendRequest(targetUserId);
      }
      ref
          .read(liveRuntimeProvider.notifier)
          .applyLocalRelationshipState(
            targetUserId,
            state: accept ? 'accepted' : 'none',
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept ? '已同意好友申请' : '已拒绝好友申请')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('处理失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUserId = ref
        .read(imSessionControllerProvider)
        .state
        .session
        ?.identity
        .userId;
    final relationships = ref.watch(relationshipsProvider).values.toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    final pending = relationships.where((r) => r.state == 'pending').toList();
    final incoming = pending
        .where((r) => myUserId == null || r.requestedByUserId != myUserId)
        .toList();
    final outgoing = pending
        .where((r) => myUserId != null && r.requestedByUserId == myUserId)
        .toList();
    final presentations = ref.watch(userPresentationCacheProvider);

    Widget buildRequestCard(LiveRelationshipRecord item, {required bool isOutgoing}) {
      final key = item.targetUserId.rawValue.toUpperCase();
      final profile = presentations[key];
      final name =
          profile?.preferredName ??
          '用户 ${item.targetUserId.rawValue.substring(0, 6)}';
      final busy = _busyIds.contains(key);

      return IosAlignedCard(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        child: Row(
          children: [
            UserAvatar(
              name: name,
              userId: item.targetUserId.rawValue,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: kImInk,
                    ),
                  ),
                  Text(
                    isOutgoing ? '等待对方验证' : '请求添加你为好友',
                    style: const TextStyle(
                      fontSize: 12,
                      color: kImMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (isOutgoing)
              const Text(
                '已发送',
                style: TextStyle(fontSize: 12, color: kImMuted),
              )
            else ...[
              TextButton(
                onPressed: busy
                    ? null
                    : () => _respond(item.targetUserId, accept: false),
                child: const Text('拒绝'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: kImGreen,
                  foregroundColor: Colors.white,
                ),
                onPressed: busy
                    ? null
                    : () => _respond(item.targetUserId, accept: true),
                child: const Text('同意'),
              ),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      key: const Key('friend-requests-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('新的朋友'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        actions: [
          TextButton(
            onPressed: () {
              unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AddFriendPage(),
                  ),
                ),
              );
            },
            child: const Text('添加好友'),
          ),
        ],
      ),
      body: pending.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_add_disabled_rounded,
                    size: 48,
                    color: kImMuted.withValues(alpha: 0.45),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '暂无待处理的好友申请',
                    style: TextStyle(fontSize: 14, color: kImMuted),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (incoming.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      '收到的申请 (${incoming.length})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFE97A2E),
                      ),
                    ),
                  ),
                  for (final item in incoming) ...[
                    buildRequestCard(item, isOutgoing: false),
                    const SizedBox(height: 10),
                  ],
                ],
                if (outgoing.isNotEmpty) ...[
                  if (incoming.isNotEmpty) const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text(
                      '已发出的申请 (${outgoing.length})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: kImMuted,
                      ),
                    ),
                  ),
                  for (final item in outgoing) ...[
                    buildRequestCard(item, isOutgoing: true),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
    );
  }
}
