import 'dart:typed_data';

import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';
import 'live_sync_service.dart';
import 'operation_fingerprint.dart';

/// Combined snapshot of server-authoritative account privacy & activity preferences.
final class AccountPrivacyPreferences {
  const AccountPrivacyPreferences({
    this.allowsDirectReadReceipts = true,
    this.allowsGroupReadReceipts = true,
    this.allowsOnlinePresence = true,
    this.allowsTypingIndicators = true,
    this.strangerMessagePermission = 'allow',
    this.userAddPermission = 'allow',
    this.readReceiptRevision = 0,
    this.liveActivityRevision = 0,
    this.strangerMessageRevision = 0,
    this.userAddRevision = 0,
  });

  final bool allowsDirectReadReceipts;
  final bool allowsGroupReadReceipts;
  final bool allowsOnlinePresence;
  final bool allowsTypingIndicators;
  final String strangerMessagePermission;
  final String userAddPermission;
  final int readReceiptRevision;
  final int liveActivityRevision;
  final int strangerMessageRevision;
  final int userAddRevision;
}

/// Cloud custom sticker metadata returned by `GET /api/me/stickers`.
final class AccountStickerSummary {
  const AccountStickerSummary({
    required this.stickerId,
    required this.contentType,
    required this.byteCount,
    this.shortcuts = const <String>[],
    required this.createdAtMs,
  });

  final String stickerId;
  final String contentType;
  final int byteCount;
  final List<String> shortcuts;
  final int createdAtMs;
}

/// Summary item returned by `POST /api/rooms/{roomID}/resources/query`.
final class RoomResourceSummary {
  const RoomResourceSummary({
    required this.messageId,
    required this.mediaId,
    required this.displayName,
    required this.contentType,
    required this.byteCount,
    required this.createdAtMs,
  });

  final MessageId messageId;
  final MediaId mediaId;
  final String displayName;
  final String contentType;
  final int byteCount;
  final int createdAtMs;
}

