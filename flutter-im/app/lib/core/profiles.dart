import 'package:lpinyin/lpinyin.dart';

import 'chat_engine.dart';
import 'contact_notes.dart';

class ContactSummary {
  ContactSummary({
    required this.id,
    required String name,
    required this.isGroup,
    String remark = '',
    this.userId,
    this.publicHandle,
  }) : originalName = name,
       name = remark.isEmpty ? name : remark,
       sortKey = PinyinHelper.getPinyinE(
         (remark.isEmpty ? name : remark).trim(),
         separator: '',
         format: PinyinFormat.WITHOUT_TONE,
         defPinyin: '#',
       ).toUpperCase();
  final int id;
  final String name, originalName;
  final bool isGroup;
  final String sortKey;
  final String? userId;
  final String? publicHandle;
  String get initial =>
      sortKey.isNotEmpty &&
          sortKey.codeUnitAt(0) >= 65 &&
          sortKey.codeUnitAt(0) <= 90
      ? sortKey[0]
      : '#';
  static int compare(ContactSummary a, ContactSummary b) {
    if ((a.initial == '#') != (b.initial == '#')) {
      return a.initial == '#' ? 1 : -1;
    }
    final order = a.sortKey.compareTo(b.sortKey);
    return order != 0 ? order : a.id.compareTo(b.id);
  }

  String get handle {
    final real = publicHandle?.trim();
    if (real != null && real.isNotEmpty) {
      return real.startsWith('@') ? real : '@$real';
    }
    if (userId != null) {
      return '';
    }
    return '${isGroup ? 'group' : 'ripple'}_${id.toString().padLeft(5, '0')}';
  }
}

class ContactProfile {
  const ContactProfile({
    required this.contact,
    required this.region,
    required this.bio,
    this.memberCount,
    required this.source,
    required this.addedAt,
  });
  final ContactSummary contact;
  final String region, bio, source;
  final DateTime addedAt;
  final int? memberCount;
}

/// Stable directory metadata, independent of message order, previews and unread.
/// Detailed profiles are generated only when requested.
class ContactDirectory {
  factory ContactDirectory(ChatEngine engine) {
    final liveContacts = [
      for (final c in engine.orderedConversations)
        ContactSummary(
          id: c.id,
          name: c.name,
          isGroup: c.isGroup,
          remark: c.remark,
        ),
    ];
    return ContactDirectory._(liveContacts);
  }
  factory ContactDirectory.fromEntries(List<ContactSummary> entries) {
    return ContactDirectory._(entries);
  }
  ContactDirectory._(
    List<ContactSummary> entries, {
    Set<int> deleted = const {},
  }) {
    _entries = List.unmodifiable(entries);
    friends = List.unmodifiable(
      _entries.where((c) => !c.isGroup && !deleted.contains(c.id)).toList()
        ..sort(ContactSummary.compare),
    );
    groups = List.unmodifiable(
      _entries.where((c) => c.isGroup && !deleted.contains(c.id)).toList()
        ..sort(ContactSummary.compare),
    );
  }
  late final List<ContactSummary> _entries;
  late final List<ContactSummary> friends, groups;

  ContactDirectory withNotes(Map<int, ContactNotes> notes) {
    final remarks = notes.entries.where(
      (e) => e.key >= 0 && e.key < _entries.length && e.value.remark.isNotEmpty,
    );
    final deleted = {
      for (final entry in notes.entries)
        if (entry.value.deleted) entry.key,
    };
    if (remarks.isEmpty && deleted.isEmpty) return this;
    final entries = [..._entries];
    for (final entry in remarks) {
      final original = _entries[entry.key];
      entries[entry.key] = ContactSummary(
        id: original.id,
        name: original.originalName,
        isGroup: original.isGroup,
        remark: entry.value.remark,
        userId: original.userId,
        publicHandle: original.publicHandle,
      );
    }
    return ContactDirectory._(entries, deleted: deleted);
  }

  ContactProfile profile(int id) {
    RangeError.checkValidIndex(id, _entries, 'id');
    return describe(_entries[id]);
  }

  static ContactProfile describe(ContactSummary c) {
    return ContactProfile(
      contact: c,
      region: '',
      bio: '',
      memberCount: null,
      source: '',
      addedAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class MyProfile {
  static const avatarId = 9;
  const MyProfile({this.name = '涟漪用户', this.region = '', this.bio = '很高兴认识你。'});
  final String name, region, bio;
  String get handle => 'ripple_me';
}

/// Group rows and exact scroll offsets are prepared once per filter change.
class ContactListEntry {
  const ContactListEntry.header(this.letter) : contact = null;
  const ContactListEntry.person(this.contact) : letter = null;
  final String? letter;
  final ContactSummary? contact;
  double get extent => contact == null ? 32 : 76;
}

class ContactListIndex {
  ContactListIndex(List<ContactSummary> contacts) {
    final entries = <ContactListEntry>[];
    final offsets = <String, double>{};
    var offset = 0.0;
    String? previous;
    for (final contact in contacts) {
      if (contact.initial != previous) {
        previous = contact.initial;
        offsets[previous] = offset;
        entries.add(ContactListEntry.header(previous));
        offset += entries.last.extent;
      }
      entries.add(ContactListEntry.person(contact));
      offset += entries.last.extent;
    }
    totalExtent = offset;
    rows = List.unmodifiable(entries);
    letterOffsets = Map.unmodifiable(offsets);
  }
  late final double totalExtent;
  late final List<ContactListEntry> rows;
  late final Map<String, double> letterOffsets;
}
