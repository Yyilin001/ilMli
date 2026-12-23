import 'dart:async';

import 'package:im_core/im_core.dart';

import 'profile_models.dart';
import 'profile_presentation_client.dart';
import 'sqlite_local_store.dart';

/// Account-wide profile authority & cache aligned with iOS `ProfileService` +
/// `ProfilePresentationRepository` + `ProfileProjectionReader`.
///
/// Other modules (conversations, messages, contacts, search, calls) hold only
/// `UserId` / `RoomId` references and read/subscribe through this single source
/// of truth. Persistent display facts live in SQLite (`profile_basics` +
/// `profile_context_displays`), while temporary avatar download URLs/headers
/// stay strictly in memory.
final class ImProfileService {
  ImProfileService({
    required this.selfUserId,
    required SqliteImLocalStore store,
    ImProfilePresentationClient? client,
    this.leaseDuration = const Duration(minutes: 5),
  }) : _store = store,
       _client = client {
    _snapshot = _store.loadProfileSnapshot();
  }

  final UserId selfUserId;
  final SqliteImLocalStore _store;
  final ImProfilePresentationClient? _client;
  final Duration leaseDuration;

  late LocalProfileDisplaySnapshot _snapshot;
  final Map<String, AvatarDownloadPlan> _avatarPlans =
      <String, AvatarDownloadPlan>{};
  final Map<ProfileViewLookupKey, int> _leaseObservedAtMs =
      <ProfileViewLookupKey, int>{};
  final Set<ProfileViewLookupKey> _deniedKeys = <ProfileViewLookupKey>{};
  final Set<ProfileViewLookupKey> _inFlightKeys = <ProfileViewLookupKey>{};
  final StreamController<LocalProfileDisplaySnapshot> _updatesController =
      StreamController<LocalProfileDisplaySnapshot>.broadcast();
  bool _closed = false;

  LocalProfileDisplaySnapshot get snapshot => _snapshot;

  Stream<LocalProfileDisplaySnapshot> get updates => _updatesController.stream;

  AvatarDownloadPlan? avatarPlanFor(UserId userId) =>
      _avatarPlans[userId.rawValue.toUpperCase()];

  AvatarDownloadPlan? avatarPlanForRaw(String rawUserId) =>
      _avatarPlans[rawUserId.toUpperCase()];

  String? displayNameFor(
    UserId userId, {
    RoomId? roomId,
    bool isDirect = false,
  }) {
    final key = _lookupKeyFor(userId, roomId: roomId, isDirect: isDirect);
    return _snapshot.displayNameFor(key);
  }

  String? avatarMediaIdFor(
    UserId userId, {
    RoomId? roomId,
    bool isDirect = false,
  }) {
    final key = _lookupKeyFor(userId, roomId: roomId, isDirect: isDirect);
    return _snapshot.avatarMediaIdFor(key);
  }

  /// Resolves a context-accurate [ResolvedUserPresentation] from the authority
  /// snapshot + ephemeral avatar download plan.
  ResolvedUserPresentation? resolvePresentation(
    UserId userId, {
    RoomId? roomId,
    bool isDirect = false,
  }) {
    final key = _lookupKeyFor(userId, roomId: roomId, isDirect: isDirect);
    if (_snapshot.isDenied(key)) return null;
    final upper = key.normalizedUserId;
    final basic = _snapshot.basics[upper];
    final scoped = _snapshot.records[key];
    if (basic == null && scoped == null) return null;

    final plan = _avatarPlans[upper];
    final avatarMediaId = _snapshot.avatarMediaIdFor(key);
    final displayName =
        (basic?.displayName.trim().isNotEmpty == true)
            ? basic!.displayName.trim()
            : (scoped?.displayName.trim() ?? '');

    return ResolvedUserPresentation(
      userId: userId,
      displayName: displayName.isNotEmpty
          ? displayName
          : (_snapshot.displayNameFor(key) ?? upper.substring(0, 6)),
      handle: basic?.handle ?? scoped?.handle,
      remarkName: basic?.remarkName ?? scoped?.remarkName,
      groupNickname: key.context is RoomProfileContext
          ? scoped?.groupNickname
          : null,
      avatarMediaId: avatarMediaId,
      avatarDownloadUrl:
          (plan != null &&
                  (avatarMediaId == null || plan.avatarMediaId == avatarMediaId))
              ? plan.downloadUrl
              : null,
      avatarHeaders:
          (plan != null &&
                  (avatarMediaId == null || plan.avatarMediaId == avatarMediaId))
              ? plan.headers
              : const <String, String>{},
    );
  }

