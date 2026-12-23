import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';

/// Client for server-authoritative message edit & withdrawal mutations:
/// - `POST /api/rooms/{roomID}/message-mutations/edit`
/// - `POST /api/rooms/{roomID}/message-mutations/withdraw`
final class ImMessageMutationClient {
  ImMessageMutationClient({
    required this.environment,
    required this.credentialStore,
    required this.authRepository,
    ImHttpClient? httpClient,
  }) : _http = httpClient ?? ImHttpClient(environment: environment);

  final ImServerEnvironment environment;
  final ImSecureCredentialStore credentialStore;
  final HttpImAuthRepository authRepository;
  final ImHttpClient _http;

  Future<ImStoredCredentials> _validCredentials() async {
    var creds = await credentialStore.loadCredentials();
    if (creds == null) {
      throw StateError('未登录');
    }
    if (creds.isAccessTokenExpired()) {
      creds = await authRepository.refreshCredentials(environment);
    }
    return creds;
  }

  /// Edits an existing text message via `MessageEditOperationCommand`.
  Future<void> editMessage({
    required RoomId roomId,
    required MessageId messageId,
    required int expectedMessageRevision,
    required String text,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(hours: 12).inMilliseconds;

    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/rooms/$roomUpper/message-mutations/edit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'actorUserID': <String, Object?>{
          'rawValue': creds.userId.rawValue.toUpperCase(),
        },
        'operationID': <String, Object?>{
          'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
        },
        'messageID': <String, Object?>{
          'rawValue': messageId.rawValue.toUpperCase(),
        },
        'expectedMessageRevision': expectedMessageRevision,
        'text': text,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('编辑消息失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Withdraws an existing message via `MessageWithdrawalOperationCommand`.
  Future<void> withdrawMessage({
    required RoomId roomId,
    required MessageId messageId,
    required int expectedMessageRevision,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(hours: 12).inMilliseconds;

    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/rooms/$roomUpper/message-mutations/withdraw',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'actorUserID': <String, Object?>{
          'rawValue': creds.userId.rawValue.toUpperCase(),
        },
        'operationID': <String, Object?>{
          'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
        },
        'messageID': <String, Object?>{
          'rawValue': messageId.rawValue.toUpperCase(),
        },
        'expectedMessageRevision': expectedMessageRevision,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('撤回消息失败 (HTTP ${resp.statusCode})');
    }
  }
}
