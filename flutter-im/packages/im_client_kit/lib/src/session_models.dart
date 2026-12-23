import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

enum ImConnectionState {
  disconnected,
  connecting,
  authenticating,
  connected,
  reconnecting,
}

enum ImAppearanceMode {
  system('跟随系统'),
  light('正常模式'),
  dark('夜间模式');

  const ImAppearanceMode(this.label);
  final String label;
}

enum PasswordAuthMode {
  signIn,
  register,
}

final class ImAuthSession {
  const ImAuthSession({
    required this.identity,
    required this.accountHandle,
    required this.deviceId,
    required this.environment,
  });

  final PublicIdentity identity;
  final String accountHandle;
  final String deviceId;
  final ImServerEnvironment environment;
}

final class ImSessionSnapshot {
  const ImSessionSnapshot({
    required this.environment,
    this.session,
    this.connectionState = ImConnectionState.disconnected,
    this.isSubmittingAuth = false,
    this.authErrorMessage,
  });

  final ImServerEnvironment environment;
  final ImAuthSession? session;
  final ImConnectionState connectionState;
  final bool isSubmittingAuth;
  final String? authErrorMessage;

  bool get isSignedIn => session != null;

  ImSessionSnapshot copyWith({
    ImServerEnvironment? environment,
    ImAuthSession? session,
    bool clearSession = false,
    ImConnectionState? connectionState,
    bool? isSubmittingAuth,
    String? authErrorMessage,
    bool clearAuthError = false,
  }) {
    return ImSessionSnapshot(
      environment: environment ?? this.environment,
      session: clearSession ? null : (session ?? this.session),
      connectionState: connectionState ?? this.connectionState,
      isSubmittingAuth: isSubmittingAuth ?? this.isSubmittingAuth,
      authErrorMessage: clearAuthError
          ? null
          : (authErrorMessage ?? this.authErrorMessage),
    );
  }
}

final class ImClientAuthException implements Exception {
  const ImClientAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}
