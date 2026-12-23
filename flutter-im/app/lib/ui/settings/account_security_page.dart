import 'dart:async';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';

/// Real account security page (`POST /api/account-auth/password/change` & `recovery-code`).
class AccountSecurityPage extends ConsumerStatefulWidget {
  const AccountSecurityPage({super.key});

  @override
  ConsumerState<AccountSecurityPage> createState() =>
      _AccountSecurityPageState();
}

class _AccountSecurityPageState extends ConsumerState<AccountSecurityPage> {
  final TextEditingController _currentPwd = TextEditingController();
  final TextEditingController _newPwd = TextEditingController();
  final TextEditingController _recoveryCode = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _currentPwd.dispose();
    _newPwd.dispose();
    _recoveryCode.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    final session = ref.read(imSessionControllerProvider).state.session;
    final client = ref.read(imAccountSettingsClientProvider);
    if (session == null || client == null || _busy) return;
    if (_currentPwd.text.isEmpty || _newPwd.text.length < 8) {
      setState(() => _message = '请输入当前密码与至少 8 位新密码');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await client.changePassword(
        accountHandle: session.accountHandle,
        currentPassword: _currentPwd.text,
        newPassword: _newPwd.text,
      );
      if (!mounted) return;
      _newPwd.clear();
      setState(() => _message = '登录密码已更新');
    } catch (e) {
      if (mounted) setState(() => _message = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _generateHexRecoveryCode() {
    final rng = Random.secure();
    final buf = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buf.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  Future<void> _saveRecoveryCode() async {
    final session = ref.read(imSessionControllerProvider).state.session;
    final client = ref.read(imAccountSettingsClientProvider);
    if (session == null || client == null || _busy) return;
    var code = _recoveryCode.text.trim().toLowerCase();
    if (code.isEmpty) {
      code = _generateHexRecoveryCode();
      _recoveryCode.text = code;
    }
    if (_currentPwd.text.isEmpty ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(code)) {
      setState(() => _message = '请输入当前密码，恢复码需为 64 位小写十六进制（可留空自动生成）');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await client.setRecoveryCode(
        accountHandle: session.accountHandle,
        currentPassword: _currentPwd.text,
        recoveryCode: code,
      );
      unawaited(Clipboard.setData(ClipboardData(text: code)));
      if (!mounted) return;
      setState(() => _message = '64 位安全恢复码已更新并复制到剪贴板，请妥善保存');
    } catch (e) {
      if (mounted) setState(() => _message = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('account-security-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('账号安全与恢复码'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          IosAlignedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '当前密码验证',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kImInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _currentPwd,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: '输入当前登录密码',
                    filled: true,
                    fillColor: kImBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '修改登录密码',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kImInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _newPwd,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: '输入新密码（至少 8 位）',
                    filled: true,
                    fillColor: kImBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kImGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _busy ? null : _changePassword,
                  child: const Text('更新登录密码'),
                ),
                const Divider(height: 28),
                const Text(
                  '设置账号恢复码',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kImInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _recoveryCode,
                  decoration: InputDecoration(
                    hintText: '留空点击下方按钮自动生成 64 位安全恢复码',
                    filled: true,
                    fillColor: kImBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonal(
                  onPressed: _busy ? null : _saveRecoveryCode,
                  child: const Text('生成并保存恢复码'),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _message!,
                    style: const TextStyle(fontSize: 12, color: kImGreen),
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
