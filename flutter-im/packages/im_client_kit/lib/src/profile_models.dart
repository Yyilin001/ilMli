import 'package:im_core/im_core.dart';

/// Profile lookup context aligned with iOS `ProfileViewContext`.
sealed class ProfileViewContext {
  const ProfileViewContext();

  const factory ProfileViewContext.relationship() = RelationshipProfileContext;
  const factory ProfileViewContext.directConversation() =
      DirectConversationProfileContext;
  const factory ProfileViewContext.room(RoomId roomId) = RoomProfileContext;
  const factory ProfileViewContext.groupJoinReview(RoomId roomId) =
      GroupJoinReviewProfileContext;

  String get kindName;
  RoomId? get roomId => null;

  String get storageToken =>
      roomId == null ? kindName : '$kindName:${roomId!.rawValue.toUpperCase()}';

  Map<String, Object?> toWireJson();

  static ProfileViewContext fromStorage({
    required String kind,
    String? roomId,
  }) {
    return switch (kind) {
      'relationship' => const ProfileViewContext.relationship(),
      'directConversation' => const ProfileViewContext.directConversation(),
      'room' when roomId != null && roomId.isNotEmpty =>
        ProfileViewContext.room(RoomId(roomId)),
      'groupJoinReview' when roomId != null && roomId.isNotEmpty =>
        ProfileViewContext.groupJoinReview(RoomId(roomId)),
      _ => const ProfileViewContext.relationship(),
    };
  }
}

final class RelationshipProfileContext extends ProfileViewContext {
  const RelationshipProfileContext();

  @override
  String get kindName => 'relationship';

  @override
  Map<String, Object?> toWireJson() => const <String, Object?>{
    'relationship': <String, Object?>{},
  };

  @override
  bool operator ==(Object other) => other is RelationshipProfileContext;

  @override
  int get hashCode => 1;
}

final class DirectConversationProfileContext extends ProfileViewContext {
  const DirectConversationProfileContext();

  @override
  String get kindName => 'directConversation';

  @override
  Map<String, Object?> toWireJson() => const <String, Object?>{
    'directConversation': <String, Object?>{},
  };

  @override
  bool operator ==(Object other) => other is DirectConversationProfileContext;

  @override
  int get hashCode => 2;
}

final class RoomProfileContext extends ProfileViewContext {
  const RoomProfileContext(this.roomId);

  @override
  final RoomId roomId;

  @override
  String get kindName => 'room';

  @override
  Map<String, Object?> toWireJson() => <String, Object?>{
    'room': <String, Object?>{
      '_0': <String, Object?>{'rawValue': roomId.rawValue.toUpperCase()},
    },
  };

  @override
  bool operator ==(Object other) =>
      other is RoomProfileContext && other.roomId == roomId;

  @override
  int get hashCode => Object.hash(3, roomId);
}

final class GroupJoinReviewProfileContext extends ProfileViewContext {
  const GroupJoinReviewProfileContext(this.roomId);

  @override
  final RoomId roomId;

  @override
  String get kindName => 'groupJoinReview';

  @override
  Map<String, Object?> toWireJson() => <String, Object?>{
    'groupJoinReview': <String, Object?>{
      '_0': <String, Object?>{'rawValue': roomId.rawValue.toUpperCase()},
    },
  };

  @override
  bool operator ==(Object other) =>
      other is GroupJoinReviewProfileContext && other.roomId == roomId;

  @override
  int get hashCode => Object.hash(4, roomId);
}

/// Composite lookup key aligned with iOS `ProfileViewLookupKey`.
final class ProfileViewLookupKey {
  const ProfileViewLookupKey({
    required this.userId,
    required this.context,
  });

  final UserId userId;
  final ProfileViewContext context;

  String get normalizedUserId => userId.rawValue.toUpperCase();

  String get storageKey => '$normalizedUserId|${context.storageToken}';

  Map<String, Object?> toWireJson() => <String, Object?>{
    'userID': <String, Object?>{'rawValue': normalizedUserId},
    'context': context.toWireJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is ProfileViewLookupKey &&
      other.normalizedUserId == normalizedUserId &&
      other.context == context;

  @override
  int get hashCode => Object.hash(normalizedUserId, context);

  @override
  String toString() => 'ProfileViewLookupKey($storageKey)';
}

/// Ephemeral in-memory avatar download plan. NEVER persisted to SQLite,
/// aligned with iOS `LocalProfileDisplay` security boundary.
final class AvatarDownloadPlan {
  const AvatarDownloadPlan({
    required this.avatarMediaId,
    required this.downloadUrl,
    this.headers = const <String, String>{},
    required this.observedAtMs,
  });

