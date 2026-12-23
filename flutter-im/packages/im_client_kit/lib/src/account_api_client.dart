import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';

final class DeviceSessionSummary {
  const DeviceSessionSummary({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.createdAtMs,
    required this.lastActiveAtMs,
    required this.isCurrentDevice,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final int createdAtMs;
  final int lastActiveAtMs;
  final bool isCurrentDevice;
}

/// Real `IMServer` HTTP client for public identity lookup (`/api/public-identities/resolve`)
/// and active device sessions (`/api/devices`).
final class ImAccountApiClient {
  ImAccountApiClient({
    required this.environment,
    required this.credentialStore,
    required this.authRepository,
    ImHttpClient Function(ImServerEnvironment environment)? httpClientFactory,
  }) : _httpClientFactory =
           httpClientFactory ?? ((env) => ImHttpClient(environment: env));

  final ImServerEnvironment environment;
  final ImSecureCredentialStore credentialStore;
  final HttpImAuthRepository authRepository;
  final ImHttpClient Function(ImServerEnvironment environment)
      _httpClientFactory;

  Future<ImStoredCredentials> _requireFreshCredentials() async {
    var creds = await credentialStore.loadCredentials();
    if (creds == null) {
      throw StateError('未登录或凭据已失效');
    }
    if (creds.isAccessTokenExpired()) {
      creds = await authRepository.refreshCredentials(environment);
    }
    return creds;
  }

  /// Resolves an exact `@publicHandle` via `GET /api/public-identities/resolve`.
  Future<PublicIdentity?> resolvePublicHandle(PublicHandle handle) async {
    final creds = await _requireFreshCredentials();
    final http = _httpClientFactory(environment);
    try {
      final response = await http.send(
        method: 'GET',
        path: '/api/public-identities/resolve',
        queryParameters: <String, String>{'handle': handle.rawValue},
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
      );
      if (response.statusCode == 404) {
        return null;
      }
      if (response.statusCode != 200 || !response.isJson) {
        throw ImHttpException(
          '查找公开账号失败',
          statusCode: response.statusCode,
        );
      }
      final json = response.decodeJsonObject();
      final identityMap = json['identity'] is Map<String, Object?>
          ? json['identity']! as Map<String, Object?>
          : (json['publicIdentity'] is Map<String, Object?>
                ? json['publicIdentity']! as Map<String, Object?>
                : json);
      final rawUserId = _extractRawValue(identityMap['userID']) ?? '';
      final rawHandle =
          _extractRawValue(identityMap['handle']) ?? handle.rawValue;
      final displayName =
          (identityMap['displayName'] as String?) ?? '@$rawHandle';
      final kindStr = (identityMap['accountKind'] as String?) ?? 'regular';
      return PublicIdentity(
        userId: UserId(rawUserId),
        handle: PublicHandle(rawHandle),
        displayName: displayName,
        accountKind: AccountKind.fromWireValue(kindStr) ?? AccountKind.regular,
      );
    } finally {
      http.close();
    }
  }

  /// Lists active logged-in devices for the current account via `GET /api/devices`.
  Future<List<DeviceSessionSummary>> listDevices({int pageSize = 50}) async {
    final creds = await _requireFreshCredentials();
    final http = _httpClientFactory(environment);
    try {
      final response = await http.send(
        method: 'GET',
        path: '/api/devices',
        queryParameters: <String, String>{'pageSize': '$pageSize'},
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
      );
      if (response.statusCode != 200 || !response.isJson) {
        throw ImHttpException(
          '获取设备列表失败',
          statusCode: response.statusCode,
        );
      }
      final json = response.decodeJsonObject();
      final rawSessions = json['sessions'];
      if (rawSessions is! List<dynamic>) {
        return const <DeviceSessionSummary>[];
      }
      return [
        for (final item in rawSessions)
          if (item is Map<String, Object?>)
            DeviceSessionSummary(
              deviceId: _extractRawValue(item['deviceID']) ?? '',
              deviceName: (item['deviceName'] as String?) ?? '未知设备',
              platform: (item['platform'] as String?) ?? 'Unknown',
              createdAtMs: (item['createdAtMilliseconds'] as num?)?.toInt() ?? 0,
              lastActiveAtMs:
                  (item['lastActiveAtMilliseconds'] as num?)?.toInt() ?? 0,
              isCurrentDevice: (item['isCurrentDevice'] as bool?) ?? false,
            ),
      ];
    } finally {
      http.close();
    }
  }

  String? _extractRawValue(Object? field) => switch (field) {
    final String s => s,
    final Map<String, Object?> m when m['rawValue'] is String =>
      m['rawValue']! as String,
    _ => null,
  };
}
