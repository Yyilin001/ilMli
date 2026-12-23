import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';
import 'profile_models.dart';

/// Resolved user display identity + optional authorized avatar download target.
final class ResolvedUserPresentation {
  const ResolvedUserPresentation({
    required this.userId,
    required this.displayName,
    this.handle,
    this.remarkName,
    this.groupNickname,
    this.avatarMediaId,
    this.avatarDownloadUrl,
    this.avatarHeaders = const <String, String>{},
  });

  final UserId userId;
  final String displayName;
  final String? handle;
  final String? remarkName;
  final String? groupNickname;
  final String? avatarMediaId;
  final String? avatarDownloadUrl;
  final Map<String, String> avatarHeaders;

  String get preferredName {
    if (remarkName != null && remarkName!.trim().isNotEmpty) {
      return remarkName!.trim();
    }
    if (groupNickname != null && groupNickname!.trim().isNotEmpty) {
      return groupNickname!.trim();
    }
    return displayName;
  }
}

/// Client for `POST /api/profile-presentations/batch` to resolve real display
/// names, contact remarks, group nicknames, and authorized avatar download plans.
final class ImProfilePresentationClient {
  ImProfilePresentationClient({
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

  /// Resolves the signed-in user's own profile & avatar using `context: relationship`,
  /// matching iOS `ConversationDetailStore.ownAvatarKey`.
  Future<ResolvedUserPresentation?> fetchSelfProfile(UserId selfUserId) async {
    final results = await _fetchBatch([
      <String, Object?>{
        'userID': <String, Object?>{
          'rawValue': selfUserId.rawValue.toUpperCase(),
        },
        'context': <String, Object?>{'relationship': <String, Object?>{}},
      },
    ]);
    return results.firstOrNull;
  }

  /// Resolves direct-conversation peer user profiles in chunks of 8
  /// (matching server `maximumAuthorityContexts = 8`).
  /// Never pass the signed-in actor's own userID here (server rejects self under directConversation).
  Future<List<ResolvedUserPresentation>> fetchDirectProfiles(
    List<UserId> userIds,
  ) async {
    if (userIds.isEmpty) return const <ResolvedUserPresentation>[];
    final creds = await _validCredentials();
    final selfUpper = creds.userId.rawValue.toUpperCase();
    final unique = <String, UserId>{
      for (final u in userIds)
        if (u.rawValue.toUpperCase() != selfUpper)
          u.rawValue.toUpperCase(): u,
    }.values.toList();
    if (unique.isEmpty) return const <ResolvedUserPresentation>[];
    final out = <ResolvedUserPresentation>[];
    for (var offset = 0; offset < unique.length; offset += 8) {
      final chunk = unique.sublist(
        offset,
        offset + 8 < unique.length ? offset + 8 : unique.length,
      );
      final batch = await _fetchBatch([
        for (final u in chunk)
          <String, Object?>{
            'userID': <String, Object?>{'rawValue': u.rawValue.toUpperCase()},
            'context': <String, Object?>{
              'directConversation': <String, Object?>{},
            },
          },
      ]);
      out.addAll(batch);
    }
    return out;
  }

  /// Resolves sender profiles within a specific group/direct room context.
  Future<List<ResolvedUserPresentation>> fetchRoomProfiles(
    RoomId roomId,
    List<UserId> userIds,
  ) async {
    if (userIds.isEmpty) return const <ResolvedUserPresentation>[];
    final roomUpper = roomId.rawValue.toUpperCase();
    final unique = <String, UserId>{
      for (final u in userIds) u.rawValue.toUpperCase(): u,
    }.values.take(64).toList();
    return _fetchBatch([
      for (final u in unique)
        <String, Object?>{
          'userID': <String, Object?>{'rawValue': u.rawValue.toUpperCase()},
          'context': <String, Object?>{
            'room': <String, Object?>{
              '_0': <String, Object?>{'rawValue': roomUpper},
            },
          },
        },
    ]);
  }

  Future<List<ResolvedUserPresentation>> _fetchBatch(
    List<Map<String, Object?>> keys,
  ) async {
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/profile-presentations/batch',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{'keys': keys},
    );
    if (resp.statusCode != 200) {
      return const <ResolvedUserPresentation>[];
    }
    final json = resp.decodeJsonObject();
    final rawResults = json['results'] as List<Object?>? ?? const <Object?>[];
    final out = <ResolvedUserPresentation>[];
    for (final entry in rawResults) {
      if (entry is! Map<String, Object?>) continue;
      final presentationEnvelope =
          entry['presentation'] as Map<String, Object?>?;
      final presentation =
          presentationEnvelope?['_0'] as Map<String, Object?>? ??
          presentationEnvelope;
      if (presentation == null) continue;
      final view = presentation['view'] as Map<String, Object?>?;
      if (view == null) continue;
      final userIdRaw = _extractRawId(view['userID']);
      if (userIdRaw == null) continue;
      final publicIdentity = view['publicIdentity'] as Map<String, Object?>?;
      final displayName =
          (publicIdentity?['displayName'] as String?)?.trim() ?? '';
      final handle = _extractRawId(publicIdentity?['handle']);
      final contactAlias = presentation['contactAlias'] as Map<String, Object?>?;
      final groupMember = presentation['groupMember'] as Map<String, Object?>?;
      // Swift Codable encodes `case presentation(AuthorizedProfilePresentation, avatar: ResourceAvatarAccess?)`
      // as `{"presentation": {"_0": {...}, "avatar": {"mediaID": ..., "plan": {...}}}}`.
      final avatar =
          presentationEnvelope?['avatar'] as Map<String, Object?>? ??
          presentation['avatar'] as Map<String, Object?>?;
      final avatarPlan = avatar?['plan'] as Map<String, Object?>?;

      final headers = <String, String>{};
      final rawHeaders = avatarPlan?['headers'];
      if (rawHeaders is List<Object?>) {
        for (final h in rawHeaders) {
          if (h is Map<String, Object?> &&
              h['name'] is String &&
              h['value'] is String) {
            headers[h['name']! as String] = h['value']! as String;
          }
        }
      }

      out.add(
        ResolvedUserPresentation(
          userId: UserId(userIdRaw),
          displayName: displayName.isNotEmpty
              ? displayName
              : (handle != null ? '@$handle' : userIdRaw.substring(0, 6)),
          handle: handle,
          remarkName: contactAlias?['remarkName'] as String?,
          groupNickname: groupMember?['groupNickname'] as String?,
          avatarMediaId: _extractRawId(avatar?['mediaID']),
          avatarDownloadUrl: avatarPlan?['url'] as String?,
          avatarHeaders: headers,
        ),
      );
    }
    return out;
  }

  /// Fetches authorized profile presentations for arbitrary [ProfileViewLookupKey]s,
  /// returning separated persistent [LocalProfileDisplay] facts, ephemeral
  /// [AvatarDownloadPlan]s, and any server-denied keys.
  Future<AuthorizedProfileBatchResult> fetchBatchAuthorized(
    List<ProfileViewLookupKey> keys,
  ) async {
    if (keys.isEmpty) {
      return const AuthorizedProfileBatchResult(
        displays: <LocalProfileDisplay>[],
        avatarPlans: <String, AvatarDownloadPlan>{},
        deniedKeys: <ProfileViewLookupKey>{},
      );
    }
    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'POST',
      path: '/api/profile-presentations/batch',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'keys': [for (final k in keys) k.toWireJson()],
      },
    );
    if (resp.statusCode != 200) {
      return const AuthorizedProfileBatchResult(
        displays: <LocalProfileDisplay>[],
        avatarPlans: <String, AvatarDownloadPlan>{},
        deniedKeys: <ProfileViewLookupKey>{},
      );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final json = resp.decodeJsonObject();
    final rawResults = json['results'] as List<Object?>? ?? const <Object?>[];
    final displays = <LocalProfileDisplay>[];
    final avatarPlans = <String, AvatarDownloadPlan>{};
    final deniedKeys = <ProfileViewLookupKey>{};

    for (var i = 0; i < rawResults.length; i++) {
      final entry = rawResults[i];
      final fallbackKey = i < keys.length ? keys[i] : null;
      if (entry is! Map<String, Object?>) continue;

      if (entry.containsKey('denied') || entry.containsKey('unavailable')) {
        if (fallbackKey != null) deniedKeys.add(fallbackKey);
        continue;
      }

      final presentationEnvelope =
          entry['presentation'] as Map<String, Object?>?;
      final presentation =
          presentationEnvelope?['_0'] as Map<String, Object?>? ??
          presentationEnvelope;
      if (presentation == null) {
        if (fallbackKey != null) deniedKeys.add(fallbackKey);
        continue;
      }

      final view = presentation['view'] as Map<String, Object?>?;
      if (view == null) continue;
      final viewState = '${view['state'] ?? 'active'}'.toLowerCase();
      if (viewState != 'active') {
        if (fallbackKey != null) deniedKeys.add(fallbackKey);
        continue;
      }

      final userIdRaw = _extractRawId(view['userID']);
      if (userIdRaw == null) continue;
      final lease = presentation['lease'] as Map<String, Object?>?;
      final resolvedKey =
          _parseLookupKey(lease?['key'], fallbackUserId: userIdRaw) ??
          fallbackKey ??
          ProfileViewLookupKey(
            userId: UserId(userIdRaw),
            context: const ProfileViewContext.relationship(),
          );

      final publicIdentity = view['publicIdentity'] as Map<String, Object?>?;
      final displayName =
          (publicIdentity?['displayName'] as String?)?.trim() ?? '';
      final handle = _extractRawId(publicIdentity?['handle']);
      final contactAlias = presentation['contactAlias'] as Map<String, Object?>?;
      final groupMember = presentation['groupMember'] as Map<String, Object?>?;
      final avatar =
          presentationEnvelope?['avatar'] as Map<String, Object?>? ??
          presentation['avatar'] as Map<String, Object?>?;
      final avatarPlan = avatar?['plan'] as Map<String, Object?>?;
      final avatarMediaId = _extractRawId(avatar?['mediaID']) ??
          _extractRawId((view['avatar'] as Map<String, Object?>?)?['mediaID']);

      final observedAtMs = _extractInt(lease?['observedAtUnixMilliseconds']) ?? nowMs;

      displays.add(
        LocalProfileDisplay(
          key: resolvedKey,
          displayName: displayName.isNotEmpty
              ? displayName
              : (handle != null ? '@$handle' : userIdRaw.substring(0, 6)),
          handle: handle,
          avatarMediaId: avatarMediaId,
          profileRevision: _extractInt(view['revision']) ?? 0,
          visibilityRevision: _extractInt(view['visibilityRevision']) ?? 0,
          contextRevision: _extractInt(lease?['contextRevision']) ?? 0,
          remarkName: contactAlias?['remarkName'] as String?,
          remarkRevision: _extractInt(contactAlias?['revision']) ?? 0,
          groupNickname: groupMember?['groupNickname'] as String?,
          groupNicknameRevision: _extractInt(groupMember?['revision']) ?? 0,
          observedAtMs: observedAtMs,
        ),
      );

      final downloadUrl = avatarPlan?['url'] as String?;
      if (avatarMediaId != null &&
          downloadUrl != null &&
          downloadUrl.isNotEmpty) {
        final headers = <String, String>{};
        final rawHeaders = avatarPlan?['headers'];
        if (rawHeaders is List<Object?>) {
          for (final h in rawHeaders) {
            if (h is Map<String, Object?> &&
                h['name'] is String &&
                h['value'] is String) {
              headers[h['name']! as String] = h['value']! as String;
            }
          }
        }
        avatarPlans[resolvedKey.normalizedUserId] = AvatarDownloadPlan(
          avatarMediaId: avatarMediaId,
          downloadUrl: downloadUrl,
          headers: headers,
          observedAtMs: observedAtMs,
        );
      }
    }

    return AuthorizedProfileBatchResult(
      displays: displays,
      avatarPlans: avatarPlans,
      deniedKeys: deniedKeys,
    );
  }

