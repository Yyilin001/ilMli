import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/profiles.dart';
import 'live_runtime.dart';
import 'protocol_bridge.dart';
import 'resources.dart';
import 'contact_notes.dart';

final _baseContactDirectoryProvider = Provider<ContactDirectory>((ref) {
  ref.watch(liveDirectoryRevisionProvider);
  final engine = ref.watch(engineProvider);

  // Friends are authoritatively driven by `relationshipsProvider`
  // (`state == 'accepted'`, excluding blocked users), matching iOS `ContactsStore`.
  final relationships = ref.watch(relationshipsProvider);
  final blockedIds = ref.watch(blockedUserIdsProvider);
  final presentations = ref.watch(userPresentationCacheProvider);
  final profileSnapshot = ref.watch(profileSnapshotProvider);
  final runtime = ref.read(liveRuntimeProvider.notifier);

  // Index existing direct conversations by peer user ID so friends who already
  // have a direct room link directly to its `slotId`.
  final directSlotByUser = <String, (int slotId, String name, String remark)>{};
  final entries = <ContactSummary>[];
  for (final c in engine.orderedConversations) {
    if (c.isGroup) {
      entries.add(
        ContactSummary(
          id: c.id,
          name: c.name,
          isGroup: true,
          remark: c.remark,
        ),
      );
    } else {
      final peerId = runtime.peerUserIdForSlot(c.id)?.toUpperCase();
      if (peerId != null) {
        directSlotByUser[peerId] = (c.id, c.name, c.remark);
      }
    }
  }

  final addedUsers = <String>{};
  for (final rel in relationships.values) {
    if (rel.state != 'accepted') continue;
    final key = rel.targetUserId.rawValue.toUpperCase();
    if (blockedIds.contains(key) || !addedUsers.add(key)) continue;
    final profile = presentations[key];
    final basics = profileSnapshot.basics[key];
    final existingDirect = directSlotByUser[key];
    final displayName = (profile?.displayName.trim().isNotEmpty ?? false)
        ? profile!.displayName.trim()
        : ((basics?.displayName.trim().isNotEmpty ?? false)
              ? basics!.displayName.trim()
              : (existingDirect != null && existingDirect.$2.trim().isNotEmpty
                    ? existingDirect.$2.trim()
                    : '用户 ${key.substring(0, 6)}'));
    final remark = (profile?.remarkName?.trim().isNotEmpty ?? false)
        ? profile!.remarkName!.trim()
        : ((basics?.remarkName?.trim().isNotEmpty ?? false)
              ? basics!.remarkName!.trim()
              : (existingDirect?.$3 ?? ''));
    final resolvedHandle = (profile?.handle?.trim().isNotEmpty ?? false)
        ? profile!.handle!.trim()
        : basics?.handle;
    final slotId = existingDirect?.$1 ?? -(key.hashCode.abs() + 1);
    entries.add(
      ContactSummary(
        id: slotId,
        name: displayName,
        isGroup: false,
        remark: remark,
        userId: key,
        publicHandle: resolvedHandle,
      ),
    );
  }

  return ContactDirectory.fromEntries(entries);
});
final contactDirectoryProvider = Provider<ContactDirectory>(
  (ref) => ref
      .watch(_baseContactDirectoryProvider)
      .withNotes(ref.watch(contactNotesStoreProvider)),
);

final contactDisplayNameProvider = Provider.autoDispose.family<String, int>((
  ref,
  id,
) {
  ref.watch(liveDirectoryRevisionProvider);
  final remark = ref.watch(
    contactNotesProvider(id).select((notes) => notes.remark),
  );
  return remark.isEmpty
      ? ref.watch(engineProvider).conversation(id).name
      : remark;
});

final contactProfileProvider = Provider.autoDispose.family<ContactProfile, int>(
  (ref, id) {
    final engine = ref.watch(engineProvider);
    final item = engine.conversation(id);
    final remark = ref.watch(
      contactNotesProvider(id).select((notes) => notes.remark),
    );
    return ContactDirectory.describe(
      ContactSummary(
        id: id,
        name: item.name,
        isGroup: item.isGroup,
        remark: remark,
      ),
    );
  },
);

class ContactFilter {
  const ContactFilter({this.query = '', this.groups = false});
  final String query;
  final bool groups;
}

final contactFilterProvider =
    NotifierProvider<ContactFilterNotifier, ContactFilter>(
      ContactFilterNotifier.new,
    );

class ContactFilterNotifier extends Notifier<ContactFilter> {
  @override
  ContactFilter build() => const ContactFilter();

  void filter({String? query, bool? groups}) {
    final next = ContactFilter(
      query: (query ?? state.query).trim().toLowerCase(),
      groups: groups ?? state.groups,
    );
    if (next.query != state.query || next.groups != state.groups) state = next;
  }
}

final contactResultsProvider = Provider<List<ContactSummary>>((ref) {
  final directory = ref.watch(contactDirectoryProvider);
  final filter = ref.watch(contactFilterProvider);
  final source = filter.groups ? directory.groups : directory.friends;
  if (filter.query.isEmpty) return source;
  final notes = ref.watch(contactNotesStoreProvider);
  return List.unmodifiable(
    source.where(
      (c) =>
          c.name.toLowerCase().contains(filter.query) ||
          c.originalName.toLowerCase().contains(filter.query) ||
          (notes[c.id]?.tags.any(
                (tag) => tag.toLowerCase().contains(filter.query),
              ) ??
              false) ||
          c.handle.contains(filter.query) ||
          c.sortKey.contains(filter.query.toUpperCase()),
    ),
  );
});

final myProfileProvider = NotifierProvider<MyProfileNotifier, MyProfile>(
  MyProfileNotifier.new,
);

class MyProfileNotifier extends Notifier<MyProfile> {
  @override
  MyProfile build() => const MyProfile();

  void save({
    required String name,
    required String region,
    required String bio,
  }) {
    final next = MyProfile(
      name: name.trim(),
      region: region.trim(),
      bio: bio.trim(),
    );
    if (next.name.isEmpty) throw ArgumentError.value(name, 'name', '昵称不能为空');
    if (next.name != state.name ||
        next.region != state.region ||
        next.bio != state.bio) {
      state = next;
    }
  }
}

final contactIndexProvider = Provider<ContactListIndex>(
  (ref) => ContactListIndex(ref.watch(contactResultsProvider)),
);
