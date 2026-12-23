import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:file_selector/file_selector.dart' show openFile;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_chat_list/im_chat_list.dart';
import 'package:im_client_kit/im_client_kit.dart'
    show
        AccountStickerSummary,
        ImAccountSettingsClient,
        MediaCacheTier,
        ProfileViewContext,
        ProfileViewLookupKey;
import 'package:im_core/im_core.dart'
    show CallKind, MediaId, MessageId, RoomId, UserId;
import 'package:im_progressive_reveal/im_progressive_reveal.dart';
import 'package:im_thumbhash/im_thumbhash.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus, XFile;

import '../state/im_providers.dart';
import '../state/photo_library.dart';
import '../state/recent_searches.dart';
import '../core/conversation_store.dart' show ConversationRowState;
import '../core/models.dart';
import '../core/profiles.dart' show MyProfile;
import '../state/live_runtime.dart';
import '../state/protocol_bridge.dart';
import 'chat/forward_message_sheet.dart';
import 'chat/global_message_search_page.dart';
import 'chat/group_mention_picker_sheet.dart';
import 'chat/read_receipt_readers_sheet.dart';
import 'chat/room_resources_page.dart';
import 'chat/video_file_bubbles.dart';
import 'chat/voice_message_bubble.dart';
import 'contacts/add_friend_page.dart';
import 'contacts/friend_requests_page.dart';
import 'groups/create_group_page.dart';
import 'groups/group_management_page.dart';
import 'groups/group_members_sheet.dart';
import 'groups/my_groups_page.dart';
import 'settings/live_account_cards.dart';
import 'settings/live_profile_edit_page.dart';
import 'settings/personal_qr_card.dart';
import 'settings/server_account_page.dart';
import 'shared/qr_scanner_page.dart';
import 'shared/user_avatar.dart';

part 'chat/mobile_workspace.dart';
part 'chat/conversation_pane.dart';
part 'chat/chat_pane.dart';
part 'chat/message_bubble.dart';
part 'chat/message_timeline.dart';
part 'chat/chat_settings_page.dart';
part 'chat/context_menus.dart';
part 'chat/image_message.dart';
part 'chat/message_entrance.dart';
part 'contacts/directory_search.dart';
part 'contacts/people_pages.dart';
part 'contacts/contact_details.dart';
part 'settings/app_settings_page.dart';

const ink = Color(0xFF183D32);
const green = Color(0xFF19846A);
const muted = Color(0xFF82928B);
const line = Color(0xFFE7ECE9);
const mint = Color(0xFFEDF6F0);

bool _usesMobileWorkspace(double width) =>
    defaultTargetPlatform == TargetPlatform.iOS || width < 900;

String number(num value) => value.round().toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
  (m) => '${m[1]},',
);
String clockLabel(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

class Workspace extends ConsumerStatefulWidget {
  const Workspace({super.key});
  @override
  ConsumerState<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends ConsumerState<Workspace> {
  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_composePhoto(context, ref));
      });
    }
    // Bootstrap once outside widget build. Live messages themselves are never deferred.
    Future.microtask(() {
      if (mounted) unawaited(ref.read(liveRuntimeProvider.notifier).start());
    });
    ref.listenManual(pendingChatNavigationProvider, (_, target) {
      if (target == null || !target.openRoute || !mounted) return;
      if (!_usesMobileWorkspace(MediaQuery.sizeOf(context).width)) {
        _openDesktop(target.slotId);
      }
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _usesMobileWorkspace(constraints.maxWidth)
        ? const _MobileWorkspace()
        : _desktop(),
  );

  final _visited = {WorkspaceSection.messages};
  int _desktopLastId = 0;

  void _selectDesktop(WorkspaceSection section) {
    final id = ref.read(selectedConversationProvider);
    if (section != WorkspaceSection.messages && id != null) {
      _desktopLastId = id;
      ref.read(selectedConversationProvider.notifier).select(null);
    } else if (section == WorkspaceSection.messages && id == null) {
      ref.read(selectedConversationProvider.notifier).select(_desktopLastId);
    }
    ref.read(workspaceSectionProvider.notifier).select(section);
  }

  void _openDesktop(int id) {
    _desktopLastId = id;
    ref.read(selectedConversationProvider.notifier).select(id);
    ref
        .read(workspaceSectionProvider.notifier)
        .select(WorkspaceSection.messages);
  }

  Widget _desktop() => Consumer(
    builder: (context, ref, _) {
      final section = ref.watch(workspaceSectionProvider);
      _visited.add(section);
      return Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Row(
                children: [
                  _Rail(
                    selected: section,
                    onSelect: _selectDesktop,
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        const SizedBox(height: 16),
                        Consumer(
                          builder: (_, ref, _) {
                            final live = ref.watch(liveRuntimeProvider);
                            if (live.error != null) {
                              return MaterialBanner(
                                content: Text('同步异常：${live.error}'),
                                actions: [
                                  TextButton(
                                    onPressed: ref
                                        .read(liveRuntimeProvider.notifier)
                                        .retrySync,
                                    child: const Text('重试'),
                                  ),
                                ],
                              );
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: line),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: IndexedStack(
                                  index: section.index,
                                  children: [
                                    for (final tab in WorkspaceSection.values)
                                      !_visited.contains(tab)
                                          ? const SizedBox.shrink()
                                          : TickerMode(
                                              enabled: section == tab,
                                              child: switch (tab) {
                                                WorkspaceSection.messages => Row(
                                                  children: [
                                                    const SizedBox(
                                                      width: 300,
                                                      child: ConversationPane(),
                                                    ),
                                                    const VerticalDivider(
                                                      width: 1,
                                                      color: line,
                                                    ),
                                                    const Expanded(
                                                      child: ChatPane(),
                                                    ),
                                                  ],
                                                ),
                                                WorkspaceSection.contacts =>
                                                  ContactsPane(
                                                    onOpen: (id) =>
                                                        _showContactProfile(
                                                          context,
                                                          id,
                                                          onMessage: (id) {
                                                            Navigator.of(
                                                              context,
                                                            ).pop();
                                                            _openDesktop(id);
                                                          },
                                                        ),
                                                  ),
                                                WorkspaceSection.me =>
                                                  const PersonalPane(),
                                              },
                                            ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

class _Rail extends StatelessWidget {
  const _Rail({
    required this.selected,
    required this.onSelect,
  });
  final WorkspaceSection selected;
  final ValueChanged<WorkspaceSection> onSelect;
  @override
  Widget build(BuildContext context) => Container(
    width: 76,
    color: ink,
    child: Column(
      children: [
        const SizedBox(height: 27),
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFD5EEAD),
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.waves_rounded, color: ink, size: 29),
        ),
        const SizedBox(height: 40),
        for (final tab in WorkspaceSection.values) ...[
          Container(
            decoration: BoxDecoration(
              color: selected == tab
                  ? Colors.white.withValues(alpha: .12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: IconButton(
              key: Key('nav-${tab.name}'),
              onPressed: () => onSelect(tab),
              tooltip: tab.label,
              icon: _NavigationIcon(
                tab: tab,
                color: selected == tab
                    ? const Color(0xFFD5EEAD)
                    : const Color(0xFF99B5A9),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        const Spacer(),
        const SizedBox(height: 24),
      ],
    ),
  );
}

