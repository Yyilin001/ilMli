import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../shared/ios_aligned_theme.dart';
import 'account_security_page.dart';
import 'favorites_page.dart';
import 'live_profile_edit_page.dart';
import 'logged_in_devices_page.dart';
import 'personal_qr_card.dart';
import 'privacy_settings_page.dart';
import 'server_account_page.dart';
import 'stickers_page.dart';

/// Real Me-tab cards aligned with iOS Account view (no mock Moments / no mock Metrics).
class LiveAccountCards extends ConsumerWidget {
  const LiveAccountCards({
    super.key,
    required this.displayName,
    required this.handle,
    required this.onEditProfile,
    required this.onOpenSettings,
  });

  final String displayName;
  final String handle;
  final VoidCallback onEditProfile;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        IosAlignedCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                key: const Key('me-qr-card'),
                leading: const Icon(Icons.qr_code_2_rounded, color: kImGreen),
                title: const Text('我的二维码名片'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  showPersonalQrCardSheet(
                    context,
                    displayName: displayName,
                    handle: handle,
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-favorites'),
                leading: const Icon(Icons.star_outline_rounded, color: kImGreen),
                title: const Text('我的收藏'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FavoritesPage(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-stickers'),
                leading: const Icon(
                  Icons.emoji_emotions_outlined,
                  color: kImGreen,
                ),
                title: const Text('我的表情包'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StickersPage(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-devices'),
                leading: const Icon(Icons.devices_rounded, color: kImGreen),
                title: const Text('已登录设备'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LoggedInDevicesPage(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-storage'),
                leading: const Icon(Icons.storage_rounded, color: kImGreen),
                title: const Text('存储空间与缓存'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StorageManagementPage(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        IosAlignedCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                key: const Key('edit-my-profile'),
                leading: const Icon(Icons.edit_outlined, color: kImGreen),
                title: const Text('编辑资料'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LiveProfileEditPage(
                        initialDisplayName: displayName,
                        onLocalFallback: onEditProfile,
                      ),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-privacy'),
                leading: const Icon(Icons.shield_outlined, color: kImGreen),
                title: const Text('隐私与在线状态'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PrivacySettingsPage(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-security'),
                leading: const Icon(Icons.lock_outline_rounded, color: kImGreen),
                title: const Text('账号安全与恢复码'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AccountSecurityPage(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-cloud-sync'),
                leading: const Icon(Icons.cloud_done_outlined, color: kImGreen),
                title: const Text('云端连接与环境'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ServerAccountPage(),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                key: const Key('me-settings'),
                leading: const Icon(Icons.settings_outlined, color: kImGreen),
                title: const Text('通用设置'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onOpenSettings,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
