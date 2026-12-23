import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Bottom sheet displaying members who have read a specific message
/// (`ListReadReceiptReaders`).
Future<void> showReadReceiptReadersSheet(
  BuildContext context,
  WidgetRef ref, {
  required int slotId,
  required MessageId messageId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ReadReceiptReadersSheetBody(
      slotId: slotId,
      messageId: messageId,
    ),
  );
}

class _ReadReceiptReadersSheetBody extends ConsumerStatefulWidget {
  const _ReadReceiptReadersSheetBody({
    required this.slotId,
    required this.messageId,
  });

  final int slotId;
  final MessageId messageId;

  @override
  ConsumerState<_ReadReceiptReadersSheetBody> createState() =>
      _ReadReceiptReadersSheetBodyState();
}

class _ReadReceiptReadersSheetBodyState
    extends ConsumerState<_ReadReceiptReadersSheetBody> {
  bool _loading = true;
  List<UserId> _readers = const <UserId>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final readers = await ref
        .read(liveRuntimeProvider.notifier)
        .listReadReceiptReaders(widget.slotId, widget.messageId);
    if (!mounted) return;
    setState(() {
      _readers = readers;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final presentations = ref.watch(userPresentationCacheProvider);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '消息已读成员 (${_readers.length})',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: kImInk,
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_readers.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    '暂无成员已读记录',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: kImMuted),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final uid in _readers)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: UserAvatar(
                            name:
                                presentations[uid.rawValue.toUpperCase()]
                                    ?.preferredName ??
                                uid.rawValue,
                            userId: uid.rawValue,
                          ),
                          title: Text(
                            presentations[uid.rawValue.toUpperCase()]
                                    ?.preferredName ??
                                '成员 ${uid.rawValue.substring(0, 6)}',
                          ),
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
