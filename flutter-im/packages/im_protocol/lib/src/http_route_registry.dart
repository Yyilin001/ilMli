/// Executable HTTP route contract mirrored from Swift `HTTPRouteRegistry.swift`.
enum HttpRouteKind {
  read,
  authorityRead,
  submission,
  recovery,
  authenticationProof,
  credentialRecovery,
  deviceSafety,
  pushIntent,
  byteTransfer,
  operatorOnly;

  bool get accountTransportAllowed => switch (this) {
    HttpRouteKind.read ||
    HttpRouteKind.authorityRead ||
    HttpRouteKind.submission ||
    HttpRouteKind.recovery ||
    HttpRouteKind.deviceSafety ||
    HttpRouteKind.pushIntent => true,
    HttpRouteKind.authenticationProof ||
    HttpRouteKind.credentialRecovery ||
    HttpRouteKind.byteTransfer ||
    HttpRouteKind.operatorOnly => false,
  };
}

final class HttpRoutePolicy {
  const HttpRoutePolicy(
    this.method,
    this.path,
    this.kind, {
    this.maximumResponseBytes = 1048576,
  });

  final String method;
  final String path;
  final HttpRouteKind kind;
  final int maximumResponseBytes;

  bool get permitsAutomaticReplay => false;
  bool get permitsSharedRead => kind == HttpRouteKind.read;
  bool get requiresAccountScope => kind.accountTransportAllowed;
}

