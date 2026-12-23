import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:im_core/im_core.dart';

/// Deterministic SHA-256 fingerprints matching Swift `SendMessageFingerprint` (v3)
/// and `OperationFingerprint` (v1) byte-for-byte.
abstract final class SendMessageFingerprints {
  static const int domainVersion = 3;
  static const int operationVersion = 1;

  /// Computes domain v3 fingerprint for a direct/group text or media message send.
  static Uint8List computeDomainDigest({
    required RoomId roomId,
    required UserId senderUserId,
    required String clientMessageId,
    required String text,
    List<MediaId> mediaIds = const <MediaId>[],
    List<UserId> mentionUserIds = const <UserId>[],
    bool mentionEveryone = false,
    MessageId? replyToMessageId,
  }) {
    final enc = _CanonicalSha256Encoder()
      ..string('im.send-message')
      ..uint64(domainVersion)
      ..string(roomId.rawValue.toUpperCase())
      ..string(senderUserId.rawValue.toUpperCase())
      ..string(clientMessageId.toUpperCase())
      ..string(text)
      ..uint64(mediaIds.length);
    for (final media in mediaIds) {
      enc.string(media.rawValue.toUpperCase());
    }
    final totalMentions = mentionUserIds.length + (mentionEveryone ? 1 : 0);
    enc.uint64(totalMentions);
    for (final uid in mentionUserIds) {
      enc
        ..tag(1)
        ..string(uid.rawValue.toUpperCase());
    }
    if (mentionEveryone) {
      enc.tag(2);
    }
    enc.uint64(0); // entities count
    enc.optionalString(replyToMessageId?.rawValue.toUpperCase());
    enc.tag(0); // forwardedFrom = nil
    // callRecord = nil (omitted when absent in Swift SendMessageFingerprint)
    return enc.finalize();
  }

  /// Computes public v1 `OperationFingerprint` over domain digest + deadline + storageKey.
  static Uint8List computeOperationDigest({
    required RoomId roomId,
    required UserId senderUserId,
    required String clientMessageId,
    required Uint8List domainDigest,
    required int firstSubmissionDeadlineMs,
  }) {
    final storageKey =
        '${senderUserId.rawValue.toUpperCase()}/room/${roomId.rawValue.toUpperCase()}/sendMessage/${clientMessageId.toUpperCase()}';
    final enc = _CanonicalSha256Encoder()
      ..string('im.operation')
      ..uint64(operationVersion)
      ..string('sendMessage')
      ..string('domainFingerprint')
      ..tag(4)
      ..bytes(domainDigest)
      ..string('domainFingerprintVersion')
      ..tag(2)
      ..uint64(domainVersion)
      ..string('firstSubmissionDeadline')
      ..tag(2)
      ..uint64(firstSubmissionDeadlineMs)
      ..string('identity')
      ..tag(1)
      ..string(storageKey);
    return enc.finalize();
  }
}

final class _CanonicalSha256Encoder {
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  void tag(int byte) => _buffer.addByte(byte & 0xFF);

  void uint64(int value) {
    final bd = ByteData(8)..setUint64(0, value, Endian.big);
    _buffer.add(bd.buffer.asUint8List());
  }

  void string(String value) {
    final encoded = utf8.encode(value);
    uint64(encoded.length);
    _buffer.add(encoded);
  }

  void bytes(Uint8List value) {
    uint64(value.length);
    _buffer.add(value);
  }

  void optionalString(String? value) {
    if (value == null) {
      tag(0);
    } else {
      tag(1);
      string(value);
    }
  }

  Uint8List finalize() => Uint8List.fromList(sha256.convert(_buffer.takeBytes()).bytes);
}
