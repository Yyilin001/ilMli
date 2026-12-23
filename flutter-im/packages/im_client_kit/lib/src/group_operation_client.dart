import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';
import 'operation_fingerprint.dart';

/// Pending group join request metadata returned by `GET /api/group-join-requests`.
final class GroupJoinRequestInfo {
  const GroupJoinRequestInfo({
    required this.requestId,
    required this.inviteId,
    required this.roomId,
    required this.applicantUserId,
    this.note,
    required this.state,
    required this.createdAtMs,
  });

  final String requestId;
  final String inviteId;
  final RoomId roomId;
  final UserId applicantUserId;
  final String? note;
  final String state;
  final int createdAtMs;
}

/// Preview metadata returned by `POST /api/group-invites/preview`.
final class GroupInvitePreviewInfo {
  const GroupInvitePreviewInfo({
    required this.inviteId,
    required this.roomId,
    required this.roomTitle,
    required this.expiresAtMs,
    required this.isAlreadyMember,
    this.requestState,
    this.requestId,
  });

  final String inviteId;
  final RoomId roomId;
  final String roomTitle;
  final int expiresAtMs;
  final bool isAlreadyMember;
  final String? requestState;
  final String? requestId;
}

/// Active invite link metadata returned by `GET /api/group-invites?room_id=...`.
final class GroupInviteLinkInfo {
  const GroupInviteLinkInfo({
    required this.inviteId,
    required this.roomId,
    required this.roomTitle,
    required this.token,
    required this.state,
    required this.expiresAtMs,
    required this.maximumApprovedUses,
    required this.approvedUseCount,
  });

  final String inviteId;
  final RoomId roomId;
  final String roomTitle;
  final String token;
  final String state;
  final int expiresAtMs;
  final int maximumApprovedUses;
  final int approvedUseCount;
}

