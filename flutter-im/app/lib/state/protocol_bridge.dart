import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';
import 'package:path_provider/path_provider.dart';

import '../core/models.dart';
import '../platform/livekit_call_controller.dart';
import '../platform/native_call_channel.dart';
import '../platform/secure_credential_store.dart';

/// Bridges the Riverpod UI layer with the pure Dart `im_core` / `im_protocol` /
/// `im_client_kit` SDK and native Android/iOS channels.
final imServerEnvironmentProvider = Provider<ImServerEnvironment>(
  (ref) => ImServerEnvironment.fromEnvironment(),
);

final imProtocolVersionProvider = Provider<int>(
  (ref) => imRealtimeProtocolVersion,
);

final imSecureCredentialStoreProvider = Provider<ImSecureCredentialStore>(
  (ref) => FlutterSecureCredentialStore(),
);

final imAuthRepositoryProvider = Provider<ImAuthRepository>(
  (ref) => HttpImAuthRepository(
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    platformLabel: Platform.isIOS
        ? 'iOS (Flutter)'
        : (Platform.isAndroid ? 'Android (Flutter)' : 'Flutter'),
  ),
);

final imSessionControllerProvider = Provider<ImClientSessionController>((ref) {
  final controller = ImClientSessionController(
    authRepository: ref.watch(imAuthRepositoryProvider),
    initialEnvironment: ref.watch(imServerEnvironmentProvider),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

final imRealtimeClientProvider = Provider<TlsRealtimeClient>((ref) {
  final client = TlsRealtimeClient(
    environment: ref.watch(imServerEnvironmentProvider),
  );
  ref.onDispose(client.dispose);
  return client;
});

final imNativeCallBridgeProvider = Provider<MethodChannelImCallBridge>((ref) {
  final bridge = MethodChannelImCallBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});

final imCallStateMachineProvider = Provider<ImCallStateMachine>((ref) {
  final bridge = ref.watch(imNativeCallBridgeProvider);
  final machine = ImCallStateMachine(
    realtimeClient: ref.watch(imRealtimeClientProvider),
    platformBridge: bridge,
  );
  bridge.onAudioSessionActivated = machine.onPlatformAudioSessionActivated;
  bridge.onNativeAnswerCall = (callId) async {
    try {
      await machine.acceptIncomingCall(callId, fromNativeCallKit: true);
    } catch (_) {}
  };
  bridge.onNativeEndCall = (callId) async {
    if (machine.currentCall?.callId == callId) {
      await machine.endOrRejectCall();
    }
  };
  bridge.onNativeMuteChanged = (callId, muted) {
    if (machine.currentCall?.callId == callId) {
      machine.setMuted(muted);
    }
  };
  ref.onDispose(machine.dispose);
  return machine;
});

final imLiveKitCallControllerProvider = Provider<LiveKitCallMediaController>((
  ref,
) {
  final controller = LiveKitCallMediaController(
    callStateMachine: ref.watch(imCallStateMachineProvider),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

final imAccountApiClientProvider = Provider<ImAccountApiClient?>((ref) {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  return ImAccountApiClient(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
  );
});

final imMediaCacheManagerProvider = FutureProvider<ImMediaCacheManager>((
  ref,
) async {
  Directory root;
  try {
    final cacheDir = await getApplicationCacheDirectory();
    root = Directory('${cacheDir.path}${Platform.pathSeparator}im_media_cache');
  } catch (_) {
    root = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}im_media_cache',
    );
  }
  return ImMediaCacheManager(
    rootDirectory: root,
    accountScopeId: 'default',
  );
});

final imMediaRemoteServiceProvider = FutureProvider<ImMediaRemoteService?>((
  ref,
) async {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  final cache = await ref.watch(imMediaCacheManagerProvider.future);
  return ImMediaRemoteService(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
    cacheManager: cache,
  );
});

final imMessageMutationClientProvider = Provider<ImMessageMutationClient?>((
  ref,
) {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  return ImMessageMutationClient(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
  );
});

final imProfilePresentationClientProvider =
    Provider<ImProfilePresentationClient?>((ref) {
      final authRepo = ref.watch(imAuthRepositoryProvider);
      if (authRepo is! HttpImAuthRepository) {
        return null;
      }
      return ImProfilePresentationClient(
        environment: ref.watch(imServerEnvironmentProvider),
        credentialStore: ref.watch(imSecureCredentialStoreProvider),
        authRepository: authRepo,
      );
    });

final imGroupAvatarClientProvider = Provider<ImGroupAvatarClient?>((ref) {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  return ImGroupAvatarClient(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
  );
});

final imSocialOperationClientProvider = Provider<ImSocialOperationClient?>((
  ref,
) {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  return ImSocialOperationClient(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
  );
});

final imGroupOperationClientProvider = Provider<ImGroupOperationClient?>((ref) {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  return ImGroupOperationClient(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
  );
});

final imAccountSettingsClientProvider = Provider<ImAccountSettingsClient?>((
  ref,
) {
  final authRepo = ref.watch(imAuthRepositoryProvider);
  if (authRepo is! HttpImAuthRepository) {
    return null;
  }
  return ImAccountSettingsClient(
    environment: ref.watch(imServerEnvironmentProvider),
    credentialStore: ref.watch(imSecureCredentialStoreProvider),
    authRepository: authRepo,
  );
});

/// Active reply target per conversation slot.
final replyDraftProvider = NotifierProvider.autoDispose
    .family<ReplyDraftNotifier, ChatMessage?, int>(ReplyDraftNotifier.new);

class ReplyDraftNotifier extends Notifier<ChatMessage?> {
  ReplyDraftNotifier(this.id);
  final int id;

  @override
  ChatMessage? build() => null;

  void setTarget(ChatMessage? message) => state = message;
  void clear() => state = null;
}

/// Peer's read-through sequence per conversation slot (for `已读` indicator).
final roomReadReceiptProvider =
    NotifierProvider<RoomReadReceiptNotifier, Map<int, int>>(
      RoomReadReceiptNotifier.new,
    );

class RoomReadReceiptNotifier extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() => const <int, int>{};

  void recordPeerRead(int slotId, int sequence) {
    final prev = state[slotId] ?? 0;
    if (sequence > prev) {
      state = <int, int>{...state, slotId: sequence};
    }
  }

  void clear() => state = const <int, int>{};
}

/// Account-wide persisted + live profile display snapshot (Single Source of Truth),
/// aligned with iOS `LocalProfileDisplaySnapshot` / `ProfileService`.
final profileSnapshotProvider = NotifierProvider<
  ProfileSnapshotNotifier,
  LocalProfileDisplaySnapshot
>(ProfileSnapshotNotifier.new);

class ProfileSnapshotNotifier extends Notifier<LocalProfileDisplaySnapshot> {
  @override
  LocalProfileDisplaySnapshot build() => const LocalProfileDisplaySnapshot();

  void update(LocalProfileDisplaySnapshot snapshot) {
    state = snapshot;
  }

  void clear() => state = const LocalProfileDisplaySnapshot();
}

/// Cross-context user display projection derived from [ImProfileService]
/// (`userId.toUpperCase() -> ResolvedUserPresentation`).
/// For room-scoped groupNickname isolation, read [profileSnapshotProvider]
/// with `ProfileViewLookupKey(userId: ..., context: ProfileViewContext.room(roomId))`.
final userPresentationCacheProvider = NotifierProvider<
  UserPresentationCacheNotifier,
  Map<String, ResolvedUserPresentation>
>(UserPresentationCacheNotifier.new);

class UserPresentationCacheNotifier
    extends Notifier<Map<String, ResolvedUserPresentation>> {
  @override
  Map<String, ResolvedUserPresentation> build() =>
      const <String, ResolvedUserPresentation>{};

  void syncFromProfileService(ImProfileService service) {
    final snap = service.snapshot;
    final next = <String, ResolvedUserPresentation>{};
    for (final entry in snap.basics.entries) {
      final resolved = service.resolvePresentation(entry.value.userId);
      if (resolved != null) {
        next[entry.key] = resolved;
      }
    }
    state = next;
  }

  void upsertAll(List<ResolvedUserPresentation> items) {
    if (items.isEmpty) return;
    final next = Map<String, ResolvedUserPresentation>.of(state);
    for (final item in items) {
      next[item.userId.rawValue.toUpperCase()] = item;
    }
    state = next;
  }

  void clear() => state = const <String, ResolvedUserPresentation>{};
}

final avatarFileCacheProvider =
    NotifierProvider<AvatarFileCacheNotifier, Map<String, File>>(
      AvatarFileCacheNotifier.new,
    );

/// Cached local group avatar files keyed by uppercase `roomId.rawValue`.
final groupAvatarFileCacheProvider =
    NotifierProvider<AvatarFileCacheNotifier, Map<String, File>>(
      AvatarFileCacheNotifier.new,
    );

class AvatarFileCacheNotifier extends Notifier<Map<String, File>> {
  @override
  Map<String, File> build() => const <String, File>{};

  void put(String key, File file) {
    if (state[key]?.path == file.path) return;
    state = <String, File>{...state, key: file};
  }

  void remove(String key) {
    if (!state.containsKey(key)) return;
    final next = Map<String, File>.of(state)..remove(key);
    state = next;
  }

  void clear() => state = const <String, File>{};
}

/// Synced social relationships (`targetUserIdUpper -> LiveRelationshipRecord`).
final relationshipsProvider = NotifierProvider<
  RelationshipsNotifier,
  Map<String, LiveRelationshipRecord>
>(RelationshipsNotifier.new);

class RelationshipsNotifier
    extends Notifier<Map<String, LiveRelationshipRecord>> {
  @override
  Map<String, LiveRelationshipRecord> build() =>
      const <String, LiveRelationshipRecord>{};

  void upsert(LiveRelationshipRecord record) {
    final key = record.targetUserId.rawValue.toUpperCase();
    state = <String, LiveRelationshipRecord>{...state, key: record};
  }

  void clear() => state = const <String, LiveRelationshipRecord>{};
}

/// Live cloud-synced blocked users (`targetUserId.toUpperCase()`).
final blockedUserIdsProvider =
    NotifierProvider<BlockedUserIdsNotifier, Set<String>>(
      BlockedUserIdsNotifier.new,
    );

class BlockedUserIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void setBlocked(UserId targetUserId, {required bool isBlocked}) {
    final key = targetUserId.rawValue.toUpperCase();
    final next = <String>{...state};
    if (isBlocked) {
      next.add(key);
    } else {
      next.remove(key);
    }
    state = next;
  }

  void clear() => state = const <String>{};
}

/// Live cloud-synced favorites (`favoriteId -> LiveFavoriteRecord`).
final favoritesProvider = NotifierProvider<
  FavoritesNotifier,
  Map<String, LiveFavoriteRecord>
>(FavoritesNotifier.new);

class FavoritesNotifier extends Notifier<Map<String, LiveFavoriteRecord>> {
  @override
  Map<String, LiveFavoriteRecord> build() =>
      const <String, LiveFavoriteRecord>{};

  void apply(String favoriteId, LiveFavoriteRecord? record) {
    final next = <String, LiveFavoriteRecord>{...state};
    if (record == null) {
      next.remove(favoriteId);
    } else {
      next[favoriteId] = record;
    }
    state = next;
  }

  void clear() => state = const <String, LiveFavoriteRecord>{};
}

/// Live group announcement banner text per slot (`slotId -> announcement`).
final roomAnnouncementProvider =
    NotifierProvider<RoomAnnouncementNotifier, Map<int, String>>(
      RoomAnnouncementNotifier.new,
    );

class RoomAnnouncementNotifier extends Notifier<Map<int, String>> {
  @override
  Map<int, String> build() => const <int, String>{};

  void setAnnouncement(int slotId, String body) {
    final trimmed = body.trim();
    final next = <int, String>{...state};
    if (trimmed.isEmpty) {
      next.remove(slotId);
    } else {
      next[slotId] = trimmed;
    }
    state = next;
  }

  void clear() => state = const <int, String>{};
}

/// Live pinned message ID per group slot (`slotId -> messageId`).
final roomPinnedMessageProvider =
    NotifierProvider<RoomPinnedMessageNotifier, Map<int, String>>(
      RoomPinnedMessageNotifier.new,
    );

class RoomPinnedMessageNotifier extends Notifier<Map<int, String>> {
  @override
  Map<int, String> build() => const <int, String>{};

  void setPinned(int slotId, String messageId, {required bool isPinned}) {
    final next = <int, String>{...state};
    if (isPinned) {
      next[slotId] = messageId;
    } else if (next[slotId] == messageId) {
      next.remove(slotId);
    }
    state = next;
  }

  void clear() => state = const <int, String>{};
}

/// Live online presence per conversation slot (`slotId -> isOnline`),
/// with automatic TTL expiry aligned with iOS `ConversationActivityStore`.
/// Absent entry means presence is unknown, expired, or hidden by privacy.
final roomPresenceProvider =
    NotifierProvider<RoomPresenceNotifier, Map<int, bool>>(
      RoomPresenceNotifier.new,
    );

class RoomPresenceNotifier extends Notifier<Map<int, bool>> {
  final Map<int, Timer> _expiryTimers = <int, Timer>{};

  @override
  Map<int, bool> build() {
    ref.onDispose(_cancelAllTimers);
    return const <int, bool>{};
  }

  void _cancelAllTimers() {
    for (final t in _expiryTimers.values) {
      t.cancel();
    }
    _expiryTimers.clear();
  }

  void setOnline(int slotId, bool isOnline, {int expiresAtMs = 0}) {
    _expiryTimers.remove(slotId)?.cancel();
    if (expiresAtMs > 0) {
      final remainingMs = expiresAtMs - DateTime.now().millisecondsSinceEpoch;
      if (remainingMs <= 0) {
        clearSlot(slotId);
        return;
      }
      _expiryTimers[slotId] = Timer(
        Duration(milliseconds: remainingMs),
        () => clearSlot(slotId),
      );
    }
    if (state[slotId] == isOnline) return;
    state = <int, bool>{...state, slotId: isOnline};
  }

  void clearSlot(int slotId) {
    _expiryTimers.remove(slotId)?.cancel();
    if (!state.containsKey(slotId)) return;
    final next = Map<int, bool>.of(state)..remove(slotId);
    state = next;
  }

  void clear() {
    _cancelAllTimers();
    state = const <int, bool>{};
  }
}

/// Live peer typing users per conversation slot (`slotId -> Set<userIdUpper>`),
/// with per-user TTL expiry aligned with iOS `ConversationActivityStore`.
final roomTypingProvider =
    NotifierProvider<RoomTypingNotifier, Map<int, Set<String>>>(
      RoomTypingNotifier.new,
    );

class RoomTypingNotifier extends Notifier<Map<int, Set<String>>> {
  final Map<String, Timer> _expiryTimers = <String, Timer>{};

  @override
  Map<int, Set<String>> build() {
    ref.onDispose(_cancelAllTimers);
    return const <int, Set<String>>{};
  }

  void _cancelAllTimers() {
    for (final t in _expiryTimers.values) {
      t.cancel();
    }
    _expiryTimers.clear();
  }

  String _timerKey(int slotId, String userId) => '$slotId|$userId';

  void setTyping(int slotId, bool isTyping) {
    applyTyping(slotId, 'peer', isTyping: isTyping);
  }

  void applyTyping(
    int slotId,
    String userId, {
    required bool isTyping,
    int expiresAtMs = 0,
  }) {
    final normalizedUser = userId.toUpperCase();
    final key = _timerKey(slotId, normalizedUser);
    _expiryTimers.remove(key)?.cancel();

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remainingMs = expiresAtMs > 0 ? (expiresAtMs - nowMs) : 6000;
    if (!isTyping || remainingMs <= 0) {
      _removeUser(slotId, normalizedUser);
      return;
    }

    _expiryTimers[key] = Timer(
      Duration(milliseconds: remainingMs.clamp(500, 15000)),
      () => _removeUser(slotId, normalizedUser),
    );

    final current = state[slotId];
    if (current != null && current.contains(normalizedUser)) return;
    final nextSet = <String>{...?current, normalizedUser};
    state = <int, Set<String>>{...state, slotId: Set.unmodifiable(nextSet)};
  }

  void _removeUser(int slotId, String normalizedUser) {
    _expiryTimers.remove(_timerKey(slotId, normalizedUser))?.cancel();
    final current = state[slotId];
    if (current == null || !current.contains(normalizedUser)) return;
    final nextSet = Set<String>.of(current)..remove(normalizedUser);
    final next = Map<int, Set<String>>.of(state);
    if (nextSet.isEmpty) {
      next.remove(slotId);
    } else {
      next[slotId] = Set.unmodifiable(nextSet);
    }
    state = next;
  }

  void clearSlot(int slotId) {
    final prefix = '$slotId|';
    final keys = _expiryTimers.keys.where((k) => k.startsWith(prefix)).toList();
    for (final k in keys) {
      _expiryTimers.remove(k)?.cancel();
    }
    if (!state.containsKey(slotId)) return;
    final next = Map<int, Set<String>>.of(state)..remove(slotId);
    state = next;
  }

  void clear() {
    _cancelAllTimers();
    state = const <int, Set<String>>{};
  }
}
