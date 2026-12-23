import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';
import 'package:test/test.dart';

void main() {
  test(
    'concurrent refreshCredentials calls coalesce into a single HTTP request and rotate cleanly',
    () async {
      final userId = UserId(UuidBytesCodec.generateV4());
      final deviceId = DeviceId(UuidBytesCodec.generateV4());
      final store = InMemorySecureCredentialStore();
      await store.saveCredentials(
        ImStoredCredentials(
          userId: userId,
          deviceId: deviceId,
          accessToken: 'expired-access-1',
          accessTokenExpiresAtMs:
              DateTime.now().subtract(const Duration(minutes: 1)).millisecondsSinceEpoch,
          refreshCredential: 'refresh-v1',
          revocationCredential: 'im-revoke-v1.test',
          revocationCredentialExpiresAtMs:
              DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
        ),
      );

      var refreshCount = 0;
      String? activeRefreshToken = 'refresh-v1';
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((HttpRequest req) async {
        final rawBody = await utf8.decoder.bind(req).join();
        final body = jsonDecode(rawBody) as Map<String, Object?>;
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/api/device-credentials/refresh') {
          refreshCount++;
          // Simulate server latency so concurrent callers overlap in flight.
          await Future<void>.delayed(const Duration(milliseconds: 60));
          if (body['refreshCredential'] != activeRefreshToken) {
            // Simulates server-side refresh-token reuse revocation.
            req.response.statusCode = 401;
            req.response.write(jsonEncode({'error': 'reused_refresh_token'}));
          } else {
            activeRefreshToken = 'refresh-v2';
            req.response.write(
              jsonEncode({
                'userID': userId.rawValue.toUpperCase(),
                'deviceID': deviceId.rawValue.toUpperCase(),
                'accessToken': 'fresh-access-2',
                'accessTokenExpiresAtMilliseconds': DateTime.now()
                    .add(const Duration(minutes: 15))
                    .millisecondsSinceEpoch,
                'refreshCredential': 'refresh-v2',
                'revocationCredential': 'im-revoke-v1.test',
                'revocationCredentialExpiresAtMilliseconds': DateTime.now()
                    .add(const Duration(days: 30))
                    .millisecondsSinceEpoch,
              }),
            );
          }
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final env = ImServerEnvironment(
        name: 'loopback',
        accountBaseUri: Uri.parse('http://127.0.0.1:${server.port}'),
        gatewayHost: '127.0.0.1',
        gatewayPort: 1,
        useTls: false,
      );
      final repo = HttpImAuthRepository(credentialStore: store);

      // Fire 5 concurrent refresh calls simultaneously.
      final results = await Future.wait([
        repo.refreshCredentials(env),
        repo.refreshCredentials(env),
        repo.refreshCredentials(env),
        repo.refreshCredentials(env),
        repo.refreshCredentials(env),
      ]);

      expect(refreshCount, 1);
      for (final creds in results) {
        expect(creds.accessToken, 'fresh-access-2');
        expect(creds.refreshCredential, 'refresh-v2');
        expect(creds.pendingRefreshOperationId, isNull);
      }

      // A follow-up call right after rotation must reuse the fresh token without
      // hitting the server again.
      final cached = await repo.refreshCredentials(env);
      expect(refreshCount, 1);
      expect(cached.accessToken, 'fresh-access-2');
    },
  );

  test(
    'transient refresh failure persists operationID and retries idempotently with the same operationID',
    () async {
      final userId = UserId(UuidBytesCodec.generateV4());
      final deviceId = DeviceId(UuidBytesCodec.generateV4());
      final store = InMemorySecureCredentialStore();
      await store.saveCredentials(
        ImStoredCredentials(
          userId: userId,
          deviceId: deviceId,
          accessToken: 'expired-access-1',
          accessTokenExpiresAtMs:
              DateTime.now().subtract(const Duration(minutes: 1)).millisecondsSinceEpoch,
          refreshCredential: 'refresh-v1',
          revocationCredential: 'im-revoke-v1.test',
          revocationCredentialExpiresAtMs:
              DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
        ),
      );

      final seenOpIds = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((HttpRequest req) async {
        final rawBody = await utf8.decoder.bind(req).join();
        final body = jsonDecode(rawBody) as Map<String, Object?>;
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/api/device-credentials/refresh') {
          seenOpIds.add(body['operationID']! as String);
          if (seenOpIds.length == 1) {
            req.response.statusCode = 503;
            req.response.write(jsonEncode({'error': 'temporary_unavailable'}));
          } else {
            req.response.write(
              jsonEncode({
                'userID': userId.rawValue.toUpperCase(),
                'deviceID': deviceId.rawValue.toUpperCase(),
                'accessToken': 'fresh-access-2',
                'accessTokenExpiresAtMilliseconds': DateTime.now()
                    .add(const Duration(minutes: 15))
                    .millisecondsSinceEpoch,
                'refreshCredential': 'refresh-v2',
                'revocationCredential': 'im-revoke-v1.test',
                'revocationCredentialExpiresAtMilliseconds': DateTime.now()
                    .add(const Duration(days: 30))
                    .millisecondsSinceEpoch,
              }),
            );
          }
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final env = ImServerEnvironment(
        name: 'loopback',
        accountBaseUri: Uri.parse('http://127.0.0.1:${server.port}'),
        gatewayHost: '127.0.0.1',
        gatewayPort: 1,
        useTls: false,
      );
      final repo = HttpImAuthRepository(credentialStore: store);

      await expectLater(
        repo.refreshCredentials(env),
        throwsA(isA<ImClientAuthException>()),
      );

      // Pending operationID must remain persisted after a 503 failure.
      final mid = await store.loadCredentials();
      expect(mid, isNotNull);
      expect(mid!.pendingRefreshOperationId, isNotNull);
      expect(mid.isAccessTokenExpired(), isTrue);

      // Second attempt must reuse the exact same operationID.
      final recovered = await repo.refreshCredentials(env);
      expect(seenOpIds.length, 2);
      expect(seenOpIds[1], seenOpIds[0]);
      expect(recovered.accessToken, 'fresh-access-2');
      expect(recovered.pendingRefreshOperationId, isNull);
    },
  );

  test(
    'HTTP 401 refresh rejection deletes credentials and invalidates ImClientSessionController',
    () async {
      final userId = UserId(UuidBytesCodec.generateV4());
      final deviceId = DeviceId(UuidBytesCodec.generateV4());
      final store = InMemorySecureCredentialStore();
      await store.saveCredentials(
        ImStoredCredentials(
          userId: userId,
          deviceId: deviceId,
          accessToken: 'expired-access-1',
          accessTokenExpiresAtMs:
              DateTime.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch,
          refreshCredential: 'refresh-revoked',
          revocationCredential: 'im-revoke-v1.test',
          revocationCredentialExpiresAtMs:
              DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
        ),
      );

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((HttpRequest req) async {
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/api/profile/me') {
          req.response.write(
            jsonEncode({
              'publicIdentity': {
                'handle': 'alice',
                'displayName': 'Alice',
                'accountKind': 'regular',
              },
            }),
          );
        } else if (req.uri.path == '/api/device-credentials/refresh') {
          req.response.statusCode = 401;
          req.response.write(jsonEncode({'error': 'device_revoked'}));
        } else {
          req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final env = ImServerEnvironment(
        name: 'loopback',
        accountBaseUri: Uri.parse('http://127.0.0.1:${server.port}'),
        gatewayHost: '127.0.0.1',
        gatewayPort: 1,
        useTls: false,
      );
      final repo = HttpImAuthRepository(credentialStore: store);
      final controller = ImClientSessionController(
        authRepository: repo,
        initialEnvironment: env,
      );
      addTearDown(controller.dispose);

      expect(await controller.restorePersistedSession(), isTrue);
      expect(controller.state.isSignedIn, isTrue);

      final invalidated = controller.stream.firstWhere((s) => !s.isSignedIn);

      await expectLater(
        repo.refreshCredentials(env, rejectedAccessToken: 'expired-access-1'),
        throwsA(isA<ImClientAuthException>()),
      );

      final nextState = await invalidated.timeout(const Duration(seconds: 2));
      expect(nextState.isSignedIn, isFalse);
      expect(nextState.authErrorMessage, '登录会话已失效，请重新登录');
      expect(await store.loadCredentials(), isNull);
    },
  );
}
