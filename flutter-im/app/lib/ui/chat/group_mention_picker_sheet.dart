import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Bottom sheet allowing the user to pick a group member to `@mention`.
Future<({UserId userId, String displayName})?> showGroupMentionPickerSheet(
  BuildContext context,
  WidgetRef ref, {
  required int slotId,
}) async {
  final members = await ref
      .read(liveRuntimeProvider.notifier)
      .listRoomMembers(slotId);
  if (!context.mounted) return null;
  if (members.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('暂无可提及的群成员')));
    return null;
  }
  final presentations = ref.read(userPresentationCacheProvider);
  final myId = ref
      .read(imSessionControllerProvider)
      .state
      .session
      ?.identity
      .userId;
  final candidates = members.where((m) => m.userId != myId).toList();
  return showModalBottomSheet<({UserId userId, String displayName})>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                '选择要 @ 提及的成员',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: kImInk,
                ),
              ),
            ),
            for (final m in candidates) ...[
              Builder(
                builder: (_) {
                  final name =
                      presentations[m.userId.rawValue.toUpperCase()]
                          ?.preferredName ??
                      '成员 ${m.userId.rawValue.substring(0, 6)}';
                  return ListTile(
                    leading: UserAvatar(
                      name: name,
                      userId: m.userId.rawValue,
                    ),
                    title: Text(name),
                    onTap: () => Navigator.of(
                      ctx,
                    ).pop((userId: m.userId, displayName: name)),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