  /// Ensures [keys] are loaded and fresh, deduplicating in-flight requests and
  /// chunking per server limits (`directConversation`: 8, others: 64).
  Future<void> ensureLoaded(
    Iterable<ProfileViewLookupKey> keys, {
    bool forceRefresh = false,
  }) async {
    final client = _client;
    if (_closed || client == null) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final ttlMs = leaseDuration.inMilliseconds;
    final selfUpper = selfUserId.rawValue.toUpperCase();

    final normalized = <ProfileViewLookupKey>{};
    for (final rawKey in keys) {
      // Server rejects self under directConversation; route self through relationship.
      final key =
          (rawKey.normalizedUserId == selfUpper &&
                  rawKey.context is DirectConversationProfileContext)
              ? ProfileViewLookupKey(
                  userId: rawKey.userId,
                  context: const ProfileViewContext.relationship(),
                )
              : rawKey;

      if (_inFlightKeys.contains(key)) continue;
      if (!forceRefresh) {
        if (_deniedKeys.contains(key)) continue;
        final observedAt = _leaseObservedAtMs[key];
        if (observedAt != null && (nowMs - observedAt) < ttlMs) {
          continue;
        }
      }
      normalized.add(key);
    }

    if (normalized.isEmpty) return;
    _inFlightKeys.addAll(normalized);

    final directKeys = <ProfileViewLookupKey>[];
    final otherKeys = <ProfileViewLookupKey>[];
    for (final k in normalized) {
      if (k.context is DirectConversationProfileContext) {
        directKeys.add(k);
      } else {
        otherKeys.add(k);
      }
    }

    final chunks = <List<ProfileViewLookupKey>>[
      for (var i = 0; i < directKeys.length; i += 8)
        directKeys.sublist(i, i + 8 < directKeys.length ? i + 8 : directKeys.length),
      for (var i = 0; i < otherKeys.length; i += 64)
        otherKeys.sublist(i, i + 64 < otherKeys.length ? i + 64 : otherKeys.length),
    ];

    var anyChanged = false;
    try {
      for (final chunk in chunks) {
        if (_closed) break;
        final batch = await client.fetchBatchAuthorized(chunk);
        if (_closed) break;

        final fetchedAtMs = DateTime.now().millisecondsSinceEpoch;
        for (final k in chunk) {
          _leaseObservedAtMs[k] = fetchedAtMs;
        }
        if (batch.deniedKeys.isNotEmpty) {
          _deniedKeys.addAll(batch.deniedKeys);
          anyChanged = true;
        }
        if (batch.avatarPlans.isNotEmpty) {
          _avatarPlans.addAll(batch.avatarPlans);
          anyChanged = true;
        }
        if (batch.displays.isNotEmpty) {
          for (final d in batch.displays) {
            _deniedKeys.remove(d.key);
            if (d.avatarMediaId == null) {
              _avatarPlans.remove(d.key.normalizedUserId);
            }
          }
          final persisted = _store.upsertProfileDisplays(batch.displays);
          if (persisted || forceRefresh) {
            anyChanged = true;
          }
        }
      }
      if (anyChanged && !_closed) {
        _reloadAndEmit();
      }
    } finally {
      _inFlightKeys.removeAll(normalized);
    }
  }

  /// Write-through update when the user changes a contact's remark.
  void applyContactRemark(UserId userId, String? remarkName) {
    if (_closed) return;
    _store.updateLocalContactRemark(userId, remarkName);
    _reloadAndEmit();
  }

  /// Write-through update when a room-scoped group nickname changes.
  void applyGroupNickname({
    required RoomId roomId,
    required UserId userId,
    required String? groupNickname,
  }) {
    if (_closed) return;
    _store.updateLocalGroupNickname(
      roomId: roomId,
      userId: userId,
      groupNickname: groupNickname,
    );
    _reloadAndEmit();
  }

  /// Write-through update when the signed-in user updates their own profile/avatar.
  void applyOwnProfile({
    String? displayName,
    String? avatarMediaId,
    bool removeAvatar = false,
  }) {
    if (_closed) return;
    _store.updateLocalOwnProfile(
      selfUserId,
      displayName: displayName,
      avatarMediaId: avatarMediaId,
      removeAvatar: removeAvatar,
    );
    if (removeAvatar) {
      _avatarPlans.remove(selfUserId.rawValue.toUpperCase());
    }
    _reloadAndEmit();
  }

  /// Forces a direct reload from SQLite and broadcasts the latest snapshot.
  void _reloadAndEmit() {
    final loaded = _store.loadProfileSnapshot();
    _snapshot = LocalProfileDisplaySnapshot(
      basics: loaded.basics,
      records: loaded.records,
      deniedKeys: Set<ProfileViewLookupKey>.unmodifiable(_deniedKeys),
      deniedUsers: loaded.deniedUsers,
    );
    if (!_closed && !_updatesController.isClosed) {
      _updatesController.add(_snapshot);
    }
  }

  ProfileViewLookupKey _lookupKeyFor(
    UserId userId, {
    RoomId? roomId,
    bool isDirect = false,
  }) {
    if (roomId != null) {
      return ProfileViewLookupKey(
        userId: userId,
        context: ProfileViewContext.room(roomId),
      );
    }
    final selfUpper = selfUserId.rawValue.toUpperCase();
    if (isDirect && userId.rawValue.toUpperCase() != selfUpper) {
      return ProfileViewLookupKey(
        userId: userId,
        context: const ProfileViewContext.directConversation(),
      );
    }
    return ProfileViewLookupKey(
      userId: userId,
      context: const ProfileViewContext.relationship(),
    );
  }

  Future<void> close() async {
    if (!_closed) {
      _closed = true;
      await _updatesController.close();
    }
  }
}