  final String avatarMediaId;
  final String downloadUrl;
  final Map<String, String> headers;
  final int observedAtMs;
}

/// Account-local per-context display facts aligned with iOS `LocalProfileDisplay`.
/// Contains NO temporary download URL, token, or access lease.
final class LocalProfileDisplay {
  const LocalProfileDisplay({
    required this.key,
    required this.displayName,
    this.handle,
    this.avatarMediaId,
    this.profileRevision = 0,
    this.visibilityRevision = 0,
    this.contextRevision = 0,
    this.remarkName,
    this.remarkRevision = 0,
    this.groupNickname,
    this.groupNicknameRevision = 0,
    required this.observedAtMs,
  });

  final ProfileViewLookupKey key;
  final String displayName;
  final String? handle;
  final String? avatarMediaId;
  final int profileRevision;
  final int visibilityRevision;
  final int contextRevision;
  final String? remarkName;
  final int remarkRevision;
  final String? groupNickname;
  final int groupNicknameRevision;
  final int observedAtMs;

  /// Monotonicity check aligned with iOS `LocalProfileDisplay.supersedes(_:)`.
  bool supersedes(LocalProfileDisplay previous) {
    return profileRevision >= previous.profileRevision &&
        visibilityRevision >= previous.visibilityRevision &&
        contextRevision >= previous.contextRevision &&
        observedAtMs >= previous.observedAtMs &&
        remarkRevision >= previous.remarkRevision &&
        groupNicknameRevision >= previous.groupNicknameRevision;
  }

  /// Display name resolution order: contact remark > room groupNickname > displayName > @handle.
  String get preferredName {
    final remark = remarkName?.trim() ?? '';
    if (remark.isNotEmpty) return remark;
    final nick = groupNickname?.trim() ?? '';
    if (nick.isNotEmpty) return nick;
    final name = displayName.trim();
    if (name.isNotEmpty) return name;
    final h = handle?.trim() ?? '';
    if (h.isNotEmpty) return '@$h';
    final raw = key.normalizedUserId;
    return raw.length >= 6 ? raw.substring(0, 6) : raw;
  }
}

/// Cross-context account basics aligned with iOS `LocalProfileDisplayBasics`.
/// Public identity and contact remark outlive individual room contexts.
final class LocalProfileDisplayBasics {
  const LocalProfileDisplayBasics({
    required this.userId,
    required this.displayName,
    this.handle,
    this.avatarMediaId,
    this.profileRevision = 0,
    this.visibilityRevision = 0,
    this.remarkName,
    this.remarkRevision = 0,
    required this.observedAtMs,
  });

  factory LocalProfileDisplayBasics.merge(
    LocalProfileDisplay incoming, {
    LocalProfileDisplayBasics? previous,
  }) {
    final strictlyNewerIdentity = previous == null ||
        incoming.profileRevision > previous.profileRevision ||
        incoming.visibilityRevision > previous.visibilityRevision;
    final newerIdentity = strictlyNewerIdentity ||
        (incoming.profileRevision >= previous.profileRevision &&
            incoming.visibilityRevision >= previous.visibilityRevision);
    final newerRemark = previous == null ||
        (incoming.remarkRevision > previous.remarkRevision ||
            (incoming.remarkRevision == previous.remarkRevision &&
                incoming.remarkName != null));
    return LocalProfileDisplayBasics(
      userId: incoming.key.userId,
      displayName: newerIdentity ? incoming.displayName : previous.displayName,
      handle: newerIdentity ? (incoming.handle ?? previous?.handle) : previous.handle,
      avatarMediaId: strictlyNewerIdentity
          ? incoming.avatarMediaId
          : (newerIdentity
              ? (incoming.avatarMediaId ?? previous.avatarMediaId)
              : previous.avatarMediaId),
      profileRevision: newerIdentity
          ? incoming.profileRevision
          : previous.profileRevision,
      visibilityRevision: newerIdentity
          ? incoming.visibilityRevision
          : previous.visibilityRevision,
      remarkName: newerRemark ? incoming.remarkName : previous.remarkName,
      remarkRevision: newerRemark
          ? incoming.remarkRevision
          : previous.remarkRevision,
      observedAtMs: previous == null || incoming.observedAtMs >= previous.observedAtMs
          ? incoming.observedAtMs
          : previous.observedAtMs,
    );
  }

