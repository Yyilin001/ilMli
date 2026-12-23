import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart' show CallState;
import 'package:im_protocol/im_protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/live_runtime.dart';
import '../../state/people.dart';
import '../../state/protocol_bridge.dart';
import '../call/call_overlay.dart';
import '../workspace.dart';

const _kSignInGreen = Color(0xFF147D64);
const _kSignInDeepGreen = Color(0xFF0E5A48);
const _kSignInInk = Color(0xFF1A3029);
const _kSignInMuted = Color(0xFF6B7E77);
const _kSignInSurface = Color(0xFFFFFFFF);
const _kSignInFieldBg = Color(0xFFF3F6F5);

/// Root gate used by `FlutterImApp`: restores Keychain/Keystore credentials if
/// present, otherwise presents [SignInScreen] directly.
class AuthRootGate extends ConsumerStatefulWidget {
  const AuthRootGate({super.key});

  @override
  ConsumerState<AuthRootGate> createState() => _AuthRootGateState();
}

class _AuthRootGateState extends ConsumerState<AuthRootGate>
    with WidgetsBindingObserver {
  StreamSubscription<ImSessionSnapshot>? _sub;
  ImSessionSnapshot? _snapshot;
  bool _restoring = false;
  String? _lastSyncedUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final controller = ref.read(imSessionControllerProvider);
    _snapshot = controller.state;
    _sub = controller.stream.listen((next) {
      if (!mounted) return;
      final wasSignedIn = _snapshot?.isSignedIn ?? false;
      if (wasSignedIn && !next.isSignedIn) {
        unawaited(ref.read(liveRuntimeProvider.notifier).stop());
      }
      _syncOwnProfile(next.session);
      setState(() => _snapshot = next);
    });
    if (!controller.state.isSignedIn) {
      _restoring = true;
      unawaited(_restoreOnLaunch(controller));
    } else {
      _syncOwnProfile(controller.state.session);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(liveRuntimeProvider.notifier).onAppResumed());
    }
  }

  Future<void> _restoreOnLaunch(ImClientSessionController controller) async {
    await controller.restorePersistedSession();
    if (mounted) {
      _syncOwnProfile(controller.state.session);
      setState(() {
        _snapshot = controller.state;
        _restoring = false;
      });
    }
  }

  void _syncOwnProfile(ImAuthSession? session) {
    if (session == null) {
      _lastSyncedUserId = null;
      return;
    }
    if (_lastSyncedUserId == session.identity.userId.rawValue) {
      return;
    }
    _lastSyncedUserId = session.identity.userId.rawValue;
    final current = ref.read(myProfileProvider);
    ref
        .read(myProfileProvider.notifier)
        .save(
          name: session.identity.displayName,
          region: current.region,
          bio: session.identity.handle.displayHandle,
        );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const _LaunchRestoreSplash();
    }

    final snapshot = _snapshot ?? ref.read(imSessionControllerProvider).state;
    if (!snapshot.isSignedIn) {
      return SignInScreen(snapshot: snapshot);
    }
    return const Workspace();
  }
}

/// Global call overlay mounted in `MaterialApp.builder` ABOVE the root `Navigator`,
/// matching iOS `CallOverlayHost` on `RootView` so outgoing/incoming full-screen calls
/// and minimized PiP pills always appear above `ChatPage` and every pushed route.
class GlobalCallOverlayHost extends ConsumerStatefulWidget {
  const GlobalCallOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GlobalCallOverlayHost> createState() =>
      _GlobalCallOverlayHostState();
}

class _GlobalCallOverlayHostState extends ConsumerState<GlobalCallOverlayHost> {
  StreamSubscription<ImActiveCallSnapshot?>? _callSub;
  StreamSubscription<String>? _toastSub;
  Timer? _toastTimer;
  ImActiveCallSnapshot? _activeCall;
  String? _toastText;