/// Client for server-authoritative profile updates, privacy preferences,
/// and remote device revocation:
/// - `GET /api/profile/me` & `PUT /api/profile/me`
/// - `GET /api/account-preferences/{kind}/baseline` & `POST /api/account-preferences/operations/submit`
/// - `GET /api/devices/revocation-baseline` & `POST /api/devices/remote-revocations/submit`
final class ImAccountSettingsClient {
  ImAccountSettingsClient({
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

  /// Updates the signed-in user's display name via `PUT /api/profile/me`.
  Future<void> updateDisplayName(String displayName) =>
      updateProfile(displayName: displayName);

  /// Updates the signed-in user's display name and/or avatar via `PUT /api/profile/me`.
  Future<void> updateProfile({
    String? displayName,
    MediaId? avatarMediaId,
    bool removeAvatar = false,
  }) async {
    final trimmed = displayName?.trim();
    if ((trimmed == null || trimmed.isEmpty) &&
        avatarMediaId == null &&
        !removeAvatar) {
      throw ArgumentError('资料修改内容不能为空');
    }
    final creds = await _validCredentials();

    final meResp = await _http.sendJson(
      method: 'GET',
      path: '/api/profile/me',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (meResp.statusCode != 200) {
      throw StateError('读取个人资料基线失败 (HTTP ${meResp.statusCode})');
    }
    final meJson = meResp.decodeJsonObject();
    final revision = _extractRevision(meJson['revision']);
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(minutes: 5).inMilliseconds;

    final displayNamePatch = trimmed != null && trimmed.isNotEmpty
        ? <String, Object?>{'set': <String, Object?>{'_0': trimmed}}
        : <String, Object?>{'unchanged': <String, Object?>{}};
    final avatarPatch = removeAvatar
        ? <String, Object?>{'remove': <String, Object?>{}}
        : avatarMediaId != null
        ? <String, Object?>{
            'set': <String, Object?>{
              '_0': <String, Object?>{
                'mediaID': <String, Object?>{
                  'rawValue': avatarMediaId.rawValue.toUpperCase(),
                },
              },
            },
          }
        : <String, Object?>{'unchanged': <String, Object?>{}};

    final putResp = await _http.sendJson(
      method: 'PUT',
      path: '/api/profile/me',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'operation_id': UuidBytesCodec.generateV4().toUpperCase(),
        'expected_revision': revision,
        'patch': <String, Object?>{
          'displayName': displayNamePatch,
          'avatar': avatarPatch,
        },
        'first_submission_deadline_ms': deadlineMs,
      },
    );
    if (putResp.statusCode != 200) {
      throw StateError('更新个人资料失败 (HTTP ${putResp.statusCode})');
    }
    final putJson = putResp.decodeJsonObject();
    final receipt = putJson['receipt'] as Map<String, Object?>?;
    final outcome = receipt?['outcome'] as Map<String, Object?>?;
    if (outcome != null && outcome.containsKey('rejected')) {
      throw StateError('服务端拒绝更新个人资料：${outcome['rejected']}');
    }
  }

  /// Loads all four server-authoritative privacy preference baselines in parallel.
  Future<AccountPrivacyPreferences> loadPrivacyPreferences() async {
    final creds = await _validCredentials();
    final results = await Future.wait(<Future<Map<String, Object?>?>>[
      _loadPrefBaseline(creds, 'readReceiptPreference'),
      _loadPrefBaseline(creds, 'liveActivityPreference'),
      _loadPrefBaseline(creds, 'strangerMessagePreference'),
      _loadPrefBaseline(creds, 'userAddPreference'),
    ]);

    final rr = results[0];
    final la = results[1];
    final sm = results[2];
    final ua = results[3];

    final rrVal = (rr?['value'] as Map<String, Object?>?)?['readReceipt']
        as Map<String, Object?>?;
    final laVal = (la?['value'] as Map<String, Object?>?)?['liveActivity']
        as Map<String, Object?>?;
    final smVal = (sm?['value'] as Map<String, Object?>?)?['strangerMessage']
        as Map<String, Object?>?;
    final uaVal = (ua?['value'] as Map<String, Object?>?)?['userAdd']
        as Map<String, Object?>?;

    return AccountPrivacyPreferences(
      allowsDirectReadReceipts:
          rrVal?['allowsDirectReadReceipts'] as bool? ?? true,
      allowsGroupReadReceipts:
          rrVal?['allowsGroupReadReceipts'] as bool? ?? true,
      allowsOnlinePresence: laVal?['allowsOnlinePresence'] as bool? ?? true,
      allowsTypingIndicators: laVal?['allowsTypingIndicators'] as bool? ?? true,
      strangerMessagePermission: smVal?['_0'] as String? ?? 'allow',
      userAddPermission: uaVal?['_0'] as String? ?? 'allow',
      readReceiptRevision: (rr?['revision'] as num?)?.toInt() ?? 0,
      liveActivityRevision: (la?['revision'] as num?)?.toInt() ?? 0,
      strangerMessageRevision: (sm?['revision'] as num?)?.toInt() ?? 0,
      userAddRevision: (ua?['revision'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> setReadReceiptPreference({
    required bool allowsDirectReadReceipts,
    required bool allowsGroupReadReceipts,
  }) async {
    await _submitPreference(
      kind: 'readReceiptPreference',
      valueJson: <String, Object?>{
        'readReceipt': <String, Object?>{
          'allowsDirectReadReceipts': allowsDirectReadReceipts,
          'allowsGroupReadReceipts': allowsGroupReadReceipts,
        },
      },
    );
  }

  Future<void> setLiveActivityPreference({
    required bool allowsOnlinePresence,
    required bool allowsTypingIndicators,
  }) async {
    await _submitPreference(
      kind: 'liveActivityPreference',
      valueJson: <String, Object?>{
        'liveActivity': <String, Object?>{
          'allowsOnlinePresence': allowsOnlinePresence,
          'allowsTypingIndicators': allowsTypingIndicators,
        },
      },
    );
  }

  Future<void> setStrangerMessagePermission(String permission) async {
    await _submitPreference(
      kind: 'strangerMessagePreference',
      valueJson: <String, Object?>{
        'strangerMessage': <String, Object?>{'_0': permission},
      },
    );
  }

  Future<void> setUserAddPermission(String permission) async {
    await _submitPreference(
      kind: 'userAddPreference',
      valueJson: <String, Object?>{
        'userAdd': <String, Object?>{'_0': permission},
      },
    );
  }

  /// Changes the account password via `POST /api/account-auth/password/change`.
  Future<void> changePassword({
    required String accountHandle,
    required String currentPassword,
    required String newPassword,
  }) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/account-auth/password/change',
      jsonBody: <String, Object?>{
        'accountHandle': accountHandle.trim(),
        'deviceID': creds.deviceId.rawValue.toUpperCase(),
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    if (resp.statusCode == 401) {
      throw StateError('当前密码不正确');
    }
    if (resp.statusCode != 204 && resp.statusCode != 200) {
      throw StateError('修改密码失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Sets or rotates the account recovery code via `POST /api/account-auth/password/recovery-code`.
  Future<void> setRecoveryCode({
    required String accountHandle,
    required String currentPassword,
    required String recoveryCode,
  }) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/account-auth/password/recovery-code',
      jsonBody: <String, Object?>{
        'accountHandle': accountHandle.trim(),
        'deviceID': creds.deviceId.rawValue.toUpperCase(),
        'currentPassword': currentPassword,
        'recoveryCode': recoveryCode.trim(),
      },
    );
    if (resp.statusCode == 401) {
      throw StateError('当前密码不正确');
    }
    if (resp.statusCode != 204 && resp.statusCode != 200) {
      throw StateError('设置恢复码失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Recovers an account password using its recovery code via
  /// `POST /api/account-auth/password/recover`.
  Future<void> recoverPassword({
    required String accountHandle,
    required String recoveryCode,
    required String newPassword,
  }) async {
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/account-auth/password/recover',
      jsonBody: <String, Object?>{
        'accountHandle': accountHandle.trim(),
        'recoveryCode': recoveryCode.trim().toLowerCase(),
        'newPassword': newPassword,
      },
    );
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw StateError('恢复码或账号不正确');
    }
    if (resp.statusCode != 204 && resp.statusCode != 200) {
      throw StateError('找回密码失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Lists cloud favorites via `GET /api/me/favorites`.
  Future<List<LiveFavoriteRecord>> listFavorites() async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/me/favorites',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      return const <LiveFavoriteRecord>[];
    }
    final json = resp.decodeJsonObject();
    final items = json['items'] as List<Object?>? ?? const <Object?>[];
    final out = <LiveFavoriteRecord>[];
    for (final raw in items) {
      if (raw is! Map<String, Object?>) continue;
      final parsed = _parseFavorite(raw);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  /// Saves a message to cloud favorites via `PUT /api/me/favorites/{UUID}`.
  Future<LiveFavoriteRecord> createFavorite({
    required RoomId roomId,
    required MessageId messageId,
    int revision = 1,
  }) async {
    final creds = await _validCredentials();
    final favId = UuidBytesCodec.generateV4().toUpperCase();
    final resp = await _http.sendJson(
      method: 'PUT',
      path: '/api/me/favorites/$favId',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'roomID': <String, Object?>{'rawValue': roomId.rawValue.toUpperCase()},
        'messageID': <String, Object?>{
          'rawValue': messageId.rawValue.toUpperCase(),
        },
        'revision': revision < 1 ? 1 : revision,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('收藏消息失败 (HTTP ${resp.statusCode})');
    }
    final parsed = _parseFavorite(resp.decodeJsonObject());
    if (parsed == null) {
      throw StateError('服务端返回了无效的收藏快照');
    }
    return parsed;
  }

  /// Deletes a cloud favorite via `DELETE /api/me/favorites/{UUID}`.
  Future<void> deleteFavorite(String favoriteId) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'DELETE',
      path: '/api/me/favorites/${favoriteId.toUpperCase()}',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 204 && resp.statusCode != 200 && resp.statusCode != 410) {
      throw StateError('删除收藏失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Lists custom account stickers via `GET /api/me/stickers`.
  Future<List<AccountStickerSummary>> listStickers() async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/me/stickers',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      return const <AccountStickerSummary>[];
    }
    final json = resp.decodeJsonObject();
    final items = json['items'] as List<Object?>? ?? const <Object?>[];
    final out = <AccountStickerSummary>[];
    for (final raw in items) {
      if (raw is! Map<String, Object?>) continue;
      final id = raw['id'] as String?;
      if (id == null || id.isEmpty) continue;
      final shortcuts = (raw['shortcuts'] as List<Object?>? ?? const [])
          .whereType<String>()
          .toList();
      out.add(
        AccountStickerSummary(
          stickerId: id.toUpperCase(),
          contentType: (raw['contentType'] as String?) ?? 'image/png',
          byteCount: (raw['byteCount'] as num?)?.toInt() ?? 0,
          shortcuts: shortcuts,
          createdAtMs: (raw['createdAtMS'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return out;
  }

  /// Saves an image message attachment as a custom sticker via `PUT /api/me/stickers/{UUID}`.
  Future<void> saveStickerFromMessage({
    required RoomId roomId,
    required MessageId messageId,
    required MediaId mediaId,
    List<String> shortcuts = const <String>[],
  }) async {
    final creds = await _validCredentials();
    final stickerId = UuidBytesCodec.generateV4().toUpperCase();
    final resp = await _http.sendJson(
      method: 'PUT',
      path: '/api/me/stickers/$stickerId',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'source': <String, Object?>{
          'message': <String, Object?>{
            'roomID': <String, Object?>{
              'rawValue': roomId.rawValue.toUpperCase(),
            },
            'messageID': <String, Object?>{
              'rawValue': messageId.rawValue.toUpperCase(),
            },
            'mediaID': <String, Object?>{
              'rawValue': mediaId.rawValue.toUpperCase(),
            },
          },
        },
        'shortcuts': shortcuts,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('保存表情失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Deletes a custom sticker via `DELETE /api/me/stickers/{UUID}`.
  Future<void> deleteSticker(String stickerId) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'DELETE',
      path: '/api/me/stickers/${stickerId.toUpperCase()}',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 204 && resp.statusCode != 200 && resp.statusCode != 404) {
      throw StateError('删除表情失败 (HTTP ${resp.statusCode})');
    }
  }

  /// Downloads raw bytes for a custom sticker via `GET /api/me/stickers/{UUID}/content`.
  Future<Uint8List?> downloadStickerBytes(String stickerId) async {
    final creds = await _validCredentials();
    final resp = await _http.send(
      method: 'GET',
      path: '/api/me/stickers/${stickerId.toUpperCase()}/content',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
      return null;
    }
    return Uint8List.fromList(resp.bodyBytes);
  }

  /// Submits a server-side forward plan via `POST /api/forward-plans/submit`,
  /// preserving original media attachments (images/videos/files/voice) across rooms.
  Future<void> forwardMessages({
    required List<({RoomId roomId, MessageId messageId})> sources,
    required List<RoomId> targetRoomIds,
  }) async {
    if (sources.isEmpty || targetRoomIds.isEmpty) return;
    final creds = await _validCredentials();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(seconds: 60).inMilliseconds;
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/forward-plans/submit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'actorUserID': <String, Object?>{
          'rawValue': creds.userId.rawValue.toUpperCase(),
        },
        'command': <String, Object?>{
          'operationID': <String, Object?>{
            'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
          },
          'sources': [
            for (final s in sources)
              <String, Object?>{
                'roomID': <String, Object?>{
                  'rawValue': s.roomId.rawValue.toUpperCase(),
                },
                'messageID': <String, Object?>{
                  'rawValue': s.messageId.rawValue.toUpperCase(),
                },
              },
          ],
          'targetRoomIDs': [
            for (final r in targetRoomIds)
              <String, Object?>{'rawValue': r.rawValue.toUpperCase()},
          ],
        },
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('转发消息失败 (HTTP ${resp.statusCode})');
    }
  }

  static LiveFavoriteRecord? _parseFavorite(Map<String, Object?> json) {
    final id = json['id'] as String?;
    if (id == null || id.isEmpty) return null;
    final source = json['source'] as Map<String, Object?>?;
    final roomRaw = _extractRawId(source?['roomID']);
    final msgRaw = _extractRawId(source?['messageID']);
    final attachments = json['attachments'] as List<Object?>? ?? const [];
    return LiveFavoriteRecord(
      favoriteId: id.toUpperCase(),
      sourceRoomId: roomRaw != null ? RoomId(roomRaw) : null,
      sourceMessageId: msgRaw != null ? MessageId(msgRaw) : null,
      senderName: (json['senderName'] as String?) ?? '',
      sourceName: (json['sourceName'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      attachmentCount: attachments.length,
      savedAtMs: (json['savedAtMS'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Updates the cloud contact remark for [targetUserId] via
  /// `GET/PUT /api/profile-presentations/contact-aliases/{target}`.
  Future<void> setContactRemark({
    required UserId targetUserId,
    required String? remarkName,
  }) async {
    final creds = await _validCredentials();
    final targetUpper = targetUserId.rawValue.toUpperCase();
    final getResp = await _http.sendJson(
      method: 'GET',
      path: '/api/profile-presentations/contact-aliases/$targetUpper',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    int? expectedRev;
    if (getResp.statusCode == 200) {
      final snap = getResp.decodeJsonObject();
      final rawRev = snap['revision'] ??
          (snap['alias'] as Map<String, Object?>?)?['revision'];
      final parsed = _extractRevision(rawRev);
      if (parsed > 0) expectedRev = parsed;
    }
    final normalized = remarkName?.trim();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(minutes: 5).inMilliseconds;
    final putResp = await _http.sendJson(
      method: 'PUT',
      path: '/api/profile-presentations/contact-aliases/$targetUpper',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'ownerUserID': <String, Object?>{
          'rawValue': creds.userId.rawValue.toUpperCase(),
        },
        'targetUserID': <String, Object?>{'rawValue': targetUpper},
        'operationID': <String, Object?>{
          'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
        },
        if (expectedRev != null) 'expectedRevision': expectedRev,
        if (normalized != null && normalized.isNotEmpty)
          'remarkName': normalized,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (putResp.statusCode != 200) {
      throw StateError('更新联系人备注失败 (HTTP ${putResp.statusCode})');
    }
  }

  /// Updates the signed-in user's own group nickname in [roomId] via
  /// `GET/PUT /api/profile-presentations/groups/{room}/nickname`.
  Future<void> setGroupNickname({
    required RoomId roomId,
    required String? nickname,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final getResp = await _http.sendJson(
      method: 'GET',
      path: '/api/profile-presentations/groups/$roomUpper/nickname',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    int? expectedRev;
    if (getResp.statusCode == 200) {
      final snap = getResp.decodeJsonObject();
      final rawRev = snap['revision'] ??
          (snap['presentation'] as Map<String, Object?>?)?['revision'];
      final parsed = _extractRevision(rawRev);
      if (parsed > 0) expectedRev = parsed;
    }
    final normalized = nickname?.trim();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(minutes: 5).inMilliseconds;
    final putResp = await _http.sendJson(
      method: 'PUT',
      path: '/api/profile-presentations/groups/$roomUpper/nickname',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'actorUserID': <String, Object?>{
          'rawValue': creds.userId.rawValue.toUpperCase(),
        },
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'operationID': <String, Object?>{
          'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
        },
        if (expectedRev != null) 'expectedRevision': expectedRev,
        if (normalized != null && normalized.isNotEmpty) 'nickname': normalized,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (putResp.statusCode != 200) {
      throw StateError('更新群昵称失败 (HTTP ${putResp.statusCode})');
    }
  }

  /// Queries cloud media & file resources for [roomId] via
  /// `POST /api/rooms/{roomID}/resources/query`.
  Future<List<RoomResourceSummary>> queryRoomResources({
    required RoomId roomId,
    String category = 'all',
    int limit = 50,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/rooms/$roomUpper/resources/query',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'category': category,
        'limit': limit.clamp(1, 100),
      },
    );
    if (resp.statusCode != 200) {
      return const <RoomResourceSummary>[];
    }
    final json = resp.decodeJsonObject();
    final items = json['items'] as List<Object?>? ?? const <Object?>[];
    final out = <RoomResourceSummary>[];
    for (final raw in items) {
      if (raw is! Map<String, Object?>) continue;
      final desc = raw['descriptor'] as Map<String, Object?>?;
      final msgIdRaw = _extractRawId(raw['messageID']);
      final mediaIdRaw =
          _extractRawId((desc?['key'] as Map<String, Object?>?)?['mediaID']) ??
          _extractRawId(raw['mediaID']);
      if (msgIdRaw == null || mediaIdRaw == null) continue;
      out.add(
        RoomResourceSummary(
          messageId: MessageId(msgIdRaw),
          mediaId: MediaId(mediaIdRaw),
          displayName: (desc?['displayName'] as String?) ?? '媒体文件',
          contentType:
              (desc?['contentType'] as String?) ?? 'application/octet-stream',
          byteCount: (desc?['byteCount'] as num?)?.toInt() ?? 0,
          createdAtMs:
              (raw['serverCreatedAtMilliseconds'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return out;
  }

  static String? _extractRawId(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    if (value is Map<String, Object?>) {
      final raw = value['rawValue'];
      if (raw is String && raw.isNotEmpty) return raw;
    }
    return null;
  }

  /// Remotely revokes another signed-in device via
  /// `GET /api/devices/revocation-baseline` -> `POST /api/devices/remote-revocations/submit`.
  Future<void> revokeRemoteDevice(DeviceId targetDeviceId) async {
    final creds = await _validCredentials();
    final baselineResp = await _http.sendJson(
      method: 'GET',
      path: '/api/devices/revocation-baseline',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (baselineResp.statusCode != 200) {
      throw StateError('读取设备吊销基线失败 (HTTP ${baselineResp.statusCode})');
    }
    final baselineJson = baselineResp.decodeJsonObject();
    final expiresAtMs = (baselineJson['expiresAtMilliseconds'] as num?)?.toInt() ??
        (DateTime.now().millisecondsSinceEpoch + 60000);

    final submitResp = await _http.sendJson(
      method: 'POST',
      path: '/api/devices/remote-revocations/submit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'operationID': UuidBytesCodec.generateV4().toUpperCase(),
        'baseline': baselineJson,
        'selection': <String, Object?>{
          'device': <String, Object?>{
            '_0': <String, Object?>{
              'rawValue': targetDeviceId.rawValue.toUpperCase(),
            },
          },
        },
        'firstSubmissionDeadlineMilliseconds': expiresAtMs,
      },
    );
    if (submitResp.statusCode != 200) {
      throw StateError('下线远程设备失败 (HTTP ${submitResp.statusCode})');
    }
  }

  Future<Map<String, Object?>?> _loadPrefBaseline(
    ImStoredCredentials creds,
    String kind,
  ) async {
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/account-preferences/$kind/baseline',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) return null;
    return resp.decodeJsonObject();
  }

  Future<void> _submitPreference({
    required String kind,
    required Map<String, Object?> valueJson,
  }) async {
    final creds = await _validCredentials();
    final baseline = await _loadPrefBaseline(creds, kind);
    final revision = (baseline?['revision'] as num?)?.toInt() ?? 0;
    final opId = UuidBytesCodec.generateV4().toUpperCase();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(seconds: 60).inMilliseconds;

    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/account-preferences/operations/submit',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'identity': ImOperationIdentityJson.account(
          accountId: creds.userId,
          kind: kind,
          operationId: opId,
        ),
        'value': valueJson,
        'expectedRevision': revision,
        'firstSubmissionDeadlineMilliseconds': deadlineMs,
      },
    );
    if (resp.statusCode != 200) {
      throw StateError('更新隐私设置失败 (HTTP ${resp.statusCode})');
    }
    final json = resp.decodeJsonObject();
    final receipt = (json['receipt'] as Map<String, Object?>?)?['_0']
            as Map<String, Object?>? ??
        json['receipt'] as Map<String, Object?>?;
    final outcome = receipt?['outcome'] as Map<String, Object?>?;
    if (outcome != null && outcome.containsKey('rejected')) {
      throw StateError('隐私设置被服务端拒绝: ${outcome['rejected']}');
    }
  }

  static int _extractRevision(Object? raw) {
    if (raw is num) return raw.toInt();
    if (raw is Map<String, Object?> && raw['rawValue'] is num) {
      return (raw['rawValue']! as num).toInt();
    }
    return 0;
  }
}
