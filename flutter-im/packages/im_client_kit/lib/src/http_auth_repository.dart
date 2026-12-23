import 'dart:async';
import 'dart:convert';

import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_client.dart';
import 'repositories.dart';
import 'session_models.dart';

/// Persisted sensitive device credentials stored in iOS Keychain / Android Keystore.
final class ImStoredCredentials {
  const ImStoredCredentials({
    required this.userId,
    required this.deviceId,
    required this.accessToken,
    required this.accessTokenExpiresAtMs,
    required this.refreshCredential,
    required this.revocationCredential,
    required this.revocationCredentialExpiresAtMs,
    this.pendingRefreshOperationId,
  });

  final UserId userId;
  final DeviceId deviceId;
  final String accessToken;
  final int accessTokenExpiresAtMs;
  final String refreshCredential;
  final String revocationCredential;
  final int revocationCredentialExpiresAtMs;

  /// Persisted `operationID` for an in-progress `/api/device-credentials/refresh`
  /// rotation so network retries reuse the exact same idempotency key and never
  /// trigger server-side refresh-token reuse revocation.
  final String? pendingRefreshOperationId;

  bool isAccessTokenExpired({
    DateTime? now,
    Duration leeway = const Duration(seconds: 30),
  }) {
    if (pendingRefreshOperationId != null &&
        pendingRefreshOperationId!.isNotEmpty) {
      return true;
    }
    final cutoffMs = (now ?? DateTime.now()).add(leeway).millisecondsSinceEpoch;
    return accessTokenExpiresAtMs <= cutoffMs;
  }

  ImStoredCredentials copyWith({
    UserId? userId,
    DeviceId? deviceId,
    String? accessToken,
    int? accessTokenExpiresAtMs,
    String? refreshCredential,
    String? revocationCredential,
    int? revocationCredentialExpiresAtMs,
    String? pendingRefreshOperationId,
    bool clearPendingRefreshOperationId = false,
  }) => ImStoredCredentials(
    userId: userId ?? this.userId,
    deviceId: deviceId ?? this.deviceId,
    accessToken: accessToken ?? this.accessToken,
    accessTokenExpiresAtMs:
        accessTokenExpiresAtMs ?? this.accessTokenExpiresAtMs,
    refreshCredential: refreshCredential ?? this.refreshCredential,
    revocationCredential: revocationCredential ?? this.revocationCredential,
    revocationCredentialExpiresAtMs:
        revocationCredentialExpiresAtMs ?? this.revocationCredentialExpiresAtMs,
    pendingRefreshOperationId: clearPendingRefreshOperationId
        ? null
        : (pendingRefreshOperationId ?? this.pendingRefreshOperationId),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'userID': userId.rawValue,
    'deviceID': deviceId.rawValue,
    'accessToken': accessToken,
    'accessTokenExpiresAtMilliseconds': accessTokenExpiresAtMs,
    'refreshCredential': refreshCredential,
    'revocationCredential': revocationCredential,
    'revocationCredentialExpiresAtMilliseconds':
        revocationCredentialExpiresAtMs,
    if (pendingRefreshOperationId != null)
      'pendingRefreshOperationID': pendingRefreshOperationId,
  };

  factory ImStoredCredentials.fromJson(Map<String, Object?> json) {
    final rawOpId = json['pendingRefreshOperationID'];
    return ImStoredCredentials(
      userId: UserId(json['userID']! as String),
      deviceId: DeviceId(json['deviceID']! as String),
      accessToken: json['accessToken']! as String,
      accessTokenExpiresAtMs:
          (json['accessTokenExpiresAtMilliseconds']! as num).toInt(),
      refreshCredential: json['refreshCredential']! as String,
      revocationCredential: json['revocationCredential']! as String,
      revocationCredentialExpiresAtMs:
          (json['revocationCredentialExpiresAtMilliseconds']! as num).toInt(),
      pendingRefreshOperationId: rawOpId is String && rawOpId.trim().isNotEmpty
          ? rawOpId.trim()
          : null,
    );
  }
}