/// Client for server-authoritative group creation & group invite queries:
/// - `POST /api/group-creation-operations/begin`
/// - `POST /api/group-creation-operations/append`
/// - `POST /api/group-creation-operations/finalize`
/// - `GET /api/group-invites?room_id=...`
/// - `POST /api/group-invites/preview`
final class ImGroupOperationClient {
  ImGroupOperationClient({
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

  /// Creates a new standard group room with [title] and optional initial [memberUserIds].
  Future<RoomId> createGroup({
    required String title,
    List<UserId> memberUserIds = const <UserId>[],
  }) async {
    final creds = await _validCredentials();
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError('群名称不能为空');
    }

    // Canonicalize audience: exclude actor, deduplicate, sort by uppercase UUID string
    // matching Swift `UUID.uuidString` lexicographical order.
    final actorUpper = creds.userId.rawValue.toUpperCase();
    final uniqueMembers = <String, UserId>{};
    for (final m in memberUserIds) {
      final upper = m.rawValue.toUpperCase();
      if (upper != actorUpper) {
        uniqueMembers[upper] = UserId(upper);
      }
    }
    final canonicalMembers = uniqueMembers.values.toList()
      ..sort((a, b) => a.rawValue.compareTo(b.rawValue));

    final audienceDigest = ImOperationFingerprint.compute(
      kind: 'groupRoom',
      fields: <ImFingerprintField>[
        ImFingerprintField.text('schema', 'audience-prefix-v1'),
        ImFingerprintField.orderedText(
          'members',
          [for (final m in canonicalMembers) m.rawValue.toLowerCase()],
        ),
      ],
    );

    final opId = UuidBytesCodec.generateV4().toUpperCase();
    final deadlineMs =
        DateTime.now().millisecondsSinceEpoch +
        const Duration(minutes: 5).inMilliseconds;
    const capacityClass = 'standard';

    final identityJson = ImOperationIdentityJson.account(
      accountId: creds.userId,
      kind: 'groupRoom',
      operationId: opId,
    );
    final identityStorageKey = ImOperationIdentityJson.accountStorageKey(
      accountId: creds.userId,
      kind: 'groupRoom',
      operationId: opId,
    );

    final intentJson = <String, Object?>{
      'identity': identityJson,
      'title': normalizedTitle,
      'capacityClass': capacityClass,
      'initialMemberCount': canonicalMembers.length,
      'audienceDigest': audienceDigest.toJson(),
      'firstSubmissionDeadlineMilliseconds': deadlineMs,
    };

    final intentFingerprint = ImOperationFingerprint.compute(
      kind: 'groupRoom',
      fields: <ImFingerprintField>[
        ImFingerprintField.text('identity', identityStorageKey),
        ImFingerprintField.text('title', normalizedTitle),
        ImFingerprintField.text('capacity', capacityClass),
        ImFingerprintField.unsigned('memberCount', canonicalMembers.length),
        ImFingerprintField.bytes('audience', audienceDigest.digest),
        ImFingerprintField.unsigned('deadline', deadlineMs),
      ],
    );

    // 1. Begin
    final beginResp = await _http.sendJson(
      method: 'POST',
      path: '/api/group-creation-operations/begin',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: intentJson,
    );
    if (beginResp.statusCode != 200) {
      throw StateError('创建群聊初始化失败 (HTTP ${beginResp.statusCode})');
    }

    // 2. Append member pages (up to 512 per page)
    const pageSize = 512;
    for (var offset = 0; offset < canonicalMembers.length; offset += pageSize) {
      final end = offset + pageSize < canonicalMembers.length
          ? offset + pageSize
          : canonicalMembers.length;
      final pageMembers = canonicalMembers.sublist(offset, end);
      final pageFingerprint = ImOperationFingerprint.compute(
        kind: 'groupRoom',
        fields: <ImFingerprintField>[
          ImFingerprintField.bytes('intent', intentFingerprint.digest),
          ImFingerprintField.unsigned('offset', offset),
          ImFingerprintField.orderedText(
            'members',
            [for (final m in pageMembers) m.rawValue.toLowerCase()],
          ),
        ],
      );
      final appendResp = await _http.sendJson(
        method: 'POST',
        path: '/api/group-creation-operations/append',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: <String, Object?>{
          'intent': intentJson,
          'offset': offset,
          'memberUserIDs': [
            for (final m in pageMembers) <String, Object?>{'rawValue': m.rawValue},
          ],
          'pageFingerprint': pageFingerprint.toJson(),
        },
      );
      if (appendResp.statusCode != 200) {
        throw StateError('添加群成员页失败 (HTTP ${appendResp.statusCode})');
      }
    }

    // 3. Finalize
    final finalizeResp = await _http.sendJson(
      method: 'POST',
      path: '/api/group-creation-operations/finalize',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: intentJson,
    );
    if (finalizeResp.statusCode != 200) {
      throw StateError('确认创建群聊失败 (HTTP ${finalizeResp.statusCode})');
    }
    final json = finalizeResp.decodeJsonObject();
    final receipt = (json['receipt'] as Map<String, Object?>?)?['_0']
            as Map<String, Object?>? ??
        json['receipt'] as Map<String, Object?>?;
    final outcome = receipt?['outcome'] as Map<String, Object?>?;
    final created = outcome?['created'] as Map<String, Object?>?;
    final roomIdRaw = _extractRawId(created?['roomID']);
    if (roomIdRaw == null) {
      throw StateError('创建群聊未返回有效群组 ID');
    }
    return RoomId(roomIdRaw);
  }

  /// Previews a 43-char group invite secret token via `POST /api/group-invites/preview`.
  Future<GroupInvitePreviewInfo> previewInvite(String token) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/group-invites/preview',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{'token': token.trim()},
    );
    if (resp.statusCode == 404) {
      throw StateError('邀请链接不存在或已失效');
    }
    if (resp.statusCode != 200) {
      throw StateError('解析群邀请失败 (HTTP ${resp.statusCode})');
    }
    final json = resp.decodeJsonObject();
    return GroupInvitePreviewInfo(
      inviteId: json['invite_id'] as String? ?? '',
      roomId: RoomId(json['room_id'] as String),
      roomTitle: json['room_title'] as String? ?? '群聊',
      expiresAtMs: (json['expires_at_ms'] as num?)?.toInt() ?? 0,
      isAlreadyMember: json['is_already_member'] as bool? ?? false,
      requestState: json['request_state'] as String?,
      requestId: json['request_id'] as String?,
    );
  }

  /// Lists active invite links for [roomId] via `GET /api/group-invites?room_id=...`.
  Future<List<GroupInviteLinkInfo>> listActiveInvites(RoomId roomId) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/group-invites',
      queryParameters: <String, String>{
        'room_id': roomId.rawValue.toUpperCase(),
      },
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      return const <GroupInviteLinkInfo>[];
    }
    final json = resp.decodeJsonObject();
    final items = json['items'] as List<Object?>? ?? const <Object?>[];
    return [
      for (final raw in items)
        if (raw is Map<String, Object?>)
          GroupInviteLinkInfo(
            inviteId: raw['invite_id'] as String? ?? '',
            roomId: RoomId(raw['room_id'] as String? ?? roomId.rawValue),
            roomTitle: raw['room_title'] as String? ?? '群聊',
            token: raw['token'] as String? ?? '',
            state: raw['state'] as String? ?? '',
            expiresAtMs: (raw['expires_at_ms'] as num?)?.toInt() ?? 0,
            maximumApprovedUses:
                (raw['maximum_approved_uses'] as num?)?.toInt() ?? 0,
            approvedUseCount: (raw['approved_use_count'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  /// Submits a membership mutation (`add` / `remove`, including self-leave)
  /// via `/api/rooms/{room}/membership/admissions` -> `submit`, auto-retrying
  /// once on `membershipChanged(currentRevision)`.
  Future<void> _submitMembershipAction({
    required RoomId roomId,
    required UserId targetUserId,
    required String action,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final actorUpper = creds.userId.rawValue.toUpperCase();
    final targetUpper = targetUserId.rawValue.toUpperCase();
    var expectedRev = 1;

    for (var attempt = 0; attempt < 2; attempt++) {
      final opId = UuidBytesCodec.generateV4().toUpperCase();
      final deadlineMs =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(seconds: 60).inMilliseconds;
      final intentJson = <String, Object?>{
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'actorUserID': <String, Object?>{'rawValue': actorUpper},
        'operationID': <String, Object?>{'rawValue': opId},
        'targetUserID': <String, Object?>{'rawValue': targetUpper},
        'action': action,
        'expectedMembershipRevision': expectedRev,
        'confirmedUntilMilliseconds': deadlineMs,
      };
      final admResp = await _http.sendJson(
        method: 'POST',
        path: '/api/rooms/$roomUpper/membership/admissions',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: intentJson,
      );
      if (admResp.statusCode != 200) {
        throw StateError('群成员变更校验失败 (HTTP ${admResp.statusCode})');
      }
      final admJson = admResp.decodeJsonObject();
      final admitted = (admJson['admitted'] as Map<String, Object?>?)?['_0'];
      if (admitted != null) {
        final subResp = await _http.sendJson(
          method: 'POST',
          path: '/api/rooms/$roomUpper/membership/submit',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'intent': intentJson,
            'admission': admitted,
          },
        );
        if (subResp.statusCode != 200) {
          throw StateError('提交群成员变更失败 (HTTP ${subResp.statusCode})');
        }
        return;
      }
      final currentRev = _extractRevisionConflict(admJson);
      if (currentRev != null && attempt == 0) {
        expectedRev = currentRev;
        continue;
      }
      throw StateError('群成员变更被拒绝：$admJson');
    }
  }

  /// Adds [targetUserId] to [roomId].
  Future<void> addMember({
    required RoomId roomId,
    required UserId targetUserId,
  }) => _submitMembershipAction(
    roomId: roomId,
    targetUserId: targetUserId,
    action: 'add',
  );

  /// Removes [targetUserId] from [roomId].
  Future<void> removeMember({
    required RoomId roomId,
    required UserId targetUserId,
  }) => _submitMembershipAction(
    roomId: roomId,
    targetUserId: targetUserId,
    action: 'remove',
  );

  /// Leaves [roomId] as the currently signed-in user.
  Future<void> leaveGroup(RoomId roomId) async {
    final creds = await _validCredentials();
    await _submitMembershipAction(
      roomId: roomId,
      targetUserId: creds.userId,
      action: 'remove',
    );
  }

  /// Mutes or kicks a group member via `/api/rooms/{room}/member-administration/*`.
  Future<void> _submitMemberAdministration({
    required RoomId roomId,
    required UserId targetUserId,
    required Map<String, Object?> actionJson,
    String reasonCode = 'moderator_action',
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final actorUpper = creds.userId.rawValue.toUpperCase();
    final targetUpper = targetUserId.rawValue.toUpperCase();
    var expectedRev = 1;

    for (var attempt = 0; attempt < 2; attempt++) {
      final opId = UuidBytesCodec.generateV4().toUpperCase();
      final deadlineMs =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(seconds: 60).inMilliseconds;
      final intentJson = <String, Object?>{
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'actorUserID': <String, Object?>{'rawValue': actorUpper},
        'operationID': <String, Object?>{'rawValue': opId},
        'targetUserID': <String, Object?>{'rawValue': targetUpper},
        'action': actionJson,
        'reasonCode': <String, Object?>{'rawValue': reasonCode},
        'expectedMembershipRevision': expectedRev,
        'confirmedUntilMilliseconds': deadlineMs,
      };
      final admResp = await _http.sendJson(
        method: 'POST',
        path: '/api/rooms/$roomUpper/member-administration/admissions',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: intentJson,
      );
      if (admResp.statusCode != 200) {
        throw StateError('群管理操作校验失败 (HTTP ${admResp.statusCode})');
      }
      final admJson = admResp.decodeJsonObject();
      final admitted = (admJson['admitted'] as Map<String, Object?>?)?['_0'];
      if (admitted != null) {
        final subResp = await _http.sendJson(
          method: 'POST',
          path: '/api/rooms/$roomUpper/member-administration/submit',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'intent': intentJson,
            'admission': admitted,
          },
        );
        if (subResp.statusCode != 200) {
          throw StateError('提交群管理操作失败 (HTTP ${subResp.statusCode})');
        }
        return;
      }
      final currentRev = _extractRevisionConflict(admJson);
      if (currentRev != null && attempt == 0) {
        expectedRev = currentRev;
        continue;
      }
      throw StateError('群管理操作被拒绝：$admJson');
    }
  }

  /// Mutes [targetUserId] in [roomId] for [duration].
  Future<void> muteMember({
    required RoomId roomId,
    required UserId targetUserId,
    Duration duration = const Duration(hours: 1),
  }) => _submitMemberAdministration(
    roomId: roomId,
    targetUserId: targetUserId,
    actionJson: <String, Object?>{
      'mute': <String, Object?>{
        'untilMilliseconds':
            DateTime.now().millisecondsSinceEpoch + duration.inMilliseconds,
      },
    },
  );

  /// Removes [targetUserId] from [roomId] as a moderator.
  Future<void> removeMemberByModerator({
    required RoomId roomId,
    required UserId targetUserId,
  }) => _submitMemberAdministration(
    roomId: roomId,
    targetUserId: targetUserId,
    actionJson: const <String, Object?>{'remove': <String, Object?>{}},
  );

  /// Submits a `GroupCapabilityCommand` (`announcement`, `memberRole`,
  /// `transferOwnership`, `dissolve`) via `/api/rooms/{room}/group-capability-operations/*`.
  Future<void> _submitGroupCapability({
    required RoomId roomId,
    required String operationCase,
    required Map<String, Object?> Function(int expectedRevision) buildAction,
    int initialRevision = 1,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final actorUpper = creds.userId.rawValue.toUpperCase();
    var expectedRev = initialRevision;

    for (var attempt = 0; attempt < 2; attempt++) {
      final opId = UuidBytesCodec.generateV4().toUpperCase();
      final deadlineMs =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(seconds: 60).inMilliseconds;
      final intentJson = <String, Object?>{
        'identity': <String, Object?>{
          'accountID': <String, Object?>{'rawValue': actorUpper},
          'scope': <String, Object?>{
            'room': <String, Object?>{
              '_0': <String, Object?>{'rawValue': roomUpper},
            },
          },
          'operation': <String, Object?>{
            operationCase: <String, Object?>{
              '_0': <String, Object?>{'rawValue': opId},
            },
          },
        },
        'action': buildAction(expectedRev),
        'confirmedUntilMilliseconds': deadlineMs,
      };
      final admResp = await _http.sendJson(
        method: 'POST',
        path: '/api/rooms/$roomUpper/group-capability-operations/admissions',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: intentJson,
      );
      if (admResp.statusCode != 200) {
        throw StateError('群能力变更校验失败 (HTTP ${admResp.statusCode})');
      }
      final admJson = admResp.decodeJsonObject();
      final admitted = (admJson['admitted'] as Map<String, Object?>?)?['_0'];
      if (admitted != null) {
        final subResp = await _http.sendJson(
          method: 'POST',
          path: '/api/rooms/$roomUpper/group-capability-operations/submit',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'intent': intentJson,
            'admission': admitted,
          },
        );
        if (subResp.statusCode != 200) {
          throw StateError('提交群能力变更失败 (HTTP ${subResp.statusCode})');
        }
        return;
      }
      final currentRev = _extractRevisionConflict(admJson);
      if (currentRev != null && attempt == 0) {
        expectedRev = currentRev;
        continue;
      }
      throw StateError('群能力变更被拒绝：$admJson');
    }
  }

  /// Sets or clears (`body: ''`) the group announcement in [roomId].
  Future<void> setGroupAnnouncement({
    required RoomId roomId,
    required String body,
  }) => _submitGroupCapability(
    roomId: roomId,
    operationCase: 'groupAnnouncement',
    initialRevision: 0,
    buildAction: (rev) => <String, Object?>{
      'announcement': <String, Object?>{
        'body': body.trim(),
        'expectedRevision': rev,
      },
    },
  );

  /// Changes [targetUserId]'s role (`'admin'` or `'member'`) in [roomId].
  Future<void> changeMemberRole({
    required RoomId roomId,
    required UserId targetUserId,
    required String role,
  }) => _submitGroupCapability(
    roomId: roomId,
    operationCase: 'groupRole',
    buildAction: (rev) => <String, Object?>{
      'memberRole': <String, Object?>{
        'targetUserID': <String, Object?>{
          'rawValue': targetUserId.rawValue.toUpperCase(),
        },
        'role': role,
        'expectedMembershipRevision': rev,
      },
    },
  );

  /// Transfers group ownership of [roomId] to [targetUserId].
  Future<void> transferOwnership({
    required RoomId roomId,
    required UserId targetUserId,
  }) => _submitGroupCapability(
    roomId: roomId,
    operationCase: 'groupOwnership',
    buildAction: (rev) => <String, Object?>{
      'transferOwnership': <String, Object?>{
        'targetUserID': <String, Object?>{
          'rawValue': targetUserId.rawValue.toUpperCase(),
        },
        'expectedMembershipRevision': rev,
      },
    },
  );

  /// Permanently dissolves [roomId] (owner only).
  Future<void> dissolveGroup(RoomId roomId) => _submitGroupCapability(
    roomId: roomId,
    operationCase: 'groupDissolution',
    buildAction: (rev) => <String, Object?>{
      'dissolve': <String, Object?>{'expectedMembershipRevision': rev},
    },
  );

  /// Updates fine-grained permissions for [role] (`'admin'` or `'member'`) in [roomId].
  Future<void> setRolePermissions({
    required RoomId roomId,
    required String role,
    required List<String> permissions,
  }) => _submitGroupCapability(
    roomId: roomId,
    operationCase: 'groupPermission',
    buildAction: (rev) => <String, Object?>{
      'rolePermissions': <String, Object?>{
        'role': role,
        'permissions': permissions,
        'expectedRevision': rev,
      },
    },
  );

  /// Removes another member's message as a group moderator via
  /// `GET /api/rooms/{room}/messages/{msg}/moderation-baseline` ->
  /// `POST /api/rooms/{room}/message-moderation-operations/admissions` -> `submit`.
  Future<void> removeMessageByModerator({
    required RoomId roomId,
    required MessageId messageId,
    String reasonCode = 'moderator_action',
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final msgUpper = messageId.rawValue.toUpperCase();
    final actorUpper = creds.userId.rawValue.toUpperCase();

    var expectedMsgRev = 1;
    var expectedMemberRev = 1;
    final baseResp = await _http.sendJson(
      method: 'GET',
      path: '/api/rooms/$roomUpper/messages/$msgUpper/moderation-baseline',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (baseResp.statusCode == 200) {
      final snap = baseResp.decodeJsonObject();
      expectedMsgRev = (snap['messageRevision'] as num?)?.toInt() ?? 1;
      expectedMemberRev = (snap['membershipRevision'] as num?)?.toInt() ?? 1;
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      final opId = UuidBytesCodec.generateV4().toUpperCase();
      final deadlineMs =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(seconds: 60).inMilliseconds;
      final intentJson = <String, Object?>{
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'actorUserID': <String, Object?>{'rawValue': actorUpper},
        'operationID': <String, Object?>{'rawValue': opId},
        'messageID': <String, Object?>{'rawValue': msgUpper},
        'reasonCode': <String, Object?>{'rawValue': reasonCode},
        'expectedMessageRevision': expectedMsgRev,
        'expectedMembershipRevision': expectedMemberRev,
        'confirmedUntilMilliseconds': deadlineMs,
      };
      final admResp = await _http.sendJson(
        method: 'POST',
        path: '/api/rooms/$roomUpper/message-moderation-operations/admissions',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: intentJson,
      );
      if (admResp.statusCode != 200) {
        throw StateError('移除消息校验失败 (HTTP ${admResp.statusCode})');
      }
      final admJson = admResp.decodeJsonObject();
      final admitted = (admJson['admitted'] as Map<String, Object?>?)?['_0'];
      if (admitted != null) {
        final subResp = await _http.sendJson(
          method: 'POST',
          path: '/api/rooms/$roomUpper/message-moderation-operations/submit',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'intent': intentJson,
            'admission': admitted,
          },
        );
        if (subResp.statusCode != 200) {
          throw StateError('提交移除消息失败 (HTTP ${subResp.statusCode})');
        }
        return;
      }
      final currentRev = _extractRevisionConflict(admJson);
      if (currentRev != null && attempt == 0) {
        expectedMemberRev = currentRev;
        continue;
      }
      throw StateError('移除消息被拒绝：$admJson');
    }
  }

  /// Updates or removes the group avatar via `GET/POST /api/rooms/{room}/avatar`.
  Future<void> setGroupAvatar({
    required RoomId roomId,
    MediaId? mediaId,
    bool remove = false,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    var expectedRev = 0;
    final getResp = await _http.sendJson(
      method: 'GET',
      path: '/api/rooms/$roomUpper/avatar',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (getResp.statusCode == 200) {
      final snap = getResp.decodeJsonObject();
      expectedRev =
          (snap['revision'] as num?)?.toInt() ??
          ((snap['state'] as Map<String, Object?>?)?['revision'] as num?)
              ?.toInt() ??
          0;
    }
    final mutation = remove
        ? const <String, Object?>{'remove': <String, Object?>{}}
        : <String, Object?>{
            'set': <String, Object?>{
              '_0': <String, Object?>{'rawValue': mediaId!.rawValue.toUpperCase()},
            },
          };
    final postResp = await _http.sendJson(
      method: 'POST',
      path: '/api/rooms/$roomUpper/avatar',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'operationID': <String, Object?>{
          'rawValue': UuidBytesCodec.generateV4().toUpperCase(),
        },
        'roomID': <String, Object?>{'rawValue': roomUpper},
        'expectedRevision': expectedRev,
        'mutation': mutation,
      },
    );
    if (postResp.statusCode != 200) {
      throw StateError('更新群头像失败 (HTTP ${postResp.statusCode})');
    }
  }

  /// Creates a new group invite link via `/api/rooms/{room}/invitation-operations/*`.
  Future<void> createInvite({
    required RoomId roomId,
    int lifetimeSeconds = 604800,
    int maxUses = 50,
  }) => _submitInvitationOperation(
    roomId: roomId,
    buildAction: (rev) => <String, Object?>{
      'create': <String, Object?>{
        'lifetimeSeconds': lifetimeSeconds.clamp(300, 2592000),
        'maximumApprovedUses': maxUses.clamp(1, 1000),
        'expectedMembershipRevision': rev,
      },
    },
  );

  /// Revokes an existing group invite link via `/api/rooms/{room}/invitation-operations/*`.
  Future<void> revokeInvite({
    required RoomId roomId,
    required String inviteId,
  }) => _submitInvitationOperation(
    roomId: roomId,
    buildAction: (rev) => <String, Object?>{
      'revoke': <String, Object?>{
        'inviteID': <String, Object?>{'rawValue': inviteId.toUpperCase()},
        'expectedMembershipRevision': rev,
      },
    },
  );

  /// Lists pending group join requests for [roomId] via
  /// `GET /api/group-join-requests?room_id=...`.
  Future<List<GroupJoinRequestInfo>> listJoinRequests(RoomId roomId) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/group-join-requests',
      queryParameters: <String, String>{
        'room_id': roomId.rawValue.toUpperCase(),
        'page_size': '50',
      },
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      return const <GroupJoinRequestInfo>[];
    }
    final json = resp.decodeJsonObject();
    final items = json['items'] as List<Object?>? ?? const <Object?>[];
    return [
      for (final raw in items)
        if (raw is Map<String, Object?>)
          GroupJoinRequestInfo(
            requestId: raw['request_id'] as String? ?? '',
            inviteId: raw['invite_id'] as String? ?? '',
            roomId: RoomId(raw['room_id'] as String? ?? roomId.rawValue),
            applicantUserId: UserId(raw['applicant_user_id'] as String? ?? ''),
            note: raw['note'] as String?,
            state: raw['state'] as String? ?? 'pending',
            createdAtMs: (raw['created_at_ms'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  /// Submits a join request using a previewed invite token.
  Future<void> submitJoinRequest({
    required RoomId roomId,
    required String inviteId,
    required String token,
    String? note,
  }) {
    final digestBytes = sha256.convert(utf8.encode(token.trim())).bytes;
    final trimmedNote = note?.trim();
    return _submitInvitationOperation(
      roomId: roomId,
      operationCase: 'groupJoinRequest',
      buildAction: (_) => <String, Object?>{
        'submit': <String, Object?>{
          'inviteID': <String, Object?>{'rawValue': inviteId.toUpperCase()},
          'tokenDigest': base64Encode(digestBytes),
          if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
        },
      },
    );
  }

  /// Approves or rejects a pending group join request.
  Future<void> decideJoinRequest({
    required RoomId roomId,
    required String requestId,
    required bool approve,
  }) => _submitInvitationOperation(
    roomId: roomId,
    operationCase: 'groupJoinDecision',
    buildAction: (rev) => <String, Object?>{
      'decide': <String, Object?>{
        'requestID': <String, Object?>{'rawValue': requestId.toUpperCase()},
        'decision': approve ? 'approve' : 'reject',
        'expectedMembershipRevision': rev,
      },
    },
  );

  /// Pins or unpins [messageId] in [roomId] via pin-baseline +
  /// `/api/rooms/{room}/group-capability-operations/*`.
  Future<void> pinMessage({
    required RoomId roomId,
    required MessageId messageId,
    required bool isPinned,
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final msgUpper = messageId.rawValue.toUpperCase();
    final actorUpper = creds.userId.rawValue.toUpperCase();

    var expectedSeq = 1;
    final baseResp = await _http.sendJson(
      method: 'GET',
      path: '/api/rooms/$roomUpper/messages/$msgUpper/pin-baseline',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (baseResp.statusCode == 200) {
      final snap = baseResp.decodeJsonObject();
      expectedSeq =
          (snap['roomSequence'] as num?)?.toInt() ??
          (snap['expectedRoomSequence'] as num?)?.toInt() ??
          1;
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      final opId = UuidBytesCodec.generateV4().toUpperCase();
      final deadlineMs =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(seconds: 60).inMilliseconds;
      final intentJson = <String, Object?>{
        'identity': <String, Object?>{
          'accountID': <String, Object?>{'rawValue': actorUpper},
          'scope': <String, Object?>{
            'message': <String, Object?>{
              '_0': <String, Object?>{'rawValue': roomUpper},
              '_1': <String, Object?>{'rawValue': msgUpper},
            },
          },
          'operation': <String, Object?>{
            'pinnedMessage': <String, Object?>{
              '_0': <String, Object?>{'rawValue': opId},
            },
          },
        },
        'action': <String, Object?>{
          'pin': <String, Object?>{
            'messageID': <String, Object?>{'rawValue': msgUpper},
            'isPinned': isPinned,
            'expectedRoomSequence': expectedSeq,
          },
        },
        'confirmedUntilMilliseconds': deadlineMs,
      };
      final admResp = await _http.sendJson(
        method: 'POST',
        path: '/api/rooms/$roomUpper/group-capability-operations/admissions',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: intentJson,
      );
      if (admResp.statusCode != 200) {
        throw StateError('置顶消息校验失败 (HTTP ${admResp.statusCode})');
      }
      final admJson = admResp.decodeJsonObject();
      final admitted = (admJson['admitted'] as Map<String, Object?>?)?['_0'];
      if (admitted != null) {
        final subResp = await _http.sendJson(
          method: 'POST',
          path: '/api/rooms/$roomUpper/group-capability-operations/submit',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'intent': intentJson,
            'admission': admitted,
          },
        );
        if (subResp.statusCode != 200) {
          throw StateError('提交置顶消息失败 (HTTP ${subResp.statusCode})');
        }
        return;
      }
      final currentRev = _extractRevisionConflict(admJson);
      if (currentRev != null && attempt == 0) {
        expectedSeq = currentRev;
        continue;
      }
      throw StateError('置顶消息被拒绝：$admJson');
    }
  }

  Future<void> _submitInvitationOperation({
    required RoomId roomId,
    required Map<String, Object?> Function(int expectedRev) buildAction,
    String operationCase = 'groupInvite',
  }) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final actorUpper = creds.userId.rawValue.toUpperCase();
    var expectedRev = 1;

    for (var attempt = 0; attempt < 2; attempt++) {
      final opId = UuidBytesCodec.generateV4().toUpperCase();
      final deadlineMs =
          DateTime.now().millisecondsSinceEpoch +
          const Duration(seconds: 60).inMilliseconds;
      final intentJson = <String, Object?>{
        'identity': <String, Object?>{
          'accountID': <String, Object?>{'rawValue': actorUpper},
          'scope': <String, Object?>{
            'room': <String, Object?>{
              '_0': <String, Object?>{'rawValue': roomUpper},
            },
          },
          'operation': <String, Object?>{
            operationCase: <String, Object?>{
              '_0': <String, Object?>{'rawValue': opId},
            },
          },
        },
        'action': buildAction(expectedRev),
        'confirmedUntilMilliseconds': deadlineMs,
      };
      final admResp = await _http.sendJson(
        method: 'POST',
        path: '/api/rooms/$roomUpper/invitation-operations/admissions',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: intentJson,
      );
      if (admResp.statusCode != 200) {
        throw StateError('群邀请操作校验失败 (HTTP ${admResp.statusCode})');
      }
      final admJson = admResp.decodeJsonObject();
      final admitted = (admJson['admitted'] as Map<String, Object?>?)?['_0'];
      if (admitted != null) {
        final subResp = await _http.sendJson(
          method: 'POST',
          path: '/api/rooms/$roomUpper/invitation-operations/submit',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'intent': intentJson,
            'admission': admitted,
          },
        );
        if (subResp.statusCode != 200) {
          throw StateError('提交群邀请操作失败 (HTTP ${subResp.statusCode})');
        }
        return;
      }
      final currentRev = _extractRevisionConflict(admJson);
      if (currentRev != null && attempt == 0) {
        expectedRev = currentRev;
        continue;
      }
      throw StateError('群邀请操作被拒绝：$admJson');
    }
  }

  static int? _extractRevisionConflict(Map<String, Object?> json) {
    final unavail =
        (json['currentUnavailable'] as Map<String, Object?>?)?['_0']
            as Map<String, Object?>?;
    if (unavail == null) return null;
    final direct =
        (unavail['membershipChanged'] as Map<String, Object?>?)?['currentRevision']
            as num?;
    if (direct != null) return direct.toInt();
    final nested =
        ((unavail['current'] as Map<String, Object?>?)?['_0']
                as Map<String, Object?>?)?['revisionChanged']
            as Map<String, Object?>?;
    return (nested?['currentRevision'] as num?)?.toInt();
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
