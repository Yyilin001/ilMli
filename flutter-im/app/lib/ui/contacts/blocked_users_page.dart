import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Centralized blocked users list backed by `blockedUserIdsProvider` and
/// `ImSocialOperationClient.unblockUser`.
class BlockedUsersPage extends ConsumerStatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  ConsumerState<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends ConsumerState<BlockedUsersPage> {
  final Set<String> _busy = <String>{};

  Future<void> _unblock(String userIdRaw) async {
    final social = ref.read(imSocialOperationClientProvider);
    if (social == null || _busy.contains(userIdRaw)) return;
    setState(() => _busy.add(userIdRaw));
    try {
      await social.unblockUser(UserId(userIdRaw));
      ref
          .read(liveRuntimeProvider.notifier)
          .applyLocalUserBlock(UserId(userIdRaw), isBlocked: false);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已移出黑名单')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('解除拉黑失败：$e')));
    } finally {
      if (mounted) setState(() => _busy.remove(userIdRaw));
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = ref.watch(blockedUserIdsProvider).toList()..sort();
    final presentations = ref.watch(userPresentationCacheProvider);

    return Scaffold(
      key: const Key('blocked-users-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('黑名单'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: blocked.isEmpty
          ? const Center(
              child: Text(
                '暂无已拉黑的用户',
                style: TextStyle(fontSize: 14, color: kImMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: blocked.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final uid = blocked[index];
                final name =
                    presentations[uid]?.preferredName ??
                    '用户 ${uid.length >= 6 ? uid.substring(0, 6) : uid}';
                return IosAlignedCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: UserAvatar(
                      name: name,
                      userId: uid,
                    ),
                    title: Text(name),
                    trailing: TextButton(
                      onPressed: _busy.contains(uid)
                          ? null
                          : () => unawaited(_unblock(uid)),
                      child: const Text('移出黑名单'),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
