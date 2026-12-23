import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// RFC 4122 16-byte big-endian UUID codec matching `Protocol/im_realtime/realtime.proto`.
abstract final class UuidBytesCodec {
  static final Random _secureRandom = Random.secure();

  /// Generates a random RFC 4122 version 4 UUID string (lowercase canonical).
  static String generateV4() {
    final bytes = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      bytes[i] = _secureRandom.nextInt(256);
    }
    bytes[6] = (bytes[6] & 0x0F) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3F) | 0x80; // RFC 4122 variant
    return decode(bytes);
  }

  /// Encodes a canonical UUID string into 16 raw big-endian bytes.
  static Uint8List encode(String uuid) {
    final hex = uuid.trim().replaceAll('-', '').toLowerCase();
    if (hex.length != 32 || !RegExp(r'^[0-9a-f]{32}$').hasMatch(hex)) {
      throw FormatException('Invalid UUID string: "$uuid"');
    }
    final bytes = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return bytes;
  }

  /// Decodes 16 raw big-endian bytes into a lowercase canonical UUID string.
  static String decode(List<int> bytes) {
    if (bytes.length != 16) {
      throw ArgumentError.value(bytes.length, 'bytes.length', 'Must be 16 bytes');
    }
    final hex = StringBuffer();
    for (var i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) {
        hex.write('-');
      }
      hex.write((bytes[i] & 0xFF).toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString();
  }
}

/// Purpose-scoped registration cancellation proof matching `IMCore.DeviceRegistrationCancellationProof`.
final class DeviceRegistrationCancellationProof {
  factory DeviceRegistrationCancellationProof(String rawValue) {
    if (!rawValue.startsWith(prefix)) {
      throw const FormatException('Missing im-cancel-registration-v1. prefix');
    }
    final suffix = rawValue.substring(prefix.length);
    if (suffix.length != 43 ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(suffix)) {
      throw const FormatException('Invalid 256-bit Base64URL cancellation proof');
    }
    return DeviceRegistrationCancellationProof._(rawValue);
  }

  const DeviceRegistrationCancellationProof._(this.rawValue);

  static const String prefix = 'im-cancel-registration-v1.';

  final String rawValue;

  static DeviceRegistrationCancellationProof generate() {
    final random = Random.secure();
    final bytes = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      bytes[i] = random.nextInt(256);
    }
    final suffix = base64UrlEncode(bytes).replaceAll('=', '');
    return DeviceRegistrationCancellationProof('$prefix$suffix');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeviceRegistrationCancellationProof &&
          other.rawValue == rawValue);

  @override
  int get hashCode => rawValue.hashCode;

  @override
  String toString() => 'DeviceRegistrationCancellationProof(<redacted>)';
}