abstract final class HttpRouteRegistry {
  static const List<HttpRoutePolicy> policies = <HttpRoutePolicy>[
    HttpRoutePolicy('GET', '/api/public-identities/resolve', HttpRouteKind.authorityRead, maximumResponseBytes: 8192),
    HttpRoutePolicy('POST', '/api/account-auth/password/register', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/account-auth/password/assertion', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/account-auth/password/change', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/account-auth/password/recovery-code', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/account-auth/password/recover', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/auth/passkey/challenge', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/auth/passkey/assert', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/device-credentials', HttpRouteKind.authenticationProof),
    HttpRoutePolicy('POST', '/api/device-credentials/refresh', HttpRouteKind.credentialRecovery),
    HttpRoutePolicy('POST', '/api/device-credentials/revoke', HttpRouteKind.credentialRecovery),
    HttpRoutePolicy('POST', '/api/device-credentials/cancel-registration', HttpRouteKind.credentialRecovery),
    HttpRoutePolicy('GET', '/api/devices', HttpRouteKind.read),
    HttpRoutePolicy('POST', '/api/devices/revoke-current', HttpRouteKind.deviceSafety),
    HttpRoutePolicy('GET', '/api/devices/revocation-baseline', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/devices/remote-revocations/submit', HttpRouteKind.deviceSafety, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/devices/remote-revocations/operations/recover', HttpRouteKind.deviceSafety, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/profile/me', HttpRouteKind.read),
    HttpRoutePolicy('PUT', '/api/profile/me', HttpRouteKind.submission),
    HttpRoutePolicy('POST', '/api/profile/me/operations/recover', HttpRouteKind.recovery),
    HttpRoutePolicy('POST', '/api/profile-presentations/batch', HttpRouteKind.authorityRead, maximumResponseBytes: 2097152),
    HttpRoutePolicy('GET', '/api/profile-presentations/contact-aliases/*', HttpRouteKind.read, maximumResponseBytes: 65536),
    HttpRoutePolicy('PUT', '/api/profile-presentations/contact-aliases/*', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/profile-presentations/groups/*/nickname', HttpRouteKind.read, maximumResponseBytes: 65536),
    HttpRoutePolicy('PUT', '/api/profile-presentations/groups/*/nickname', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/account-preferences/*/baseline', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/account-preferences/operations/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/account-preferences/operations/recover', HttpRouteKind.recovery, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/social/targets/*/baseline', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/social/operations/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/social/operations/recover', HttpRouteKind.recovery, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/direct-room-operations/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/direct-room-operations/operations/recover', HttpRouteKind.recovery, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/group-creation-operations/begin', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/group-creation-operations/append', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/group-creation-operations/finalize', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/group-creation-operations/operations/recover', HttpRouteKind.recovery, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/group-invites', HttpRouteKind.read),
    HttpRoutePolicy('POST', '/api/group-invites/preview', HttpRouteKind.authorityRead),
    HttpRoutePolicy('GET', '/api/group-join-requests', HttpRouteKind.read),
    HttpRoutePolicy('GET', '/api/rooms/*/invitation-operations/baseline', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/invitation-operations/admissions', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/invitation-operations/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/invitation-operations/operations/recover', HttpRouteKind.recovery, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/membership/admissions', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/membership/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/member-administration/admissions', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/member-administration/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/group-capability-operations/admissions', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/group-capability-operations/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/rooms/*/messages/*/pin-baseline', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/rooms/*/messages/*/moderation-baseline', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/message-moderation-operations/admissions', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/message-moderation-operations/submit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('GET', '/api/rooms/*/avatar', HttpRouteKind.authorityRead, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/avatar', HttpRouteKind.submission, maximumResponseBytes: 16384),
    HttpRoutePolicy('GET', '/api/me/favorites', HttpRouteKind.authorityRead, maximumResponseBytes: 16777216),
    HttpRoutePolicy('GET', '/api/me/favorites/*', HttpRouteKind.authorityRead, maximumResponseBytes: 262144),
    HttpRoutePolicy('PUT', '/api/me/favorites/*', HttpRouteKind.submission, maximumResponseBytes: 262144),
    HttpRoutePolicy('DELETE', '/api/me/favorites/*', HttpRouteKind.submission, maximumResponseBytes: 1024),
    HttpRoutePolicy('GET', '/api/me/stickers', HttpRouteKind.authorityRead, maximumResponseBytes: 16777216),
    HttpRoutePolicy('GET', '/api/me/stickers/*/content', HttpRouteKind.authorityRead, maximumResponseBytes: 10485760),
    HttpRoutePolicy('PUT', '/api/me/stickers/*', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('PATCH', '/api/me/stickers/*', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('DELETE', '/api/me/stickers/*', HttpRouteKind.submission, maximumResponseBytes: 1024),
    HttpRoutePolicy('POST', '/api/rooms/*/message-mutations/edit', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/message-mutations/withdraw', HttpRouteKind.submission, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/rooms/*/message-mutations/operations/recover', HttpRouteKind.recovery, maximumResponseBytes: 65536),
    HttpRoutePolicy('POST', '/api/forward-plans/submit', HttpRouteKind.submission),
    HttpRoutePolicy('POST', '/api/forward-plans/operations/recover', HttpRouteKind.recovery),
    HttpRoutePolicy('GET', '/api/resource-capabilities', HttpRouteKind.read),
    HttpRoutePolicy('POST', '/api/rooms/*/resources/query', HttpRouteKind.authorityRead, maximumResponseBytes: 524288),
    HttpRoutePolicy('POST', '/api/resource-uploads', HttpRouteKind.submission, maximumResponseBytes: 524288),
    HttpRoutePolicy('POST', '/api/resource-uploads/previews', HttpRouteKind.submission, maximumResponseBytes: 524288),
    HttpRoutePolicy('POST', '/api/resource-uploads/status', HttpRouteKind.recovery, maximumResponseBytes: 524288),
    HttpRoutePolicy('POST', '/api/resource-uploads/targets', HttpRouteKind.authorityRead, maximumResponseBytes: 524288),
    HttpRoutePolicy('POST', '/api/resource-uploads/finalize', HttpRouteKind.submission, maximumResponseBytes: 524288),
    HttpRoutePolicy('POST', '/api/resource-uploads/cancel', HttpRouteKind.recovery, maximumResponseBytes: 524288),
    HttpRoutePolicy('GET', '/api/resource-downloads/*', HttpRouteKind.authorityRead),
    HttpRoutePolicy('GET', '/api/resource-bytes/*', HttpRouteKind.byteTransfer),
    HttpRoutePolicy('PUT', '/api/resource-bytes/upload/*', HttpRouteKind.byteTransfer),
    HttpRoutePolicy('GET', '/api/resource-bytes/download/*', HttpRouteKind.byteTransfer),
    HttpRoutePolicy('PUT', '/api/push-endpoint', HttpRouteKind.pushIntent, maximumResponseBytes: 1024),
    HttpRoutePolicy('DELETE', '/api/push-endpoint', HttpRouteKind.pushIntent, maximumResponseBytes: 1024),
    HttpRoutePolicy('POST', '/api/push-notifications/resolve', HttpRouteKind.credentialRecovery, maximumResponseBytes: 16384),
  ];

  static HttpRoutePolicy? policy(String method, String path) {
    if (!path.startsWith('/')) {
      return null;
    }
    final parts = path.substring(1).split('/');
    if (parts.isEmpty) {
      return null;
    }
    final validPath = parts.every(
      (segment) =>
          segment.isNotEmpty &&
          segment != '.' &&
          segment != '..' &&
          !segment.contains(r'\'),
    );
    if (!validPath) {
      return null;
    }

    final normalizedMethod = method.toUpperCase();
    for (final candidate in policies) {
      if (candidate.method != normalizedMethod) {
        continue;
      }
      final pattern = candidate.path.substring(1).split('/');
      if (pattern.length != parts.length) {
        continue;
      }
      var matched = true;
      for (var i = 0; i < pattern.length; i++) {
        if (pattern[i] != '*' && pattern[i] != parts[i]) {
          matched = false;
          break;
        }
      }
      if (matched) {
        return candidate;
      }
    }
    return null;
  }
}
