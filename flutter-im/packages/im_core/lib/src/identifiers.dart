import 'dart:convert';

/// Validation error thrown when constructing public identity or handle values.
enum PublicIdentityValidationError {
  invalidHandle,
  invalidDisplayName,
}

class PublicIdentityValidationException implements Exception {
  const PublicIdentityValidationException(this.error, [this.message]);

  final PublicIdentityValidationError error;
  final String? message;

  @override
  String toString() =>
      'PublicIdentityValidationException($error${message == null ? '' : ': $message'})';
}

/// Validation error thrown when constructing group invitation values.
enum GroupInvitationValidationError {
  invalidSecret,
  invalidLink,
}

class GroupInvitationValidationException implements Exception {
  const GroupInvitationValidationException(this.error, [this.message]);

  final GroupInvitationValidationError error;
  final String? message;

  @override
  String toString() =>
      'GroupInvitationValidationException($error${message == null ? '' : ': $message'})';
}

/// Server-controlled presentation category for an account (never a credential).
enum AccountKind {
  regular('regular'),
  system('system'),
  customerSupport('customer_support');

  const AccountKind(this.wireValue);

  final String wireValue;

  static AccountKind? fromWireValue(String value) {
    for (final kind in AccountKind.values) {
      if (kind.wireValue == value) {
        return kind;
      }
    }
    return null;
  }
}

/// Strongly typed canonical RFC 4122 UUID identifier base.
abstract class _TypedUuid {
  _TypedUuid(String rawValue) : rawValue = _normalizeUuid(rawValue);

  final String rawValue;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String _normalizeUuid(String value) {
    final trimmed = value.trim();
    if (!_uuidPattern.hasMatch(trimmed)) {
      throw FormatException('Invalid UUID identifier: "$value"');
    }
    return trimmed.toLowerCase();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other.runtimeType == runtimeType &&
          other is _TypedUuid &&
          other.rawValue == rawValue);

  @override
  int get hashCode => Object.hash(runtimeType, rawValue);

  @override
  String toString() => rawValue;
}

final class UserId extends _TypedUuid {
  UserId(super.rawValue);
}

final class RoomId extends _TypedUuid {
  RoomId(super.rawValue);
}

final class MessageId extends _TypedUuid {
  MessageId(super.rawValue);
}

final class MediaId extends _TypedUuid {
  MediaId(super.rawValue);
}

final class GroupInviteId extends _TypedUuid {
  GroupInviteId(super.rawValue);
}

final class CallId extends _TypedUuid {
  CallId(super.rawValue);
}

final class DeviceId extends _TypedUuid {
  DeviceId(super.rawValue);
}

/// User-selected public handle separated from password login credentials.
///
/// Matches Swift `IMCore.PublicHandle`: strips at most one leading `@`,
/// lowercases, and requires 3..32 ASCII `[a-z0-9_]` characters (without
/// trimming surrounding whitespace).
final class PublicHandle {
  factory PublicHandle(String value) {
    final withoutPrefix = value.startsWith('@') ? value.substring(1) : value;
    final canonical = withoutPrefix.toLowerCase();
    final units = canonical.codeUnits;
    final isValidLength = units.length >= 3 && units.length <= 32;
    final isValidChars = units.every(
      (code) =>
          (code >= 48 && code <= 57) || // 0-9
          (code >= 97 && code <= 122) || // a-z
          code == 95, // _
    );
    if (!isValidLength || !isValidChars) {
      throw const PublicIdentityValidationException(
        PublicIdentityValidationError.invalidHandle,
        'Handle must be 3..32 ASCII lowercase letters, digits, or underscores.',
      );
    }
    return PublicHandle._(canonical);
  }

  const PublicHandle._(this.rawValue);

  /// Canonical lowercase handle without `@`.
  final String rawValue;

  /// Display representation prefixed with `@`.
  String get displayHandle => '@$rawValue';

  static PublicHandle? tryParse(String value) {
    try {
      return PublicHandle(value);
    } on PublicIdentityValidationException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PublicHandle && other.rawValue == rawValue);

  @override
  int get hashCode => rawValue.hashCode;

  @override
  String toString() => displayHandle;
}

/// Public identity facts allowed outside the authentication boundary.
final class PublicIdentity {
  factory PublicIdentity({
    required UserId userId,
    required PublicHandle handle,
    required String displayName,
    AccountKind accountKind = AccountKind.regular,
  }) {
    final normalized = displayName.trim();
    final utf8Length = utf8.encode(normalized).length;
    final hasInvalidRune = normalized.runes.any((rune) {
      final isControl = rune < 0x20 || (rune >= 0x7F && rune <= 0x9F);
      final isDisallowedWhitespace =
          rune == 0x09 ||
          rune == 0x0A ||
          rune == 0x0B ||
          rune == 0x0C ||
          rune == 0x0D ||
          rune == 0x85 ||
          rune == 0xA0 ||
          rune == 0x1680 ||
          (rune >= 0x2000 && rune <= 0x200A) ||
          rune == 0x2028 ||
          rune == 0x2029 ||
          rune == 0x202F ||
          rune == 0x205F ||
          rune == 0x3000;
      return isControl || isDisallowedWhitespace;
    });

    if (normalized.isEmpty || utf8Length > 80 || hasInvalidRune) {
      throw const PublicIdentityValidationException(
        PublicIdentityValidationError.invalidDisplayName,
        'Display name must be 1..80 UTF-8 bytes without control or non-space whitespace.',
      );
    }

    return PublicIdentity._(
      userId: userId,
      handle: handle,
      displayName: normalized,
      accountKind: accountKind,
    );
  }

  const PublicIdentity._({
    required this.userId,
    required this.handle,
    required this.displayName,
    required this.accountKind,
  });

  final UserId userId;
  final PublicHandle handle;
  final String displayName;
  final AccountKind accountKind;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PublicIdentity &&
          other.userId == userId &&
          other.handle == handle &&
          other.displayName == displayName &&
          other.accountKind == accountKind);

  @override
  int get hashCode => Object.hash(userId, handle, displayName, accountKind);
}

/// Sensitive 43-byte bearer secret carried in group invitation links/QRs.
///
/// Matches Swift `IMCore.GroupInviteSecret`: exact 43 ASCII bytes in
/// `[A-Za-z0-9_-]` with redacted `toString()`.
final class GroupInviteSecret {
  factory GroupInviteSecret(String rawValue) {
    final bytes = utf8.encode(rawValue);
    final isValid =
        bytes.length == 43 &&
        bytes.every(
          (b) =>
              (b >= 0x41 && b <= 0x5A) || // A-Z
              (b >= 0x61 && b <= 0x7A) || // a-z
              (b >= 0x30 && b <= 0x39) || // 0-9
              b == 0x2D || // -
              b == 0x5F, // _
        );
    if (!isValid) {
      throw const GroupInvitationValidationException(
        GroupInvitationValidationError.invalidSecret,
        'Group invite secret must be exactly 43 ASCII [A-Za-z0-9_-] bytes.',
      );
    }
    return GroupInviteSecret._(rawValue);
  }

  const GroupInviteSecret._(this.rawValue);

  final String rawValue;

  static GroupInviteSecret? tryParse(String value) {
    try {
      return GroupInviteSecret(value);
    } on GroupInvitationValidationException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupInviteSecret && other.rawValue == rawValue);

  @override
  int get hashCode => rawValue.hashCode;

  @override
  String toString() => '<redacted-group-invite-secret>';
}
