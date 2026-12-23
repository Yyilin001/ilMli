import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:im_protocol/im_protocol.dart';

import 'server_time_anchor.dart';

final class ImHttpResponse {
  const ImHttpResponse({
    required this.statusCode,
    required this.headers,
    required this.bodyBytes,
  });

  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;

  bool get isJson {
    final contentType = headers['content-type']?.toLowerCase() ?? '';
    return contentType.contains('application/json');
  }

  Map<String, Object?> decodeJsonObject() {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Expected JSON object response');
    }
    return decoded;
  }
}

final class ImHttpException implements Exception {
  const ImHttpException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'ImHttpException(${statusCode == null ? '' : 'HTTP $statusCode: '}$message)';
}

/// Policy-enforced `dart:io` HTTP client aligned with Swift `HTTPRouteRegistry`.
///
/// Guarantees:
/// - Rejects any route not registered in [HttpRouteRegistry].
/// - Enforces streaming `maximumResponseBytes` caps before allocating memory.
/// - Never automatically replays requests.
final class ImHttpClient {
  ImHttpClient({
    required this.environment,
    Set<String>? allowSelfSignedHosts,
    this.requestTimeout = const Duration(seconds: 15),
  }) : _client = HttpClient() {
    _client.connectionTimeout = requestTimeout;
    final trustedHosts = allowSelfSignedHosts ??
        <String>{
          if (environment.allowSelfSignedTls &&
              environment.accountBaseUri.host.isNotEmpty)
            environment.accountBaseUri.host,
        };
    if (trustedHosts.isNotEmpty) {
      _client.badCertificateCallback =
          (X509Certificate cert, String host, int port) =>
              trustedHosts.contains(host);
    }
  }

  final ImServerEnvironment environment;
  final Duration requestTimeout;
  final HttpClient _client;
  bool _closed = false;

  Future<ImHttpResponse> sendJson({
    required String method,
    required String path,
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
    Object? jsonBody,
    String? accessToken,
    String? deviceId,
  }) {
    final encoded = jsonBody == null
        ? null
        : Uint8List.fromList(utf8.encode(jsonEncode(jsonBody)));
    return send(
      method: method,
      path: path,
      queryParameters: queryParameters,
      headers: <String, String>{
        if (encoded != null) 'Content-Type': 'application/json',
        ...?headers,
      },
      bodyBytes: encoded,
      accessToken: accessToken,
      deviceId: deviceId,
    );
  }

  Future<ImHttpResponse> send({
    required String method,
    required String path,
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
    Uint8List? bodyBytes,
    String? accessToken,
    String? deviceId,
    void Function(int receivedBytes, int totalBytes)? onReceiveProgress,
  }) async {
    if (_closed) {
      throw const ImHttpException('ImHttpClient is closed');
    }

    final policy = HttpRouteRegistry.policy(method, path);
    if (policy == null) {
      throw ImHttpException('Unregistered HTTP route: $method $path');
    }
    if (policy.requiresAccountScope &&
        (accessToken == null ||
            accessToken.isEmpty ||
            deviceId == null ||
            deviceId.isEmpty)) {
      throw ImHttpException(
        'Route $method $path requires account Authorization and X-IM-Device-ID',
      );
    }

    var uri = environment.resolveHttpPath(path);
    if (queryParameters != null && queryParameters.isNotEmpty) {
      uri = uri.replace(queryParameters: queryParameters);
    }

    final request = await _client
        .openUrl(policy.method, uri)
        .timeout(requestTimeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    request.headers.set(HttpHeaders.pragmaHeader, 'no-cache');

    if (accessToken != null && accessToken.isNotEmpty) {
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
    }
    if (deviceId != null && deviceId.isNotEmpty) {
      request.headers.set('X-IM-Device-ID', deviceId);
    }
    if (headers != null) {
      headers.forEach(request.headers.set);
    }
    if (bodyBytes != null) {
      request.contentLength = bodyBytes.length;
      request.add(bodyBytes);
    }

    final response = await request.close().timeout(requestTimeout);
    final responseHeaders = <String, String>{};
    response.headers.forEach((name, values) {
      responseHeaders[name.toLowerCase()] = values.join(', ');
    });

    final expectedBytes = response.contentLength;
    final cap = policy.maximumResponseBytes;
    if (expectedBytes > cap && policy.kind != HttpRouteKind.byteTransfer) {
      await response.drain<void>();
      throw ImHttpException(
        'Response Content-Length $expectedBytes exceeds route cap $cap',
        statusCode: response.statusCode,
      );
    }

    final builder = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in response.timeout(requestTimeout)) {
      received += chunk.length;
      if (policy.kind != HttpRouteKind.byteTransfer && received > cap) {
        throw ImHttpException(
          'Response body exceeded route cap $cap bytes',
          statusCode: response.statusCode,
        );
      }
      builder.add(chunk);
      onReceiveProgress?.call(received, expectedBytes);
    }

    ImServerTimeAnchor.shared.observeHttpDateHeader(responseHeaders['date']);

    return ImHttpResponse(
      statusCode: response.statusCode,
      headers: responseHeaders,
      bodyBytes: builder.takeBytes(),
    );
  }

  Future<ImHttpResponse> postJson({
    required String path,
    required Map<String, Object?> body,
    String? accessToken,
    String? deviceId,
  }) {
    final encoded = Uint8List.fromList(utf8.encode(jsonEncode(body)));
    return send(
      method: 'POST',
      path: path,
      headers: const <String, String>{'Content-Type': 'application/json'},
      bodyBytes: encoded,
      accessToken: accessToken,
      deviceId: deviceId,
    );
  }

  void close({bool force = false}) {
    if (!_closed) {
      _closed = true;
      _client.close(force: force);
    }
  }
}
