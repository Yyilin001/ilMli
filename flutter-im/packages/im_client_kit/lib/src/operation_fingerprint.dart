import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:im_core/im_core.dart';

/// Mirrors Swift `IMCore.OperationFingerprint` (`im.operation`, version=1,
/// big-endian length-prefixed UTF-8 fields sorted lexicographically by name).
final class ImOperationFingerprint {
  const ImOperationFingerprint({required this.digest, this.version = 1});

  static const int currentVersion = 1;

  final int version;
  final Uint8List digest;

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'digest': base64Encode(digest),
  };

  factory ImOperationFingerprint.compute({
    required String kind,
    required List<ImFingerprintField> fields,
  }) {
    final sorted = List<ImFingerprintField>.from(fields)
      ..sort((a, b) => _compareUtf8(a.name, b.name));
    final buf = BytesBuilder(copy: false);
    _writeString(buf, 'im.operation');
    _writeUint64(buf, currentVersion);
    _writeString(buf, kind);
    for (final field in sorted) {
      _writeString(buf, field.name);
      field.writeTo(buf);
    }
    final hash = sha256.convert(buf.takeBytes());
    return ImOperationFingerprint(digest: Uint8List.fromList(hash.bytes));
  }

  static int _compareUtf8(String a, String b) {
    final ab = utf8.encode(a);
    final bb = utf8.encode(b);
    final len = ab.length < bb.length ? ab.length : bb.length;
    for (var i = 0; i < len; i++) {
      if (ab[i] != bb[i]) return ab[i] - bb[i];
    }
    return ab.length - bb.length;
  }

  static void _writeTag(BytesBuilder buf, int tag) => buf.addByte(tag & 0xff);

  static void _writeUint64(BytesBuilder buf, int value) {
    final bd = ByteData(8)..setUint64(0, value, Endian.big);
    buf.add(bd.buffer.asUint8List());
  }

  static void _writeString(BytesBuilder buf, String value) {
    final bytes = utf8.encode(value);
    _writeUint64(buf, bytes.length);
    buf.add(bytes);
  }

  static void _writeBytes(BytesBuilder buf, Uint8List bytes) {
    _writeUint64(buf, bytes.length);
    buf.add(bytes);
  }
}

sealed class ImFingerprintField {
  const ImFingerprintField(this.name);
  final String name;
  void writeTo(BytesBuilder buf);

  factory ImFingerprintField.text(String name, String value) =
      _TextFingerprintField;
  factory ImFingerprintField.unsigned(String name, int value) =
      _UnsignedFingerprintField;
  factory ImFingerprintField.bytes(String name, Uint8List value) =
      _BytesFingerprintField;
  factory ImFingerprintField.orderedText(String name, List<String> values) =
      _OrderedTextFingerprintField;
}

final class _TextFingerprintField extends ImFingerprintField {
  const _TextFingerprintField(super.name, this.value);
  final String value;
  @override
  void writeTo(BytesBuilder buf) {
    ImOperationFingerprint._writeTag(buf, 1);
    ImOperationFingerprint._writeString(buf, value);
  }
}

final class _UnsignedFingerprintField extends ImFingerprintField {
  const _UnsignedFingerprintField(super.name, this.value);
  final int value;
  @override
  void writeTo(BytesBuilder buf) {
    ImOperationFingerprint._writeTag(buf, 2);
    ImOperationFingerprint._writeUint64(buf, value);
  }
}

final class _BytesFingerprintField extends ImFingerprintField {
  const _BytesFingerprintField(super.name, this.value);
  final Uint8List value;
  @override
  void writeTo(BytesBuilder buf) {
    ImOperationFingerprint._writeTag(buf, 4);
    ImOperationFingerprint._writeBytes(buf, value);
  }
}

final class _OrderedTextFingerprintField extends ImFingerprintField {
  const _OrderedTextFingerprintField(super.name, this.values);
  final List<String> values;
  @override
  void writeTo(BytesBuilder buf) {
    ImOperationFingerprint._writeTag(buf, 6);
    ImOperationFingerprint._writeUint64(buf, values.length);
    for (final v in values) {
      ImOperationFingerprint._writeString(buf, v);
    }
  }
}

/// JSON encoding helpers matching Swift `OperationIdentity` / `OperationScope` / `OperationReference`.
abstract final class ImOperationIdentityJson {
  static Map<String, Object?> account({
    required UserId accountId,
    required String kind,
    required String operationId,
  }) {
    final accUpper = accountId.rawValue.toUpperCase();
    final opUpper = operationId.toUpperCase();
    return <String, Object?>{
      'accountID': <String, Object?>{'rawValue': accUpper},
      'scope': <String, Object?>{
        'account': <String, Object?>{
          '_0': <String, Object?>{'rawValue': accUpper},
        },
      },
      'operation': <String, Object?>{
        kind: <String, Object?>{
          '_0': <String, Object?>{'rawValue': opUpper},
        },
      },
    };
  }

  static Map<String, Object?> userPair({
    required UserId actorUserId,
    required UserId targetUserId,
    required String kind,
    required String operationId,
  }) {
    final actorUpper = actorUserId.rawValue.toUpperCase();
    final targetUpper = targetUserId.rawValue.toUpperCase();
    final opUpper = operationId.toUpperCase();
    return <String, Object?>{
      'accountID': <String, Object?>{'rawValue': actorUpper},
      'scope': <String, Object?>{
        'userPair': <String, Object?>{
          '_0': <String, Object?>{'rawValue': actorUpper},
          '_1': <String, Object?>{'rawValue': targetUpper},
        },
      },
      'operation': <String, Object?>{
        kind: <String, Object?>{
          '_0': <String, Object?>{'rawValue': opUpper},
        },
      },
    };
  }

  static String accountStorageKey({
    required UserId accountId,
    required String kind,
    required String operationId,
  }) {
    final accUpper = accountId.rawValue.toUpperCase();
    final opUpper = operationId.toUpperCase();
    return '$accUpper/account/$accUpper/$kind/$opUpper';
  }
}
