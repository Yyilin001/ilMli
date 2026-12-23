import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';
import 'operation_fingerprint.dart';

/// Baseline relationship & block snapshot returned by
/// `GET /api/social/targets/{targetUserID}/baseline`.
final class SocialTargetBaseline {
  const SocialTargetBaseline({
    required this.actorUserId,
    required this.targetUserId,
    required this.relationshipState,
    required this.relationshipRevision,
    required this.isBlocked,
    required this.blockRevision,
    this.requestedByUserId,
  });

  final UserId actorUserId;
  final UserId targetUserId;
  final String relationshipState; // 'none' | 'pending' | 'accepted'
  final UserId? requestedByUserId;
  final int relationshipRevision;
  final bool isBlocked;
  final int blockRevision;
}

/// Client for server-authoritative friend relationships, user blocks,
/// and direct-room creation:
/// - `GET /api/social/targets/{targetUserID}/baseline`
/// - `POST /api/social/operations/submit`
/// - `POST /api/direct-room-operations/submit`
final class ImSocialOperationClient {
  ImSocialOperationClient({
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
    if (creds == null) throw StateError('未登录');
    if (creds.isAccessTokenExpired()) {
      creds = await authRepository.refreshCredentials(environment);
    }
    return creds;
  }

  Future<SocialTargetBaseline> loadBaseline(UserId targetUserId) async {
    final creds = await _validCredentials();
    final targetUpper = targetUserId.rawValue.toUpperCase();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/social/targets/$targetUpper/baseline',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      throw StateError('读取好友状态基线失败 (HTTP ${resp.statusCode})');
    }
    final json = resp.decodeJsonObject();
    final requestedRaw = _extractRawId(json['requestedByUserID']);
    return SocialTargetBaseline(
      actorUserId: UserId(_extractRawId(json['actorUserID']) ?? creds.userId.rawValue),
      targetUserId: UserId(_extractRawId(json['targetUserID']) ?? targetUpper),
      relationshipState: json['relationshipState'] as String? ?? 'none',
      requestedByUserId: requestedRaw != null ? UserId(requestedRaw) : null,
      relationshipRevision: (json['relationshipRevision'] as num?)?.toInt() ?? 0,
      isBlocked: json['isBlocked'] as bool? ?? false,
      blockRevision: (json['blockRevision'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> sendFriendRequest(UserId targetUserId) =>
      _submitRelationshipAction(targetUserId, 'request');

  Future<void> acceptFriendRequest(UserId targetUserId) =>
      _submitRelationshipAction(targetUserId, 'accept');

  Future<void> rejectFriendRequest(UserId targetUserId) =>
      _submitRelationshipAction(targetUserId, 'reject');

  Future<void> removeFriend(UserId targetUserId) =>
      _submitRelationshipAction(targetUserId, 'remove');

  Future<void> blockUser(UserId targetUserId) =>
      _submitBlockAction(targetUserId, 'block');

  Future<void> unblockUser(UserId targetUserId) =>
      _submitBlockAction(targetUserId, 'unblock');

  Future<void> _submitRelationshipAction(
    UserId targetUserId,
    String action,
  ) async {
    final creds = await _validCredentials();
    final baseline = await loadBaseline(targetUserId);
    final opId = UuidBytesCodec.generateV4().toUpperCase();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(minutes: 5).inMilliseconds;

    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/social/operations/submit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'identity': ImOperationIdentityJson.userPair(
          actorUserId: creds.userId,
          targetUserId: targetUserId,
          kind: 'relationship',
          operationId: opId,
        ),
        'action': <String, Object?>{
          'relationship': <String, Object?>{'_0': action},
        },
        'expectedRevision': baseline.relationshipRevision,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('好友操作失败 (HTTP ${resp.statusCode})');
    }
    _assertReceiptApplied(resp.decodeJsonObject(), '好友操作');
  }

  Future<void> _submitBlockAction(UserId targetUserId, String action) async {
    final creds = await _validCredentials();
    final baseline = await loadBaseline(targetUserId);
    final opId = UuidBytesCodec.generateV4().toUpperCase();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(seconds: 60).inMilliseconds;

    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/social/operations/submit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'identity': ImOperationIdentityJson.userPair(
          actorUserId: creds.userId,
          targetUserId: targetUserId,
          kind: 'userBlock',
          operationId: opId,
        ),
        'action': <String, Object?>{
          'userBlock': <String, Object?>{'_0': action},
        },
        'expectedRevision': baseline.blockRevision,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('拉黑操作失败 (HTTP ${resp.statusCode})');
    }
    _assertReceiptApplied(resp.decodeJsonObject(), '拉黑操作');
  }

  /// Opens or retrieves the canonical 1:1 direct room with [targetUserId].
  Future<RoomId?> openDirectRoom(UserId targetUserId) async {
    final creds = await _validCredentials();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(minutes: 5).inMilliseconds;
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/direct-room-operations/submit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'actorUserID': <String, Object?>{
          'rawValue': creds.userId.rawValue.toUpperCase(),
        },
        'operationID': <String, Object?>{
          'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
        },
        'targetUserID': <String, Object?>{
          'rawValue': targetUserId.rawValue.toUpperCase(),
        },
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('发起私聊会话失败 (HTTP ${resp.statusCode})');
    }
    final json = resp.decodeJsonObject();
    final receipt = (json['receipt'] as Map<String, Object?>?)?['_0']
            as Map<String, Object?>? ??
        json['receipt'] as Map<String, Object?>?;
    final outcome = receipt?['outcome'] as Map<String, Object?>?;
    final opened = outcome?['opened'] as Map<String, Object?>? ??
        outcome?['created'] as Map<String, Object?>? ??
        outcome?['resolved'] as Map<String, Object?>?;
    final roomIdRaw =
        _extractRawId(opened?['roomID']) ?? _extractRawId(outcome?['roomID']);
    return roomIdRaw != null ? RoomId(roomIdRaw) : null;
  }

  static void _assertReceiptApplied(Map<String, Object?> json, String label) {
    final receipt = (json['receipt'] as Map<String, Object?>?)?['_0']
            as Map<String, Object?>? ??
        json['receipt'] as Map<String, Object?>?;
    final outcome = receipt?['outcome'] as Map<String, Object?>?;
    if (outcome != null && outcome.containsKey('rejected')) {
      throw StateError('$label被服务端拒绝: ${outcome['rejected']}');
    }
  }

  static String? _extractRawId(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    if (value is Map<String, Object?>) {
      final raw = value['rawValue'];
      if (raw is String && raw.isNotEmpty) return raw;
    }
    return null;
  }
}
