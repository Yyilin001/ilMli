import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/models.dart';
import '../../state/live_runtime.dart';
import '../../state/resources.dart';
import '../../state/selection.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';
import 'create_group_page.dart';

/// Full-screen "My Groups" directory page aligned with iOS `GroupDirectoryView`.
class MyGroupsPage extends ConsumerStatefulWidget {
  const MyGroupsPage({super.key});

  @override
  ConsumerState<MyGroupsPage> createState() => _MyGroupsPageState();
}

class _MyGroupsPageState extends ConsumerState<MyGroupsPage> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openGroup(int slotId) {
    ref
        .read(pendingChatNavigationProvider.notifier)
        .navigateTo(slotId: slotId, openRoute: true);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(liveDirectoryRevisionProvider);
    final engine = ref.watch(engineProvider);
    final query = _searchController.text.trim().toLowerCase();
    final groups = <Conversation>[];
    for (var i = 0; i < engine.conversationCount; i++) {
      final conv = engine.conversationAt(i);
      if (!conv.isGroup) continue;
      if (query.isNotEmpty &&
          !conv.displayName.toLowerCase().contains(query)) {
        continue;
      }
      groups.add(conv);
    }

    return Scaffold(
      key: const Key('my-groups-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: Text('我的群组 (${groups.length})'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        actions: [
          IconButton(
            tooltip: '发起群聊',
            icon: const Icon(Icons.group_add_rounded, color: kImGreen),
            onPressed: () {
              unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CreateGroupPage(),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: kImBg,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded, size: 18, color: kImMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 15, color: kImInk),
                      decoration: const InputDecoration(
                        hintText: '搜索群聊名称',
                        hintStyle: TextStyle(fontSize: 15, color: kImMuted),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      child: const Icon(
                        Icons.cancel_rounded,
                        size: 18,
                        color: kImMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: groups.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.groups_rounded,
                          size: 48,
                          color: kImMuted.withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          query.isNotEmpty ? '未找到匹配的群组' : '暂未加入任何群组',
                          style: const TextStyle(fontSize: 14, color: kImMuted),
                        ),
                        if (query.isEmpty) ...[
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: kImGreen,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () {
                              unawaited(
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const CreateGroupPage(),
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.group_add_rounded, size: 18),
                            label: const Text('发起群聊'),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      IosAlignedCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < groups.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  indent: 72,
                                  endIndent: 16,
                                ),
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                leading: UserAvatar(
                                  name: groups[i].displayName,
                                  slotId: groups[i].id,
                                  isGroup: true,
                                  radius: 22,
                                ),
                                title: Text(
                                  groups[i].displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: kImInk,
                                  ),
                                ),
                                subtitle: groups[i].preview.isNotEmpty
                                    ? Text(
                                        groups[i].preview,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: kImMuted,
                                        ),
                                      )
                                    : null,
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: kImMuted,
                                ),
                                onTap: () => _openGroup(groups[i].id),
                              ),
                            ],
                          ],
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
