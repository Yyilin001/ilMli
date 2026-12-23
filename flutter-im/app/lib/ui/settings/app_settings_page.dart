part of '../workspace.dart';

void _showAppSettings(BuildContext context) => unawaited(
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/me/settings'),
      builder: (_) => const AppSettingsPage(),
    ),
  ),
);

class _SettingsButton extends StatelessWidget {
  const _SettingsButton();
  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('open-app-settings'),
    tooltip: '设置',
    onPressed: () => _showAppSettings(context),
    icon: const Icon(Icons.settings_outlined, color: ink),
  );
}

void _showAboutRipple(BuildContext context) => showAboutDialog(
  context: context,
  applicationName: 'ilMli',
  applicationVersion: '1.0.0',
  applicationIcon: const Icon(
    Icons.chat_bubble_outline_rounded,
    color: green,
    size: 36,
  ),
  children: const [Text('与原生 iOS / macOS / Android 共享通信协议的跨端即时通讯客户端。')],
);

class AppSettingsPage extends ConsumerWidget {
  const AppSettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionName = ref
        .read(imSessionControllerProvider)
        .state
        .session
        ?.identity
        .displayName;
    return _ProfileScaffold(
      title: '设置',
      children: [
        const _SettingsHeading('账号'),
        _InfoCard(
          children: [
            _SettingsLink(
              id: 'settings-edit-profile',
              icon: Icons.person_outline_rounded,
              title: '编辑个人资料',
              subtitle: '修改公开昵称',
              onTap: () => unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LiveProfileEditPage(
                      initialDisplayName:
                          sessionName ?? ref.read(myProfileProvider).name,
                      onLocalFallback: () => _editMyProfile(context),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const _SettingsHeading('通用'),
        _InfoCard(
          children: [
            _SettingsLink(
              id: 'settings-privacy',
              icon: Icons.notifications_none_rounded,
              title: '消息与隐私',
              subtitle: '未读角标、会话内容预览',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const _MessageSettingsPage(),
                ),
              ),
            ),
            const Divider(height: 1, indent: 18, endIndent: 18),
            Consumer(
              builder: (_, ref, _) => _SettingsSwitch(
                id: 'settings-haptics',
                title: '操作触感',
                subtitle: '长按会话或消息时轻微振动',
                value: ref.watch(appSettingsProvider.select((s) => s.haptics)),
                onChanged: (value) => ref
                    .read(appSettingsProvider.notifier)
                    .update(
                      ref.read(appSettingsProvider).copyWith(haptics: value),
                    ),
              ),
            ),
          ],
        ),
      const _SettingsHeading('更多'),
      _InfoCard(
        children: [
          _SettingsLink(
            id: 'settings-about',
            icon: Icons.info_outline_rounded,
            title: '关于 ilMli',
            subtitle: '版本 1.0.0',
            onTap: () => _showAboutRipple(context),
          ),
          const Divider(height: 1, indent: 18, endIndent: 18),
          _SettingsLink(
            id: 'settings-reset',
            icon: Icons.restore_rounded,
            title: '恢复默认设置',
            subtitle: '恢复本页偏好，保留消息和个人资料',
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('恢复默认设置？'),
                  content: const Text(
                    '将恢复聊天外观、消息预览、未读角标和操作触感。聊天消息、个人资料及单独设置的会话背景会保留。',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      key: const Key('confirm-reset-settings'),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('恢复默认'),
                    ),
                  ],
                ),
              );
              if (confirmed == true && context.mounted) {
                await ref.read(appSettingsProvider.notifier).reset();
              }
            },
          ),
        ],
      ),
      const _SettingsPersistenceNotice(),
      const _SettingsHeading('云端与存储'),
      _InfoCard(
        children: [
          _SettingsLink(
            id: 'settings-server-account',
            icon: Icons.cloud_outlined,
            title: '云端账号与二维码',
            subtitle: '连接 IMServer 与个人名片深链接',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ServerAccountPage(),
              ),
            ),
          ),
          const Divider(height: 1, indent: 18, endIndent: 18),
          _SettingsLink(
            id: 'settings-storage-cache',
            icon: Icons.storage_rounded,
            title: '存储空间与缓存清理',
            subtitle: '按时间清理媒体缓存与调整上限',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const StorageManagementPage(),
              ),
            ),
          ),
          const Divider(height: 1, indent: 18, endIndent: 18),
          _SettingsLink(
            id: 'settings-sign-out',
            icon: Icons.logout_rounded,
            title: '退出当前账号',
            subtitle: '撤销当前设备凭据并返回登录页',
            onTap: () async {
              final navigator = Navigator.of(context);
              await ref.read(imSessionControllerProvider).signOut();
              ref.invalidate(liveRuntimeProvider);
              ref.invalidate(engineProvider);
              ref.invalidate(historyRepositoryProvider);
              ref.invalidate(selectedConversationProvider);
              if (navigator.mounted) {
                navigator.popUntil((route) => route.isFirst);
              }
            },
          ),
        ],
      ),
    ],
  );
  }
}

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        color: muted,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _SettingsLink extends StatelessWidget {
  const _SettingsLink({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String id, title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    key: Key(id),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    leading: Icon(icon, color: green),
    title: Text(title, style: const TextStyle(fontSize: 16, color: ink)),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        subtitle,
        style: const TextStyle(fontSize: 13, color: muted, height: 1.4),
      ),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, color: muted),
    onTap: onTap,
  );
}

class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String id, title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    key: Key(id),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    title: Text(title, style: const TextStyle(fontSize: 16, color: ink)),
    subtitle: Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        subtitle,
        style: const TextStyle(fontSize: 13, color: muted, height: 1.4),
      ),
    ),
    value: value,
    onChanged: onChanged,
  );
}

class _SettingsPersistenceNotice extends ConsumerWidget {
  const _SettingsPersistenceNotice();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = ref.watch(settingsSaveErrorProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
      child: Column(
        children: [
          Text(
            error ?? '应用偏好自动保存到本机。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: error == null ? muted : const Color(0xFFAC6046),
            ),
          ),
          if (error != null)
            TextButton(
              onPressed: () =>
                  ref.read(appSettingsProvider.notifier).retrySave(),
              child: const Text('重试保存'),
            ),
        ],
      ),
    );
  }
}

class _MessageSettingsPage extends ConsumerWidget {
  const _MessageSettingsPage();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    void update(AppPreferences value) =>
        unawaited(ref.read(appSettingsProvider.notifier).update(value));
    return _ProfileScaffold(
      title: '消息与隐私',
      children: [
        const _SettingsHeading('消息显示'),
        _InfoCard(
          children: [
            _SettingsSwitch(
              id: 'settings-unread-badge',
              title: '显示未读总数',
              subtitle: '在消息导航入口显示未读角标',
              value: settings.unreadBadge,
              onChanged: (value) => update(
                ref.read(appSettingsProvider).copyWith(unreadBadge: value),
              ),
            ),
            const Divider(height: 1, indent: 18, endIndent: 18),
            _SettingsSwitch(
              id: 'settings-message-preview',
              title: '显示会话内容预览',
              subtitle: '关闭后，会话列表隐藏最后一条消息内容',
              value: settings.messagePreview,
              onChanged: (value) => update(
                ref.read(appSettingsProvider).copyWith(messagePreview: value),
              ),
            ),
          ],
        ),
        const _SettingsPersistenceNotice(),
      ],
    );
  }
}
