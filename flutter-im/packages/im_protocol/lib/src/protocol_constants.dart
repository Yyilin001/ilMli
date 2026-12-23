/// Matches `Protocol/im_realtime/protocol_version.txt`.
const int imRealtimeProtocolVersion = 1;

/// Client-to-server endpoint configuration injected via `--dart-define` or
/// `--dart-define-from-file`.
final class ImServerEnvironment {
  const ImServerEnvironment({
    required this.name,
    required this.accountBaseUri,
    required this.gatewayHost,
    required this.gatewayPort,
    this.useTls = true,
    this.allowSelfSignedTls = false,
  });

  /// Builds an [ImServerEnvironment] from Dart compile-time defines:
  /// - `IM_ENV_NAME` (default: `默认服务器`)
  /// - `IM_ACCOUNT_BASE_URL` (default: `https://localhost`)
  /// - `IM_GATEWAY_HOST` (default: host from `IM_ACCOUNT_BASE_URL` or `localhost`)
  /// - `IM_GATEWAY_PORT` (default: `7443`)
  /// - `IM_GATEWAY_USE_TLS` (default: `true`)
  /// - `IM_ALLOW_SELF_SIGNED_TLS` (default: `false`)
  factory ImServerEnvironment.fromEnvironment() {
    const rawName = String.fromEnvironment('IM_ENV_NAME', defaultValue: '默认服务器');
    const rawBaseUrl = String.fromEnvironment(
      'IM_ACCOUNT_BASE_URL',
      defaultValue: 'https://localhost',
    );
    const rawGatewayHost = String.fromEnvironment('IM_GATEWAY_HOST');
    const gatewayPort = int.fromEnvironment(
      'IM_GATEWAY_PORT',
      defaultValue: 7443,
    );
    const useTls = bool.fromEnvironment(
      'IM_GATEWAY_USE_TLS',
      defaultValue: true,
    );
    const allowSelfSignedTls = bool.fromEnvironment(
      'IM_ALLOW_SELF_SIGNED_TLS',
      defaultValue: false,
    );

    final trimmedBaseUrl = rawBaseUrl.trim();
    final accountUri = Uri.parse(
      trimmedBaseUrl.isEmpty ? 'https://localhost' : trimmedBaseUrl,
    );
    final trimmedGatewayHost = rawGatewayHost.trim();
    final gatewayHost = trimmedGatewayHost.isNotEmpty
        ? trimmedGatewayHost
        : (accountUri.host.isNotEmpty ? accountUri.host : 'localhost');

    return ImServerEnvironment(
      name: rawName.trim().isEmpty ? '默认服务器' : rawName.trim(),
      accountBaseUri: accountUri,
      gatewayHost: gatewayHost,
      gatewayPort: (gatewayPort >= 1 && gatewayPort <= 65535)
          ? gatewayPort
          : 7443,
      useTls: useTls,
      allowSelfSignedTls: allowSelfSignedTls,
    );
  }

  /// Default environment resolved from compile-time `--dart-define` values.
  static final ImServerEnvironment defaultTestServer =
      ImServerEnvironment.fromEnvironment();

  static final ImServerEnvironment localDevelopment = ImServerEnvironment(
    name: '本地开发',
    accountBaseUri: Uri.parse('http://127.0.0.1:8080'),
    gatewayHost: '127.0.0.1',
    gatewayPort: 7443,
    useTls: false,
  );

  final String name;
  final Uri accountBaseUri;
  final String gatewayHost;
  final int gatewayPort;
  final bool useTls;
  final bool allowSelfSignedTls;

  String get gatewayAuthority => '$gatewayHost:$gatewayPort';

  Uri resolveHttpPath(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return accountBaseUri.replace(path: normalized);
  }
}