/// Abstract secure storage boundary (backed by `flutter_secure_storage` in the Flutter app).
abstract interface class ImSecureCredentialStore {
  Future<DeviceId> loadOrCreateDeviceId();
  Future<ImStoredCredentials?> loadCredentials();
  Future<void> saveCredentials(ImStoredCredentials credentials);
  Future<void> deleteCredentials();
}

final class InMemorySecureCredentialStore implements ImSecureCredentialStore {
  DeviceId? _deviceId;
  ImStoredCredentials? _credentials;

  @override
  Future<DeviceId> loadOrCreateDeviceId() async {
    return _deviceId ??= DeviceId(UuidBytesCodec.generateV4());
  }

  @override
  Future<ImStoredCredentials?> loadCredentials() async => _credentials;

  @override
  Future<void> saveCredentials(ImStoredCredentials credentials) async {
    _credentials = credentials;
  }

  @override
  Future<void> deleteCredentials() async {
    _credentials = null;
  }
}

/// Real `IMServer` HTTP authentication & device credential issuer matching
/// `AccountAuthentication.swift` and `HTTPDeviceCredentialIssuer.swift`.
final class HttpImAuthRepository
    implements ImAuthRepository, ImSessionInvalidationSource {
  HttpImAuthRepository({
    required this.credentialStore,
    this.deviceName = 'Flutter Device',
    this.platformLabel = 'Flutter',
    ImHttpClient Function(ImServerEnvironment environment)? httpClientFactory,
  }) : _httpClientFactory =
           httpClientFactory ??
           ((env) => ImHttpClient(environment: env));

  final ImSecureCredentialStore credentialStore;
  final String deviceName;
  final String platformLabel;
  final ImHttpClient Function(ImServerEnvironment environment)
      _httpClientFactory;

  final StreamController<String> _sessionInvalidatedController =
      StreamController<String>.broadcast();
  Future<ImStoredCredentials>? _inFlightRefresh;

  @override
  Stream<String> get sessionInvalidated =>
      _sessionInvalidatedController.stream;

  void notifySessionInvalidated(String message) {
    if (!_sessionInvalidatedController.isClosed) {
      _sessionInvalidatedController.add(message);
    }
  }

  static final RegExp _accountHandlePattern = RegExp(r'^[A-Za-z0-9_-]{3,64}$');

  void _validateAccountAndPassword(String accountHandle, String password) {
    if (!_accountHandlePattern.hasMatch(accountHandle)) {
      throw const ImClientAuthException(
        '登录账号需为 3–64 位字母、数字、下划线或连字符',
      );
    }
    final pwBytes = utf8.encode(password);
    if (pwBytes.length < 12 || pwBytes.length > 1024 || pwBytes.contains(0)) {
      throw const ImClientAuthException('密码长度需为 12–1024 字节且不含空字符');
    }
  }

  @override
  Future<ImAuthSession> signInWithPassword({
    required ImServerEnvironment environment,
    required String accountHandle,
    required String password,
  }) async {
    _validateAccountAndPassword(accountHandle, password);
    final deviceId = await credentialStore.loadOrCreateDeviceId();
    final http = _httpClientFactory(environment);
    try {
      final assertion = await _requestAssertion(
        http: http,
        path: '/api/account-auth/password/assertion',
        body: <String, Object?>{
          'accountHandle': accountHandle,
          'password': password,
          'deviceID': deviceId.rawValue.toUpperCase(),
        },
      );
      final creds = await _issueDeviceCredentials(
        http: http,
        deviceId: deviceId,
        accountAssertion: assertion,
      );
      await credentialStore.saveCredentials(creds);
      final identity = await _fetchOwnProfile(
        http: http,
        credentials: creds,
        fallbackName: accountHandle,
      );
      return ImAuthSession(
        identity: identity,
        accountHandle: accountHandle,
        deviceId: creds.deviceId.rawValue,
        environment: environment,
      );
    } finally {
      http.close();
    }
  }

  @override
  Future<ImAuthSession> registerWithPassword({
    required ImServerEnvironment environment,
    required String accountHandle,
    required String password,
    required PublicHandle publicHandle,
    required String displayName,
  }) async {
    _validateAccountAndPassword(accountHandle, password);
    final deviceId = await credentialStore.loadOrCreateDeviceId();
    final http = _httpClientFactory(environment);
    try {
      final assertion = await _requestAssertion(
        http: http,
        path: '/api/account-auth/password/register',
        body: <String, Object?>{
          'accountHandle': accountHandle,
          'password': password,
          'deviceID': deviceId.rawValue.toUpperCase(),
          'publicHandle': publicHandle.rawValue,
          'displayName': displayName.trim(),
        },
      );
      final creds = await _issueDeviceCredentials(
        http: http,
        deviceId: deviceId,
        accountAssertion: assertion,
      );
      await credentialStore.saveCredentials(creds);
      final identity = PublicIdentity(
        userId: creds.userId,
        handle: publicHandle,
        displayName: displayName.trim(),
      );
      return ImAuthSession(
        identity: identity,
        accountHandle: accountHandle,
        deviceId: creds.deviceId.rawValue,
        environment: environment,
      );
    } finally {
      http.close();
    }
  }

  /// Refreshes expired access token using persisted `refreshCredential`.
  ///
  /// Serializes concurrent callers (single-flight) and persists the in-progress
  /// `operationID` before sending the HTTP request so neither concurrent API
  /// calls nor transient network retries ever trigger server-side refresh-token
  /// reuse revocation (`DeviceCredentialService`).
  Future<ImStoredCredentials> refreshCredentials(
    ImServerEnvironment environment, {
    String? rejectedAccessToken,
  }) async {
    while (true) {
      final active = _inFlightRefresh;
      if (active != null) {
        final refreshed = await active;
        if (rejectedAccessToken == null ||
            refreshed.accessToken != rejectedAccessToken) {
          return refreshed;
        }
        continue;
      }

      final future = _performSerializedRefresh(
        environment,
        rejectedAccessToken: rejectedAccessToken,
      );
      _inFlightRefresh = future;
      try {
        return await future;
      } finally {
        if (identical(_inFlightRefresh, future)) {
          _inFlightRefresh = null;
        }
      }
    }
  }

  Future<ImStoredCredentials> _performSerializedRefresh(
    ImServerEnvironment environment, {
    String? rejectedAccessToken,
  }) async {
    final current = await credentialStore.loadCredentials();
    if (current == null) {
      notifySessionInvalidated('本地登录凭据已失效，请重新登录');
      throw const ImClientAuthException('本地无有效登录凭据，请重新登录');
    }
    // Another caller may already have rotated credentials right before we
    // acquired the single-flight slot. Reuse them without calling `/refresh`.
    if (current.pendingRefreshOperationId == null &&
        !current.isAccessTokenExpired() &&
        (rejectedAccessToken == null ||
            current.accessToken != rejectedAccessToken)) {
      return current;
    }

    final operationId =
        current.pendingRefreshOperationId ??
        UuidBytesCodec.generateV4().toUpperCase();
    if (current.pendingRefreshOperationId == null) {
      await credentialStore.saveCredentials(
        current.copyWith(pendingRefreshOperationId: operationId),
      );
    }

    final http = _httpClientFactory(environment);
    try {
      final response = await http.postJson(
        path: '/api/device-credentials/refresh',
        body: <String, Object?>{
          'userID': current.userId.rawValue.toUpperCase(),
          'deviceID': current.deviceId.rawValue.toUpperCase(),
          'refreshCredential': current.refreshCredential,
          'revocationCredential': current.revocationCredential,
          'operationID': operationId,
        },
      );
      if (response.statusCode == 401 || response.statusCode == 403) {
        await credentialStore.deleteCredentials();
        notifySessionInvalidated('登录会话已失效，请重新登录');
        throw const ImClientAuthException('登录会话已失效，请重新登录');
      }
      if (response.statusCode != 200 || !response.isJson) {
        throw ImClientAuthException('刷新凭证失败 (HTTP ${response.statusCode})');
      }
      final body = response.decodeJsonObject();
      final rotated = ImStoredCredentials(
        userId: UserId((body['userID'] as String?) ?? current.userId.rawValue),
        deviceId: DeviceId(
          (body['deviceID'] as String?) ?? current.deviceId.rawValue,
        ),
        accessToken: body['accessToken']! as String,
        accessTokenExpiresAtMs:
            (body['accessTokenExpiresAtMilliseconds']! as num).toInt(),
        refreshCredential:
            (body['refreshCredential'] as String?) ?? current.refreshCredential,
        revocationCredential:
            (body['revocationCredential'] as String?) ??
            current.revocationCredential,
        revocationCredentialExpiresAtMs:
            (body['revocationCredentialExpiresAtMilliseconds'] as num?)
                ?.toInt() ??
            current.revocationCredentialExpiresAtMs,
        pendingRefreshOperationId: null,
      );
      await credentialStore.saveCredentials(rotated);
      return rotated;
    } finally {
      http.close();
    }
  }

  @override
  Future<void> signOut(ImAuthSession session) async {
    final stored = await credentialStore.loadCredentials();
    if (stored != null) {
      final http = _httpClientFactory(session.environment);
      try {
        await http.postJson(
          path: '/api/devices/revoke-current',
          body: const <String, Object?>{},
          accessToken: stored.accessToken,
          deviceId: stored.deviceId.rawValue.toUpperCase(),
        );
      } catch (_) {
        // Best-effort remote revoke; always clear local credentials.
      } finally {
        http.close();
      }
    }
    await credentialStore.deleteCredentials();
  }

  @override
  Future<ImAuthSession?> restoreSession({
    required ImServerEnvironment environment,
  }) async {
    var creds = await credentialStore.loadCredentials();
    if (creds == null) {
      return null;
    }
    if (creds.isAccessTokenExpired()) {
      try {
        creds = await refreshCredentials(environment);
      } catch (_) {
        return null;
      }
    }
    final http = _httpClientFactory(environment);
    try {
      final identity = await _fetchOwnProfile(
        http: http,
        credentials: creds,
        fallbackName: 'im_user',
      );
      return ImAuthSession(
        identity: identity,
        accountHandle: identity.handle.rawValue,
        deviceId: creds.deviceId.rawValue,
        environment: environment,
      );
    } finally {
      http.close();
    }
  }

  Future<String> _requestAssertion({
    required ImHttpClient http,
    required String path,
    required Map<String, Object?> body,
  }) async {
    final response = await http.postJson(path: path, body: body);
    if (response.statusCode == 200 && response.isJson) {
      final json = response.decodeJsonObject();
      final assertion = json['accountAssertion'];
      if (assertion is String && assertion.trim().isNotEmpty) {
        return assertion;
      }
      throw const ImClientAuthException('服务端返回的认证断言格式无效');
    }
    if (response.statusCode == 401) {
      throw const ImClientAuthException('账号或密码不正确');
    }
    if (response.statusCode == 409 && response.isJson) {
      final code = response.decodeJsonObject()['code'];
      if (code == 'account_handle_taken') {
        throw const ImClientAuthException('该登录账号已被注册');
      }
      if (code == 'public_handle_taken') {
        throw const ImClientAuthException('该公开 ID 已被占用');
      }
    }
    if (response.statusCode == 429) {
      throw const ImClientAuthException('请求过于频繁，请稍后再试');
    }
    throw ImClientAuthException('认证服务异常 (HTTP ${response.statusCode})');
  }

  Future<ImStoredCredentials> _issueDeviceCredentials({
    required ImHttpClient http,
    required DeviceId deviceId,
    required String accountAssertion,
  }) async {
    final canonicalDeviceId = deviceId.rawValue.toUpperCase();
    final operationId = UuidBytesCodec.generateV4().toUpperCase();
    final proof = DeviceRegistrationCancellationProof.generate();
    final issueBeforeMs =
        DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch;
    // Swift `IMCore.DeviceID` encodes/decodes as `{"rawValue": "<UUID>"}` inside
    // `DeviceRegistrationCancellation`, while top-level `deviceID` is a String.
    final cancellation = <String, Object?>{
      'deviceID': <String, Object?>{'rawValue': canonicalDeviceId},
      'operationID': operationId,
      'proof': proof.rawValue,
      'issueBeforeMilliseconds': issueBeforeMs,
    };

    final response = await http.postJson(
      path: '/api/device-credentials',
      body: <String, Object?>{
        'accountAssertion': accountAssertion,
        'deviceID': canonicalDeviceId,
        'operationID': operationId,
        'cancellation': cancellation,
        'deviceName': deviceName,
        'platform': platformLabel,
      },
    );
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ImClientAuthException('账户断言已被拒绝，请重新登录');
    }
    if (response.statusCode == 409) {
      throw const ImClientAuthException(
        '该账号活跃设备数已达上限或存在设备注册冲突 (HTTP 409)，请先在其他已登录设备的「我的 → 设备管理」中移除旧设备后重试',
      );
    }
    if (response.statusCode != 200 || !response.isJson) {
      throw ImClientAuthException('设备凭据签发失败 (HTTP ${response.statusCode})');
    }

    final json = response.decodeJsonObject();
    final creds = ImStoredCredentials.fromJson(json);
    if (creds.deviceId != deviceId) {
      throw const ImClientAuthException('服务端签发设备与本地设备不匹配');
    }
    final echoed = json['registrationCancellation'];
    if (echoed is Map<String, Object?>) {
      final echoedOp = (echoed['operationID'] as String?)?.toUpperCase();
      if (echoedOp != operationId || echoed['proof'] != proof.rawValue) {
        throw const ImClientAuthException('服务端取消确认材料不匹配');
      }
    }
    return creds;
  }

  Future<PublicIdentity> _fetchOwnProfile({
    required ImHttpClient http,
    required ImStoredCredentials credentials,
    required String fallbackName,
  }) async {
    try {
      final response = await http.send(
        method: 'GET',
        path: '/api/profile/me',
        accessToken: credentials.accessToken,
        deviceId: credentials.deviceId.rawValue.toUpperCase(),
      );
      if (response.statusCode == 200 && response.isJson) {
        final json = response.decodeJsonObject();
        final identityMap = json['publicIdentity'] is Map<String, Object?>
            ? json['publicIdentity']! as Map<String, Object?>
            : json;
        final rawHandleField = identityMap['handle'] ?? identityMap['publicHandle'];
        final rawHandle = switch (rawHandleField) {
          final String s => s,
          final Map<String, Object?> m when m['rawValue'] is String =>
            m['rawValue']! as String,
          _ => fallbackName,
        };
        final displayName =
            (identityMap['displayName'] as String?) ?? fallbackName;
        final kindStr = (identityMap['accountKind'] as String?) ?? 'regular';
        return PublicIdentity(
          userId: credentials.userId,
          handle: PublicHandle.tryParse(rawHandle) ?? PublicHandle('im_user'),
          displayName: displayName,
          accountKind:
              AccountKind.fromWireValue(kindStr) ?? AccountKind.regular,
        );
      }
    } catch (_) {
      // Fallback below if profile endpoint temporarily unavailable.
    }
    return PublicIdentity(
      userId: credentials.userId,
      handle: PublicHandle.tryParse(fallbackName) ?? PublicHandle('im_user'),
      displayName: fallbackName,
    );
  }
}
