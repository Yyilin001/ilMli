import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/protocol_bridge.dart';
import '../contacts/blocked_users_page.dart';
import '../shared/ios_aligned_theme.dart';

/// Real server-synced privacy preferences page (`GET/POST /api/account-preferences/*`).
class PrivacySettingsPage extends ConsumerStatefulWidget {
  const PrivacySettingsPage({super.key});

  @override
  ConsumerState<PrivacySettingsPage> createState() =>
      _PrivacySettingsPageState();
}

class _PrivacySettingsPageState extends ConsumerState<PrivacySettingsPage> {
  AccountPrivacyPreferences? _prefs;
  bool _loading = true;
  bool _updating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final client = ref.read(imAccountSettingsClientProvider);
    if (client == null) {
      setState(() {
        _loading = false;
        _error = '当前未连接到真实服务端';
      });
      return;
    }
    try {
      final prefs = await client.loadPrivacyPreferences();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '加载隐私设置失败：$e';
        _loading = false;
      });
    }
  }

  Future<void> _updateReadReceipts({bool? direct, bool? group}) async {
    final current = _prefs;
    final client = ref.read(imAccountSettingsClientProvider);
    if (current == null || client == null || _updating) return;
    setState(() => _updating = true);
    try {
      await client.setReadReceiptPreference(
        allowsDirectReadReceipts: direct ?? current.allowsDirectReadReceipts,
        allowsGroupReadReceipts: group ?? current.allowsGroupReadReceipts,
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _updateLiveActivity({bool? online, bool? typing}) async {
    final current = _prefs;
    final client = ref.read(imAccountSettingsClientProvider);
    if (current == null || client == null || _updating) return;
    setState(() => _updating = true);
    try {
      await client.setLiveActivityPreference(
        allowsOnlinePresence: online ?? current.allowsOnlinePresence,
        allowsTypingIndicators: typing ?? current.allowsTypingIndicators,
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _updatePermission({
    bool? strangerAllow,
    bool? userAddAllow,
  }) async {
    final client = ref.read(imAccountSettingsClientProvider);
    if (client == null || _updating) return;
    setState(() => _updating = true);
    try {
      if (strangerAllow != null) {
        await client.setStrangerMessagePermission(
          strangerAllow ? 'allow' : 'deny',
        );
      }
      if (userAddAllow != null) {
        await client.setUserAddPermission(userAddAllow ? 'allow' : 'deny');
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('privacy-settings-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('隐私与在线状态'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kImGreen))
          : _error != null
          ? Center(child: Text(_error!, style: const TextStyle(color: kImMuted)))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                IosAlignedCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('单聊已读回执'),
                        subtitle: const Text('关闭后双方均不可见单聊已读状态'),
                        value: _prefs!.allowsDirectReadReceipts,
                        activeThumbColor: kImGreen,
                        onChanged: _updating
                            ? null
                            : (v) => _updateReadReceipts(direct: v),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        title: const Text('群聊已读回执'),
                        subtitle: const Text('控制是否上报群消息已读进度'),
                        value: _prefs!.allowsGroupReadReceipts,
                        activeThumbColor: kImGreen,
                        onChanged: _updating
                            ? null
                            : (v) => _updateReadReceipts(group: v),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        title: const Text('展示在线状态'),
                        subtitle: const Text('允许好友在单聊顶部看到你的在线状态'),
                        value: _prefs!.allowsOnlinePresence,
                        activeThumbColor: kImGreen,
                        onChanged: _updating
                            ? null
                            : (v) => _updateLiveActivity(online: v),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        title: const Text('展示正在输入'),
                        subtitle: const Text('允许对方看到「对方正在输入...」提示'),
                        value: _prefs!.allowsTypingIndicators,
                        activeThumbColor: kImGreen,
                        onChanged: _updating
                            ? null
                            : (v) => _updateLiveActivity(typing: v),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        title: const Text('允许陌生人发消息'),
                        subtitle: const Text('关闭后非好友无法直接发起私聊消息'),
                        value: _prefs!.strangerMessagePermission == 'allow',
                        activeThumbColor: kImGreen,
                        onChanged: _updating
                            ? null
                            : (v) => _updatePermission(strangerAllow: v),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      SwitchListTile(
                        title: const Text('允许被添加好友'),
                        subtitle: const Text('关闭后无法通过公开 ID 搜索并添加你'),
                        value: _prefs!.userAddPermission == 'allow',
                        activeThumbColor: kImGreen,
                        onChanged: _updating
                            ? null
                            : (v) => _updatePermission(userAddAllow: v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                IosAlignedCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    key: const Key('privacy-blocked-users'),
                    leading: const Icon(Icons.block_rounded, color: kImGreen),
                    title: const Text('黑名单管理'),
                    subtitle: Text(
                      '当前已拉黑 ${ref.watch(blockedUserIdsProvider).length} 人',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => unawaited(
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const BlockedUsersPage(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
