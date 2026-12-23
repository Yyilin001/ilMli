import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../state/protocol_bridge.dart';

const _kBrandGreen = Color(0xFF147D64);
const _kBrandInk = Color(0xFF1D352E);
const _kBrandBg = Color(0xFFF3F6F5);

/// Real `IMServer` account sign-in/register, personal QR card (`iim://`),
/// and storage cache management page styled consistently with `FlutterImApp`.
class ServerAccountPage extends ConsumerStatefulWidget {
  const ServerAccountPage({super.key});

  @override
  ConsumerState<ServerAccountPage> createState() => _ServerAccountPageState();
}

class _ServerAccountPageState extends ConsumerState<ServerAccountPage> {
  final TextEditingController _accountController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _publicHandleController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _qrInputController = TextEditingController();

  PasswordAuthMode _mode = PasswordAuthMode.signIn;
  StreamSubscription<ImSessionSnapshot>? _sub;
  late ImSessionSnapshot _snapshot;
  String? _qrParseResult;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(imSessionControllerProvider);
    _snapshot = controller.state;
    _sub = controller.stream.listen((next) {
      if (mounted) {
        setState(() => _snapshot = next);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _accountController.dispose();
    _passwordController.dispose();
    _publicHandleController.dispose();
    _displayNameController.dispose();
    _qrInputController.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    final controller = ref.read(imSessionControllerProvider);
    if (_mode == PasswordAuthMode.signIn) {
      await controller.signIn(
        accountHandle: _accountController.text,
        password: _passwordController.text,
      );
    } else {
      await controller.register(
        accountHandle: _accountController.text,
        password: _passwordController.text,
        publicHandle: _publicHandleController.text,
        displayName: _displayNameController.text,
      );
    }
  }

  void _toggleEnv() {
    final controller = ref.read(imSessionControllerProvider);
    final isDefault =
        _snapshot.environment.gatewayAuthority ==
        ImServerEnvironment.defaultTestServer.gatewayAuthority;
    controller.selectEnvironment(
      isDefault
          ? ImServerEnvironment.localDevelopment
          : ImServerEnvironment.defaultTestServer,
    );
  }

  void _parseQrInput() {
    final parsed = ImQrCodePayload.parse(_qrInputController.text);
    setState(() {
      _qrParseResult = switch (parsed) {
        AddFriendQrPayload(:final handle) => '识别为添加好友名片：@$handle',
        GroupInviteQrPayload(:final rawValue) =>
          '识别为群聊邀请（长度 ${rawValue.length} 字符）',
        null => '未识别为有效的 iim:// 名片或 43 位群邀请码',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = _snapshot.session;
    final cardHandle = session?.identity.handle.rawValue ?? 'ripple_user';
    final qrUri = ImQrCodePayload.addFriendUri(cardHandle);

    return Scaffold(
      backgroundColor: _kBrandBg,
      appBar: AppBar(
        title: const Text('云端账号与同步'),
        backgroundColor: Colors.white,
        foregroundColor: _kBrandInk,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SectionCard(
            title: '服务端环境',
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _snapshot.environment.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _kBrandInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_snapshot.environment.accountBaseUri} · 网关 ${_snapshot.environment.gatewayAuthority}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF6B7B75),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('server-toggle-env'),
                  onPressed: _toggleEnv,
                  child: const Text('切换环境'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (session == null)
            _SectionCard(
              title: '真实账号认证',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<PasswordAuthMode>(
                    segments: const [
                      ButtonSegment(
                        value: PasswordAuthMode.signIn,
                        label: Text('登录'),
                      ),
                      ButtonSegment(
                        value: PasswordAuthMode.register,
                        label: Text('注册'),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (v) => setState(() => _mode = v.first),
                  ),
                  const SizedBox(height: 12),
                  _buildInput(
                    key: const Key('server-account-handle'),
                    controller: _accountController,
                    label: '登录账号（3–64 位字母/数字/_/-）',
                  ),
                  const SizedBox(height: 8),
                  _buildInput(
                    key: const Key('server-password'),
                    controller: _passwordController,
                    label: '密码（至少 12 位）',
                    obscure: true,
                  ),
                  if (_mode == PasswordAuthMode.register) ...[
                    const SizedBox(height: 8),
                    _buildInput(
                      key: const Key('server-public-handle'),
                      controller: _publicHandleController,
                      label: '公开 ID（如 alice_01）',
                    ),
                    const SizedBox(height: 8),
                    _buildInput(
                      key: const Key('server-display-name'),
                      controller: _displayNameController,
                      label: '显示昵称',
                    ),
                  ],
                  if (_snapshot.authErrorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _snapshot.authErrorMessage!,
                      key: const Key('server-auth-error'),
                      style: const TextStyle(
                        color: Color(0xFFC9212E),
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('server-auth-submit'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _kBrandGreen,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _snapshot.isSubmittingAuth ? null : _submitAuth,
                    child: Text(
                      _snapshot.isSubmittingAuth
                          ? '连接中...'
                          : (_mode == PasswordAuthMode.signIn
                                ? '登录 IMServer'
                                : '注册并签发设备凭据'),
                    ),
                  ),
                ],
              ),
            )
          else
            _SectionCard(
              title: '已登录云端账号',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${session.identity.displayName} (${session.identity.handle.displayHandle})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('设备 ID：${session.deviceId}'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: ref.read(imSessionControllerProvider).signOut,
                    child: const Text('撤销当前设备并退出'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          _SectionCard(
            title: '个人名片二维码 & 统一深链接解析',
            child: Column(
              children: [
                if (qrUri != null)
                  QrImageView(
                    key: const Key('personal-qr-card'),
                    data: qrUri.toString(),
                    size: 164,
                    backgroundColor: Colors.white,
                  ),
                const SizedBox(height: 8),
                Text(
                  qrUri?.toString() ?? '',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7B75),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildInput(
                        key: const Key('qr-parse-input'),
                        controller: _qrInputController,
                        label: '粘贴 iim:// 链接或 43 位群邀请码',
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('qr-parse-btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _kBrandGreen,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _parseQrInput,
                      child: const Text('识别'),
                    ),
                  ],
                ),
                if (_qrParseResult != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _qrParseResult!,
                    key: const Key('qr-parse-result'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: _kBrandGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInput({
    required Key key,
    required TextEditingController controller,
    required String label,
    bool obscure = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _kBrandBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        key: key,
        controller: controller,
        obscureText: obscure,
        decoration: InputDecoration(
          hintText: label,
          border: InputBorder.none,
          isDense: true,
        ),
      ),
    );
  }
}

/// Storage & resource cache management page matching iOS 7d / 30d / 1y / all cleanup
/// and configurable max cache budget.
class StorageManagementPage extends ConsumerStatefulWidget {
  const StorageManagementPage({super.key});

  @override
  ConsumerState<StorageManagementPage> createState() =>
      _StorageManagementPageState();
}

class _StorageManagementPageState extends ConsumerState<StorageManagementPage> {
  static const List<int> _budgetOptionsMb = <int>[128, 256, 512, 1024, 2048];
  int _cachedBytes = 0;
  int _selectedBudgetMb = 512;
  String? _statusNote;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshSize());
  }

  Future<void> _refreshSize() async {
    final manager = await ref.read(imMediaCacheManagerProvider.future);
    final size = await manager.computeCacheByteCount();
    if (mounted) {
      setState(() {
        _cachedBytes = size;
        _selectedBudgetMb = manager.maxCacheBytes ~/ (1024 * 1024);
      });
    }
  }

  Future<void> _clear(CacheCleanupWindow window) async {
    final manager = await ref.read(imMediaCacheManagerProvider.future);
    final freed = await manager.clearCache(window);
    await _refreshSize();
    if (mounted) {
      setState(() {
        _statusNote = '已清理「${window.label}」，释放 ${_formatBytes(freed)}';
      });
    }
  }

  Future<void> _updateBudget(int mb) async {
    final manager = await ref.read(imMediaCacheManagerProvider.future);
    await manager.setMaxCacheBytes(mb * 1024 * 1024);
    await _refreshSize();
    if (mounted) {
      setState(() {
        _selectedBudgetMb = mb;
        _statusNote = '已将媒体缓存上限调整为 $mb MB';
      });
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBrandBg,
      appBar: AppBar(
        title: const Text('存储空间与缓存管理'),
        backgroundColor: Colors.white,
        foregroundColor: _kBrandInk,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SectionCard(
            title: '当前媒体缓存占用',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatBytes(_cachedBytes),
                  key: const Key('storage-cached-bytes'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: _kBrandInk,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '缓存上限：$_selectedBudgetMb MB（超出自动按最旧访问优先淘汰）',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF6B7B75)),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mb in _budgetOptionsMb)
                      ChoiceChip(
                        key: Key('storage-budget-$mb'),
                        label: Text(mb >= 1024 ? '${mb ~/ 1024} GB' : '$mb MB'),
                        selected: _selectedBudgetMb == mb,
                        onSelected: (_) => _updateBudget(mb),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: '按时间清理缓存资源',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final window in CacheCleanupWindow.values) ...[
                  ListTile(
                    key: Key('storage-clear-${window.name}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text('清理${window.label}的缓存资源'),
                    trailing: const Icon(Icons.delete_outline_rounded),
                    onTap: () => _clear(window),
                  ),
                  if (window != CacheCleanupWindow.all)
                    const Divider(height: 1),
                ],
                if (_statusNote != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusNote!,
                    key: const Key('storage-status-note'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: _kBrandGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE7ECE9)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kBrandInk,
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
