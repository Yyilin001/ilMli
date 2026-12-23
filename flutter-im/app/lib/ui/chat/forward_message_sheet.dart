import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../../state/resources.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Bottom sheet allowing the user to forward [message] to one or more live conversations.
Future<void> showForwardMessageSheet(
  BuildContext context,
  WidgetRef ref,
  ChatMessage message,
) async {
  final engine = ref.read(engineProvider);
  final targets = List<Conversation>.generate(
    engine.conversationCount,
    engine.conversationAt,
  );
  if (targets.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('暂无可转发的目标会话')),
    );
    return;
  }
  final selectedIds = <int>{};
  final chosen = await showModalBottomSheet<List<Conversation>>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 16, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '转发给（可多选）',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: kImInk,
                        ),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: kImGreen,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: selectedIds.isEmpty
                          ? null
                          : () => Navigator.of(ctx).pop([
                              for (final c in targets)
                                if (selectedIds.contains(c.id)) c,
                            ]),
                      child: Text('发送 (${selectedIds.length})'),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: targets.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, indent: 20, endIndent: 20),
                  itemBuilder: (_, index) {
                    final conv = targets[index];
                    final checked = selectedIds.contains(conv.id);
                    return CheckboxListTile(
                      value: checked,
                      activeColor: kImGreen,
                      secondary: UserAvatar(
                        name: conv.displayName,
                        slotId: conv.id,
                        isGroup: conv.isGroup,
                      ),
                      title: Text(
                        conv.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onChanged: (v) {
                        setSheetState(() {
                          if (v == true) {
                            selectedIds.add(conv.id);
                          } else {
                            selectedIds.remove(conv.id);
                          }
                        });
                      },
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
  if (chosen == null || chosen.isEmpty || !context.mounted) return;
  final runtime = ref.read(liveRuntimeProvider.notifier);
  final settings = ref.read(imAccountSettingsClientProvider);
  final srcRoomId = runtime.roomIdForSlot(message.conversationId);
  final targetRoomIds = <RoomId>[
    for (final target in chosen) ?runtime.roomIdForSlot(target.id),
  ];
  var serverForwarded = false;
  if (settings != null &&
      srcRoomId != null &&
      targetRoomIds.length == chosen.length) {
    try {
      await settings.forwardMessages(
        sources: [(roomId: srcRoomId, messageId: MessageId(message.id))],
        targetRoomIds: targetRoomIds,
      );
      serverForwarded = true;
    } catch (_) {
      serverForwarded = false;
    }
  }
  if (!serverForwarded) {
    final forwardedText = switch (message.type) {
      MessageType.text => message.text,
      MessageType.image => '[转发图片] ${message.text.isEmpty ? '图片消息' : message.text}',
      MessageType.video => '[转发视频] ${message.text.isEmpty ? '视频消息' : message.text}',
      MessageType.voice => '[转发语音] ${message.text.isEmpty ? '语音消息' : message.text}',
      MessageType.file => '[转发文件] ${message.file?.displayName ?? message.text}',
    };
    for (final target in chosen) {
      await runtime.sendText(target.id, forwardedText);
    }
  }
  if (context.mounted) {
    final summary = chosen.length == 1
        ? '已转发给 ${chosen.first.displayName}'
        : '已转发给 ${chosen.length} 个会话';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(summary)));
  }
}
