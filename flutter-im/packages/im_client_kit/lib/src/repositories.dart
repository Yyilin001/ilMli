import 'dart:async';

import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'session_models.dart';

/// Optional source of terminal session-invalidation events (e.g. device revoked
/// or refresh token rejected with HTTP 401/403) so [ImClientSessionController]
/// transitions cleanly back to the sign-in screen instead of leaving the app
/// stuck inside the workspace without credentials.
abstract interface class ImSessionInvalidationSource {
  Stream<String> get sessionInvalidated;
}

/// Authentication repository boundary implemented in Phase 2 against `/api/account-auth/*`.
abstract interface class ImAuthRepository {
  Future<ImAuthSession> signInWithPassword({
    required ImServerEnvironment environment,
    required String accountHandle,
    required String password,
  });

  Future<ImAuthSession> registerWithPassword({
    required ImServerEnvironment environment,
    required String accountHandle,
    required String password,
    required PublicHandle publicHandle,
    required String displayName,
  });

  Future<void> signOut(ImAuthSession session);

  /// Restores a previously persisted device session on cold start, if any.
  Future<ImAuthSession?> restoreSession({
    required ImServerEnvironment environment,
  });
}

/// Realtime TLS transport boundary implemented in Phase 2 against `Protocol/im_realtime`.
abstract interface class ImRealtimeTransport {
  Stream<ImConnectionState> get connectionStates;
  Stream<ImFrame> get incomingFrames;

  Future<void> connect(ImAuthSession session);
  Future<void> sendFrame(ImFrame frame);
  Future<void> disconnect();
}

/// Conversation sync & messaging boundary implemented in Phase 2.
abstract interface class ImConversationRepository {
  Future<void> triggerIncrementalSync();
}

/// Contacts & social invitation boundary implemented in Phase 2.
abstract interface class ImContactsRepository {
  Future<PublicIdentity?> resolvePublicHandle(PublicHandle handle);
}

/// Media upload/download & range streaming boundary implemented in Phase 2.
abstract interface class ImResourceRepository {
  Future<int> computeCacheByteCount();
  Future<void> clearCacheOlderThan(Duration? maxAge);
}

/// LiveKit + CallKit/ConnectionService call signaling coordinator boundary.
abstract interface class ImCallCoordinator {
  Future<void> syncActiveCallAfterReconnect();
}

/// Pure Dart form validation rules aligned with `SignInView.swift` and `IMCore`.
abstract final class ImAuthInputValidator {
  static String? validate({
    required PasswordAuthMode mode,
    required String accountHandle,
    required String password,
    String publicHandle = '',
    String displayName = '',
  }) {
    final trimmedAccount = accountHandle.trim();
    if (trimmedAccount.isEmpty) {
      return '请输入登录账号';
    }
    if (password.length < 8) {
      return '密码至少需要 8 位字符';
    }
    if (mode == PasswordAuthMode.register) {
      if (PublicHandle.tryParse(publicHandle.trim()) == null) {
        return '公开 ID 需为 3–32 位小写字母、数字或下划线';
      }
      final trimmedName = displayName.trim();
      if (trimmedName.isEmpty) {
        return '请输入昵称';
      }
      try {
        PublicIdentity(
          userId: UserId('00000000-0000-4000-8000-000000000000'),
          handle: PublicHandle(publicHandle.trim()),
          displayName: trimmedName,
        );
      } on PublicIdentityValidationException {
        return '昵称格式无效或超过 80 字节';
      }
    }
    return null;
  }
}

/// Local preview repository used during Phase 0 UI shell bring-up and widget tests.
final class PreviewAuthRepository implements ImAuthRepository {
  PreviewAuthRepository({this.simulatedLatency = Duration.zero});

  final Duration simulatedLatency;

  @override
  Future<ImAuthSession> signInWithPassword({
    required ImServerEnvironment environment,
    required String accountHandle,
    required String password,
  }) async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }
    final normalizedHandle = _derivePreviewHandle(accountHandle);
    return ImAuthSession(
      identity: PublicIdentity(
        userId: UserId('11111111-1111-4111-8111-111111111111'),
        handle: normalizedHandle,
        displayName: accountHandle.trim(),
      ),
      accountHandle: accountHandle.trim(),
      deviceId: 'flutter-preview-device',
      environment: environment,
    );
  }

  @override
  Future<ImAuthSession> registerWithPassword({
    required ImServerEnvironment environment,
    required String accountHandle,
    required String password,
    required PublicHandle publicHandle,
    required String displayName,
  }) async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }
    return ImAuthSession(
      identity: PublicIdentity(
        userId: UserId('22222222-2222-4222-8222-222222222222'),
        handle: publicHandle,
        displayName: displayName.trim(),
      ),
      accountHandle: accountHandle.trim(),
      deviceId: 'flutter-preview-device',
      environment: environment,
    );
  }

  @override
  Future<void> signOut(ImAuthSession session) async {}

  @override
  Future<ImAuthSession?> restoreSession({
    required ImServerEnvironment environment,
  }) async => null;

  PublicHandle _derivePreviewHandle(String input) {
    final cleaned = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final padded = cleaned.length < 3 ? '${cleaned}_im' : cleaned;
    final capped = padded.length > 32 ? padded.substring(0, 32) : padded;
    return PublicHandle.tryParse(capped) ?? PublicHandle('im_user');
  }
}