  @override
  void initState() {
    super.initState();
    final callMachine = ref.read(imCallStateMachineProvider);
    _activeCall = callMachine.currentCall;
    _callSub = callMachine.stream.listen((next) {
      if (!mounted) return;
      final startedNewCall = _activeCall == null && next != null;
      if (startedNewCall) {
        _toastTimer?.cancel();
        _toastTimer = null;
      }
      setState(() {
        _activeCall = next;
        if (startedNewCall) {
          _toastText = null;
        }
      });
    });
    _toastSub = callMachine.toastMessages.listen(_showToast);
  }

  void _showToast(String message) {
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() => _toastText = message);
    _toastTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _toastText = null);
    });
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    unawaited(_callSub?.cancel());
    unawaited(_toastSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep LiveKit media controller alive globally while authenticated.
    final liveKit = ref.watch(imLiveKitCallControllerProvider);
    final call = _activeCall;
    final callMachine = ref.read(imCallStateMachineProvider);
    final resolvedPeer = call == null
        ? null
        : ref
              .watch(userPresentationCacheProvider)[call.peerUserId.rawValue
                  .toUpperCase()]
              ?.preferredName;

    return Stack(
      children: [
        widget.child,
        if (call != null)
          CallFloatingOverlay(
            call: call,
            peerDisplayName:
                resolvedPeer ??
                call.peerUserId.rawValue.substring(
                  0,
                  call.peerUserId.rawValue.length >= 8
                      ? 8
                      : call.peerUserId.rawValue.length,
                ),
            liveKitController: liveKit,
            onAccept: () {
              unawaited(
                callMachine
                    .acceptIncomingCall(call.callId)
                    .catchError((Object _) => call),
              );
            },
            onToggleMute: callMachine.toggleMute,
            onToggleSpeaker: callMachine.toggleSpeaker,
            onToggleCamera: callMachine.toggleCamera,
            onSwitchCamera: () => unawaited(liveKit.switchCamera()),
            onRequestUpgradeToVideo: () =>
                unawaited(callMachine.requestUpgradeToVideo()),
            onRespondVideoUpgrade: (accept) =>
                unawaited(callMachine.respondToVideoUpgrade(accept: accept)),
            onDowngradeToAudio: () =>
                unawaited(callMachine.downgradeToAudio()),
            onHangup: () => unawaited(
              callMachine.endOrRejectCall(
                isReject: call.state == CallState.ringing && !call.isOutgoing,
              ),
            ),
          ),
        if (_toastText != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 52,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE6181C21),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Text(
                      _toastText!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LaunchRestoreSplash extends StatelessWidget {
  const _LaunchRestoreSplash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      key: Key('im-auth-restoring'),
      backgroundColor: Color(0xFFF3F6F5),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _BrandBadge(size: 64),
            SizedBox(height: 18),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: _kSignInGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Polished full-screen Login & Registration view aligned with `FlutterImApp`'s
/// visual palette and responsive across phone and tablet widths.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, required this.snapshot});

  final ImSessionSnapshot snapshot;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final TextEditingController _accountController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _publicHandleController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();

  PasswordAuthMode _mode = PasswordAuthMode.signIn;
  bool _passwordVisible = false;

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    _publicHandleController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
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

  Future<void> _showRecoverPasswordDialog() async {
    final handleCtrl = TextEditingController(text: _accountController.text);
    final codeCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    var submitting = false;
    String? err;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('使用恢复码找回密码'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: handleCtrl,
                  decoration: const InputDecoration(labelText: '账号名'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: '64 位十六进制恢复码',
                    hintText: '粘贴此前生成的恢复码',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: newPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '新密码（至少 8 位）'),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    err!,
                    style: const TextStyle(fontSize: 12, color: Colors.red),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (handleCtrl.text.trim().isEmpty ||
                          codeCtrl.text.trim().length != 64 ||
                          newPassCtrl.text.length < 8) {
                        setDialogState(
                          () => err = '请填写账号、64 位恢复码及至少 8 位新密码',
                        );
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        err = null;
                      });
                      try {
                        final http = ImHttpClient(
                          environment: widget.snapshot.environment,
                        );
                        final resp = await http.sendJson(
                          method: 'POST',
                          path: '/api/account-auth/password/recover',
                          jsonBody: <String, Object?>{
                            'accountHandle': handleCtrl.text.trim(),
                            'recoveryCode': codeCtrl.text.trim().toLowerCase(),
                            'newPassword': newPassCtrl.text,
                          },
                        );
                        if (resp.statusCode != 200 && resp.statusCode != 204) {
                          throw StateError('找回失败 (HTTP ${resp.statusCode})');
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          _accountController.text = handleCtrl.text.trim();
                          _passwordController.text = newPassCtrl.text;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('密码已重置，请使用新密码登录')),
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          err = '$e';
                        });
                      }
                    },
              child: Text(submitting ? '提交中…' : '重置密码'),
            ),
          ],
        ),
      ),
    );
    handleCtrl.dispose();
    codeCtrl.dispose();
    newPassCtrl.dispose();
  }

  void _toggleEnvironment() {
    final controller = ref.read(imSessionControllerProvider);
    final isDefault =
        widget.snapshot.environment.gatewayAuthority ==
        ImServerEnvironment.defaultTestServer.gatewayAuthority;
    controller.selectEnvironment(
      isDefault
          ? ImServerEnvironment.localDevelopment
          : ImServerEnvironment.defaultTestServer,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('im-signin-screen'),
      body: Stack(
        children: [
          const _SignInBackdrop(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 780;
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 40 : 20,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 48).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isWide ? 900 : 420,
                        ),
                        child: isWide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 40),
                                      child: _WideShowcase(
                                        environment:
                                            widget.snapshot.environment,
                                        onToggleEnv: _toggleEnvironment,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 420,
                                    child: _buildFormCard(context),
                                  ),
                                ],
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _CompactHeader(
                                    environment: widget.snapshot.environment,
                                    onToggleEnv: _toggleEnvironment,
                                  ),
                                  const SizedBox(height: 22),
                                  _buildFormCard(context),
                                ],
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard(BuildContext context) {
    final error = widget.snapshot.authErrorMessage;
    return Material(
      color: _kSignInSurface.withValues(alpha: 0.96),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFE3EBE7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              onSelectionChanged: (next) {
                setState(() => _mode = next.first);
              },
            ),
            const SizedBox(height: 20),
            _SignInField(
              fieldKey: const Key('signin-account-field'),
              controller: _accountController,
              icon: Icons.person_outline_rounded,
              hintText: '登录账号',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            _SignInField(
              fieldKey: const Key('signin-password-field'),
              controller: _passwordController,
              icon: Icons.lock_outline_rounded,
              hintText: '密码（至少 12 位）',
              obscureText: !_passwordVisible,
              textInputAction: _mode == PasswordAuthMode.signIn
                  ? TextInputAction.done
                  : TextInputAction.next,
              onSubmitted: (_) {
                if (_mode == PasswordAuthMode.signIn) {
                  unawaited(_submit());
                }
              },
              trailing: IconButton(
                tooltip: _passwordVisible ? '隐藏密码' : '显示密码',
                onPressed: () {
                  setState(() => _passwordVisible = !_passwordVisible);
                },
                icon: Icon(
                  _passwordVisible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: _kSignInMuted,
                ),
              ),
            ),
            if (_mode == PasswordAuthMode.register) ...[
              const SizedBox(height: 12),
              _SignInField(
                fieldKey: const Key('signin-handle-field'),
                controller: _publicHandleController,
                icon: Icons.alternate_email_rounded,
                hintText: '公开 ID（如 alice_01）',
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              _SignInField(
                fieldKey: const Key('signin-name-field'),
                controller: _displayNameController,
                icon: Icons.badge_outlined,
                hintText: '显示昵称',
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_submit()),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 14),
              Container(
                key: const Key('signin-error-banner'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFC9212E).withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  error,
                  style: const TextStyle(
                    color: Color(0xFFC9212E),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('signin-submit-button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: _kSignInGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: widget.snapshot.isSubmittingAuth ? null : _submit,
              child: widget.snapshot.isSubmittingAuth
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _mode == PasswordAuthMode.signIn ? '登录' : '创建账号并登录',
                    ),
            ),
            if (_mode == PasswordAuthMode.signIn) ...[
              const SizedBox(height: 6),
              TextButton(
                key: const Key('signin-recover-password'),
                onPressed: widget.snapshot.isSubmittingAuth
                    ? null
                    : _showRecoverPasswordDialog,
                child: const Text(
                  '忘记密码？使用恢复码找回',
                  style: TextStyle(fontSize: 13, color: _kSignInGreen),
                ),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              '设备凭证将安全保存至本机钥匙串',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: _kSignInMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignInField extends StatelessWidget {
  const _SignInField({
    required this.fieldKey,
    required this.controller,
    required this.icon,
    required this.hintText,
    required this.textInputAction,
    this.obscureText = false,
    this.trailing,
    this.onSubmitted,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final IconData icon;
  final String hintText;
  final TextInputAction textInputAction;
  final bool obscureText;
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: _kSignInFieldBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EBE7)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: _kSignInMuted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: fieldKey,
              controller: controller,
              obscureText: obscureText,
              autocorrect: false,
              textInputAction: textInputAction,
              onSubmitted: onSubmitted,
              style: const TextStyle(fontSize: 15, color: _kSignInInk),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(fontSize: 14, color: _kSignInMuted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _CompactHeader extends StatelessWidget {
  const _CompactHeader({
    required this.environment,
    required this.onToggleEnv,
  });

  final ImServerEnvironment environment;
  final VoidCallback onToggleEnv;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _BrandBadge(size: 64),
        const SizedBox(height: 14),
        const Text(
          'ilMli',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: _kSignInInk,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '快速、低噪、全平台实时同步',
          style: TextStyle(fontSize: 13, color: _kSignInMuted),
        ),
        const SizedBox(height: 12),
        _EnvPill(environment: environment, onTap: onToggleEnv),
      ],
    );
  }
}

class _WideShowcase extends StatelessWidget {
  const _WideShowcase({
    required this.environment,
    required this.onToggleEnv,
  });

  final ImServerEnvironment environment;
  final VoidCallback onToggleEnv;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _BrandBadge(size: 72),
        const SizedBox(height: 20),
        const Text(
          'ilMli',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w700,
            color: _kSignInInk,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          '与原生 iOS / macOS / Android 共享同一通信协议与同步状态机，登录后即刻同步会话与消息。',
          style: TextStyle(fontSize: 15, color: _kSignInMuted, height: 1.55),
        ),
        const SizedBox(height: 20),
        _EnvPill(environment: environment, onTap: onToggleEnv),
      ],
    );
  }
}

class _BrandBadge extends StatelessWidget {
  const _BrandBadge({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_kSignInGreen, _kSignInDeepGreen],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: _kSignInGreen.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Icon(
        Icons.chat_bubble_rounded,
        color: Colors.white,
        size: size * 0.46,
      ),
    );
  }
}

class _EnvPill extends StatelessWidget {
  const _EnvPill({required this.environment, required this.onTap});

  final ImServerEnvironment environment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.88),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: const BorderSide(color: Color(0xFFDCE6E1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('signin-env-pill'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: _kSignInGreen,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${environment.name} · ${environment.gatewayAuthority}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: _kSignInInk,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignInBackdrop extends StatelessWidget {
  const _SignInBackdrop();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.65, -0.85),
            radius: 1.4,
            colors: [Color(0xFFDDF1E9), Color(0xFFF3F6F5)],
          ),
        ),
        child: SizedBox.expand(),
      ),
    );
  }
}
