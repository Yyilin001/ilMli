import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';

/// Real `发起群聊` page backed by `ImGroupOperationClient.createGroup`.
class CreateGroupPage extends ConsumerStatefulWidget {
  const CreateGroupPage({super.key});

  @override
  ConsumerState<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends ConsumerState<CreateGroupPage> {
  final TextEditingController _titleController = TextEditingController();
  final Set<String> _selectedUserIds = <String>{};
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty || _creating) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final members = [for (final id in _selectedUserIds) UserId(id)];
      await ref
          .read(liveRuntimeProvider.notifier)
          .createGroupAndSelect(title: title, memberUserIds: members);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '创建群聊失败：$e');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final runtime = ref.read(liveRuntimeProvider.notifier);
    final peerMap = runtime.service?.directPeerUserIds ?? const <String, UserId>{};
    final presentations = ref.watch(userPresentationCacheProvider);
    final candidates = <String, UserId>{
      for (final u in peerMap.values) u.rawValue.toUpperCase(): u,
      for (final r in ref.watch(relationshipsProvider).values)
        if (r.state == 'accepted')
          r.targetUserId.rawValue.toUpperCase(): r.targetUserId,
    };

    return Scaffold(
      key: const Key('create-group-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('发起群聊'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const Key('create-group-submit-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: kImGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: _creating ? null : _submit,
              child: _creating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('创建'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          IosAlignedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '群聊名称',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kImInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('create-group-title-input'),
                  controller: _titleController,
                  decoration: InputDecoration(
                    hintText: '输入群聊名称',
                    filled: true,
                    fillColor: kImBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(fontSize: 12, color: Colors.red),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '选择初始成员（已选 ${_selectedUserIds.length} 人）',
              style: const TextStyle(fontSize: 12, color: kImMuted),
            ),
          ),
          if (candidates.isEmpty)
            const IosAlignedCard(
              child: Text(
                '暂无可选联系人，也可以直接创建仅包含自己的群聊后再邀请成员。',
                style: TextStyle(fontSize: 13, color: kImMuted),
              ),
            )
          else
            IosAlignedCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final entry in candidates.entries)
                    CheckboxListTile(
                      value: _selectedUserIds.contains(entry.key),
                      activeColor: kImGreen,
                      title: Text(
                        presentations[entry.key]?.preferredName ??
                            '联系人 ${entry.key.substring(0, 6)}',
                      ),
                      onChanged: (checked) {
                        setState(() {
                          if (checked == true) {
                            _selectedUserIds.add(entry.key);
                          } else {
                            _selectedUserIds.remove(entry.key);
                          }
                        });
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
