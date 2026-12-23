import 'dart:async';

import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';
import 'profile_models.dart';
import 'sqlite_local_store.dart';

/// Persisted group avatar display fact (NO temporary download URL/headers),
/// aligned with iOS `GroupAvatarPresentationRepository` + `GRDBLocalAvatars`.
final class LocalGroupAvatarDisplay {
  const LocalGroupAvatarDisplay({
    required this.roomId,
    this.avatarMediaId,
    this.revision = 0,
    required this.observedAtMs,
  });

  final RoomId roomId;
  final String? avatarMediaId;
  final int revision;
  final int observedAtMs;

  String get normalizedRoomId => roomId.rawValue.toUpperCase();

  bool supersedes(LocalGroupAvatarDisplay previous) =>
      revision > previous.revision ||
      (revision == previous.revision && observedAtMs >= previous.observedAtMs);
}

final class AuthorizedGroupAvatarResult {
  const AuthorizedGroupAvatarResult({
    required this.display,
    this.avatarPlan,
  });

  final LocalGroupAvatarDisplay display;
  final AvatarDownloadPlan? avatarPlan;
}

/// Client for `GET /api/rooms/{roomID}/avatar`, aligned with iOS
/// `HTTPGroupAvatarPresentationClient`.
final class ImGroupAvatarClient {
  ImGroupAvatarClient({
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

  Future<AuthorizedGroupAvatarResult?> fetchGroupAvatar(RoomId roomId) async {
    final creds = await _validCredentials();
    final roomUpper = roomId.rawValue.toUpperCase();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/rooms/$roomUpper/avatar',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      return null;
    }
    final json = resp.decodeJsonObject();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final state = json['state'] as Map<String, Object?>?;
    final stateAvatar = state?['avatar'] as Map<String, Object?>?;
    final avatar = json['avatar'] as Map<String, Object?>?;
    final plan = avatar?['plan'] as Map<String, Object?>?;

    final mediaId = _extractRawId(avatar?['mediaID']) ??
        _extractRawId(stateAvatar?['mediaID']);
    final revision = _extractInt(state?['revision']) ?? 0;

    AvatarDownloadPlan? downloadPlan;
    final url = plan?['url'] as String?;
    if (mediaId != null && url != null && url.isNotEmpty) {
      final headers = <String, String>{};
      final rawHeaders = plan?['headers'];
      if (rawHeaders is List<Object?>) {
        for (final h in rawHeaders) {
          if (h is Map<String, Object?> &&
              h['name'] is String &&
              h['value'] is String) {
            headers[h['name']! as String] = h['value']! as String;
          }
        }
      }
      downloadPlan = AvatarDownloadPlan(
        avatarMediaId: mediaId,
        downloadUrl: url,
        headers: headers,
        observedAtMs: nowMs,
      );
    }

    return AuthorizedGroupAvatarResult(
      display: LocalGroupAvatarDisplay(
        roomId: roomId,
        avatarMediaId: mediaId,
        revision: revision,
        observedAtMs: nowMs,
      ),
      avatarPlan: downloadPlan,
    );
  }

  static String? _extractRawId(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    if (value is Map<String, Object?>) {
      final raw = value['rawValue'];
      if (raw is String && raw.isNotEmpty) return raw;
    }
    return null;
  }

  static int? _extractInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is Map<String, Object?>) return _extractInt(value['rawValue']);
    return null;
  }
}

/// Account-wide group avatar authority & cache aligned with iOS
/// `GroupAvatarService` + `GroupAvatarPresentationRepository`.
final class ImGroupAvatarService {
  ImGroupAvatarService({
    required SqliteImLocalStore store,
    ImGroupAvatarClient? client,
    this.leaseDuration = const Duration(minutes: 5),
  }) : _store = store,
       _client = client {
    _snapshot = _store.loadGroupAvatarSnapshot();
  }

  final SqliteImLocalStore _store;
  final ImGroupAvatarClient? _client;
  final Duration leaseDuration;

  late Map<String, LocalGroupAvatarDisplay> _snapshot;
  final Map<String, AvatarDownloadPlan> _plans = <String, AvatarDownloadPlan>{};
  final Map<String, int> _leaseObservedAtMs = <String, int>{};
  final Set<String> _inFlight = <String>{};
  final StreamController<Map<String, LocalGroupAvatarDisplay>> _updatesController =
      StreamController<Map<String, LocalGroupAvatarDisplay>>.broadcast();
  bool _closed = false;

  Map<String, LocalGroupAvatarDisplay> get snapshot => _snapshot;

  Stream<Map<String, LocalGroupAvatarDisplay>> get updates =>
      _updatesController.stream;

  String? avatarMediaIdFor(RoomId roomId) =>
      _snapshot[roomId.rawValue.toUpperCase()]?.avatarMediaId;

  AvatarDownloadPlan? avatarPlanFor(RoomId roomId) =>
      _plans[roomId.rawValue.toUpperCase()];

  Future<void> ensureLoaded(
    Iterable<RoomId> roomIds, {
    bool forceRefresh = false,
  }) async {
    final client = _client;
    if (_closed || client == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final ttlMs = leaseDuration.inMilliseconds;

    final pending = <RoomId>[];
    for (final roomId in roomIds) {
      final upper = roomId.rawValue.toUpperCase();
      if (_inFlight.contains(upper)) continue;
      if (!forceRefresh) {
        final observedAt = _leaseObservedAtMs[upper];
        if (observedAt != null && (nowMs - observedAt) < ttlMs) continue;
      }
      _inFlight.add(upper);
      pending.add(roomId);
    }
    if (pending.isEmpty) return;

    var changed = false;
    try {
      for (final roomId in pending) {
        if (_closed) break;
        final upper = roomId.rawValue.toUpperCase();
        final result = await client.fetchGroupAvatar(roomId);
        _leaseObservedAtMs[upper] = DateTime.now().millisecondsSinceEpoch;
        if (result == null || _closed) continue;
        if (result.display.avatarMediaId == null) {
          _plans.remove(upper);
        } else if (result.avatarPlan != null) {
          _plans[upper] = result.avatarPlan!;
        }
        final persisted = _store.upsertGroupAvatarDisplay(result.display);
        if (persisted || forceRefresh) {
          changed = true;
        }
      }
      if (changed && !_closed) {
        _reloadAndEmit();
      }
    } finally {
      for (final r in pending) {
        _inFlight.remove(r.rawValue.toUpperCase());
      }
    }
  }

  /// Write-through local update immediately after uploading a new group avatar.
  void applyGroupAvatar(RoomId roomId, String? mediaId) {
    if (_closed) return;
    final upper = roomId.rawValue.toUpperCase();
    final prevRev = _snapshot[upper]?.revision ?? 0;
    _store.upsertGroupAvatarDisplay(
      LocalGroupAvatarDisplay(
        roomId: roomId,
        avatarMediaId: mediaId,
        revision: prevRev + 1,
        observedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (mediaId == null) {
      _plans.remove(upper);
    }
    _reloadAndEmit();
  }

  void _reloadAndEmit() {
    _snapshot = _store.loadGroupAvatarSnapshot();
    if (!_closed && !_updatesController.isClosed) {
      _updatesController.add(_snapshot);
    }
  }

  Future<void> close() async {
    if (!_closed) {
      _closed = true;
      await _updatesController.close();
    }
  }
}