/// Pure Dart reactive session controller decoupled from Flutter widgets.
final class ImClientSessionController {
  ImClientSessionController({
    required ImAuthRepository authRepository,
    ImServerEnvironment? initialEnvironment,
  }) : _authRepository = authRepository,
       _state = ImSessionSnapshot(
         environment:
             initialEnvironment ?? ImServerEnvironment.defaultTestServer,
       ) {
    if (authRepository is ImSessionInvalidationSource) {
      final source = authRepository as ImSessionInvalidationSource;
      _invalidationSub = source.sessionInvalidated.listen((message) {
        invalidateSession(message: message);
      });
    }
  }

  final ImAuthRepository _authRepository;
  final StreamController<ImSessionSnapshot> _controller =
      StreamController<ImSessionSnapshot>.broadcast();
  StreamSubscription<String>? _invalidationSub;

  ImSessionSnapshot _state;

  ImSessionSnapshot get state => _state;
  Stream<ImSessionSnapshot> get stream => _controller.stream;

  void selectEnvironment(ImServerEnvironment environment) {
    _emit(_state.copyWith(environment: environment, clearAuthError: true));
  }

  Future<bool> signIn({
    required String accountHandle,
    required String password,
  }) async {
    final validationError = ImAuthInputValidator.validate(
      mode: PasswordAuthMode.signIn,
      accountHandle: accountHandle,
      password: password,
    );
    if (validationError != null) {
      _emit(_state.copyWith(authErrorMessage: validationError));
      return false;
    }

    _emit(
      _state.copyWith(
        isSubmittingAuth: true,
        clearAuthError: true,
        connectionState: ImConnectionState.authenticating,
      ),
    );
    try {
      final session = await _authRepository.signInWithPassword(
        environment: _state.environment,
        accountHandle: accountHandle.trim(),
        password: password,
      );
      _emit(
        _state.copyWith(
          session: session,
          isSubmittingAuth: false,
          connectionState: ImConnectionState.connected,
        ),
      );
      return true;
    } catch (error) {
      _emit(
        _state.copyWith(
          isSubmittingAuth: false,
          connectionState: ImConnectionState.disconnected,
          authErrorMessage: error.toString(),
        ),
      );
      return false;
    }
  }

  Future<bool> register({
    required String accountHandle,
    required String password,
    required String publicHandle,
    required String displayName,
  }) async {
    final validationError = ImAuthInputValidator.validate(
      mode: PasswordAuthMode.register,
      accountHandle: accountHandle,
      password: password,
      publicHandle: publicHandle,
      displayName: displayName,
    );
    if (validationError != null) {
      _emit(_state.copyWith(authErrorMessage: validationError));
      return false;
    }

    _emit(
      _state.copyWith(
        isSubmittingAuth: true,
        clearAuthError: true,
        connectionState: ImConnectionState.authenticating,
      ),
    );
    try {
      final session = await _authRepository.registerWithPassword(
        environment: _state.environment,
        accountHandle: accountHandle.trim(),
        password: password,
        publicHandle: PublicHandle(publicHandle.trim()),
        displayName: displayName.trim(),
      );
      _emit(
        _state.copyWith(
          session: session,
          isSubmittingAuth: false,
          connectionState: ImConnectionState.connected,
        ),
      );
      return true;
    } catch (error) {
      _emit(
        _state.copyWith(
          isSubmittingAuth: false,
          connectionState: ImConnectionState.disconnected,
          authErrorMessage: error.toString(),
        ),
      );
      return false;
    }
  }

  Future<void> signOut() async {
    final current = _state.session;
    if (current != null) {
      await _authRepository.signOut(current);
    }
    _emit(
      _state.copyWith(
        clearSession: true,
        connectionState: ImConnectionState.disconnected,
        clearAuthError: true,
      ),
    );
  }

  /// Restores a persisted session on app launch. Returns `true` if restored.
  Future<bool> restorePersistedSession() async {
    try {
      final restored = await _authRepository.restoreSession(
        environment: _state.environment,
      );
      if (restored != null) {
        _emit(
          _state.copyWith(
            session: restored,
            connectionState: ImConnectionState.connected,
            clearAuthError: true,
          ),
        );
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Transitions the controller back to signed-out when persisted device
  /// credentials are missing or terminally rejected by the server.
  void invalidateSession({String? message}) {
    if (_state.session == null && _state.authErrorMessage == message) {
      return;
    }
    _emit(
      _state.copyWith(
        clearSession: true,
        isSubmittingAuth: false,
        connectionState: ImConnectionState.disconnected,
        authErrorMessage: message ?? '登录会话已失效，请重新登录',
      ),
    );
  }

  void _emit(ImSessionSnapshot next) {
    _state = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  Future<void> dispose() async {
    await _invalidationSub?.cancel();
    await _controller.close();
  }
}