  final UserId userId;
  final String displayName;
  final String? handle;
  final String? avatarMediaId;
  final int profileRevision;
  final int visibilityRevision;
  final String? remarkName;
  final int remarkRevision;
  final int observedAtMs;

  String get normalizedUserId => userId.rawValue.toUpperCase();

  String get preferredName {
    final remark = remarkName?.trim() ?? '';
    if (remark.isNotEmpty) return remark;
    final name = displayName.trim();
    if (name.isNotEmpty) return name;
    final h = handle?.trim() ?? '';
    if (h.isNotEmpty) return '@$h';
    return normalizedUserId.length >= 6
        ? normalizedUserId.substring(0, 6)
        : normalizedUserId;
  }
}

/// Immutable profile snapshot aligned with iOS `LocalProfileDisplaySnapshot`.
final class LocalProfileDisplaySnapshot {
  const LocalProfileDisplaySnapshot({
    this.basics = const <String, LocalProfileDisplayBasics>{},
    this.records = const <ProfileViewLookupKey, LocalProfileDisplay>{},
    this.deniedKeys = const <ProfileViewLookupKey>{},
    this.deniedUsers = const <String>{},
  });

  /// Keyed by uppercase `userId.rawValue`.
  final Map<String, LocalProfileDisplayBasics> basics;
  final Map<ProfileViewLookupKey, LocalProfileDisplay> records;
  final Set<ProfileViewLookupKey> deniedKeys;
  final Set<String> deniedUsers;

  bool isDenied(ProfileViewLookupKey key) =>
      deniedKeys.contains(key) || deniedUsers.contains(key.normalizedUserId);

  /// Resolves the best display name for [key] without letting one room's
  /// groupNickname bleed into another room or direct conversation.
  String? displayNameFor(ProfileViewLookupKey key) {
    if (isDenied(key)) return null;
    final basic = basics[key.normalizedUserId];
    final scoped = records[key];

    // 1. Contact remark always wins (cross-context).
    final remark = (basic?.remarkName?.trim().isNotEmpty == true)
        ? basic!.remarkName!.trim()
        : (scoped?.remarkName?.trim().isNotEmpty == true
            ? scoped!.remarkName!.trim()
            : null);
    if (remark != null) return remark;

    // 2. Room-specific groupNickname applies ONLY inside that room context.
    if (key.context is RoomProfileContext &&
        scoped?.groupNickname != null &&
        scoped!.groupNickname!.trim().isNotEmpty) {
      return scoped.groupNickname!.trim();
    }

    // 3. Public displayName (prefer newer revision between basic and scoped).
    if (basic != null && basic.displayName.trim().isNotEmpty) {
      return basic.displayName.trim();
    }
    if (scoped != null && scoped.displayName.trim().isNotEmpty) {
      return scoped.displayName.trim();
    }
    final handle = basic?.handle ?? scoped?.handle;
    if (handle != null && handle.trim().isNotEmpty) {
      return '@${handle.trim()}';
    }
    return null;
  }

  /// Resolves the avatar mediaID for [key] (nil if denied).
  String? avatarMediaIdFor(ProfileViewLookupKey key) {
    if (isDenied(key)) return null;
    final basic = basics[key.normalizedUserId];
    final scoped = records[key];
    if (basic != null && scoped != null) {
      if (basic.profileRevision >= scoped.profileRevision &&
          basic.visibilityRevision >= scoped.visibilityRevision) {
        return basic.avatarMediaId ?? scoped.avatarMediaId;
      }
      return scoped.avatarMediaId ?? basic.avatarMediaId;
    }
    return basic?.avatarMediaId ?? scoped?.avatarMediaId;
  }

  /// Resolves handle for a user across contexts.
  String? handleFor(UserId userId) {
    final upper = userId.rawValue.toUpperCase();
    if (deniedUsers.contains(upper)) return null;
    return basics[upper]?.handle;
  }
}

/// Authorized network fetch result combining persisted display facts
/// with an ephemeral in-memory [AvatarDownloadPlan].
final class AuthorizedProfileBatchResult {
  const AuthorizedProfileBatchResult({
    required this.displays,
    required this.avatarPlans,
    required this.deniedKeys,
  });

  final List<LocalProfileDisplay> displays;
  final Map<String, AvatarDownloadPlan> avatarPlans;
  final Set<ProfileViewLookupKey> deniedKeys;
}