  static ProfileViewLookupKey? _parseLookupKey(
    Object? raw, {
    required String fallbackUserId,
  }) {
    if (raw is! Map<String, Object?>) return null;
    final uid = _extractRawId(raw['userID']) ?? fallbackUserId;
    final ctx = raw['context'] as Map<String, Object?>?;
    if (ctx == null) return null;
    if (ctx.containsKey('relationship')) {
      return ProfileViewLookupKey(
        userId: UserId(uid),
        context: const ProfileViewContext.relationship(),
      );
    }
    if (ctx.containsKey('directConversation')) {
      return ProfileViewLookupKey(
        userId: UserId(uid),
        context: const ProfileViewContext.directConversation(),
      );
    }
    if (ctx['room'] is Map<String, Object?>) {
      final roomRaw = _extractRawId(
        (ctx['room']! as Map<String, Object?>)['_0'],
      );
      if (roomRaw != null) {
        return ProfileViewLookupKey(
          userId: UserId(uid),
          context: ProfileViewContext.room(RoomId(roomRaw)),
        );
      }
    }
    if (ctx['groupJoinReview'] is Map<String, Object?>) {
      final roomRaw = _extractRawId(
        (ctx['groupJoinReview']! as Map<String, Object?>)['_0'],
      );
      if (roomRaw != null) {
        return ProfileViewLookupKey(
          userId: UserId(uid),
          context: ProfileViewContext.groupJoinReview(RoomId(roomRaw)),
        );
      }
    }
    return null;
  }

  static int? _extractInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    if (value is Map<String, Object?>) {
      return _extractInt(value['rawValue']);
    }
    return null;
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
