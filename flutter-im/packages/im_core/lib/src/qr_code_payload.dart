import 'identifiers.dart';

/// Unified client QR code & deep-link payload aligned with `IMQRCodeSupport.swift`.
sealed class ImQrCodePayload {
  const ImQrCodePayload();

  /// Builds `iim://add-friend?handle=<canonical>` for personal contact cards.
  static Uri? addFriendUri(String handle) {
    final canonical = PublicHandle.tryParse(handle.trim());
    if (canonical == null) {
      return null;
    }
    return Uri(
      scheme: 'iim',
      host: 'add-friend',
      queryParameters: <String, String>{'handle': canonical.rawValue},
    );
  }

  /// Builds `iim://group-invite?token=<43-char-secret>` for group invite QR codes.
  static Uri groupInviteUri(GroupInviteSecret secret) {
    return Uri(
      scheme: 'iim',
      host: 'group-invite',
      queryParameters: <String, String>{'token': secret.rawValue},
    );
  }

  /// Parses an incoming deep link or scanned QR string.
  static ImQrCodePayload? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.scheme.toLowerCase() == 'iim') {
      final host = uri.host.toLowerCase();
      if (host == 'add-friend' || host == 'user') {
        final handleParam = uri.queryParameters['handle'];
        if (handleParam != null) {
          final canonical = PublicHandle.tryParse(handleParam);
          if (canonical != null) {
            return AddFriendQrPayload(canonical.rawValue);
          }
        }
        final pathCandidate = uri.path.replaceAll(RegExp(r'^/+|/+$'), '');
        if (pathCandidate.isNotEmpty) {
          final canonical = PublicHandle.tryParse(pathCandidate);
          if (canonical != null) {
            return AddFriendQrPayload(canonical.rawValue);
          }
        }
        return null;
      }

      if (host == 'group-invite') {
        final token = uri.queryParameters['token'];
        if (token != null && GroupInviteSecret.tryParse(token) != null) {
          return GroupInviteQrPayload(trimmed);
        }
        return null;
      }
    }

    if (GroupInviteSecret.tryParse(trimmed) != null) {
      return GroupInviteQrPayload(trimmed);
    }

    return null;
  }
}

final class AddFriendQrPayload extends ImQrCodePayload {
  const AddFriendQrPayload(this.handle);

  final String handle;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AddFriendQrPayload && other.handle == handle);

  @override
  int get hashCode => handle.hashCode;
}

final class GroupInviteQrPayload extends ImQrCodePayload {
  const GroupInviteQrPayload(this.rawValue);

  final String rawValue;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupInviteQrPayload && other.rawValue == rawValue);

  @override
  int get hashCode => rawValue.hashCode;
}
