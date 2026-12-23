import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:im_core/im_core.dart';

import 'byte_range.dart';

/// 32-byte SHA-256 checksum value object matching `IMCore.ResourceChecksum`.
final class ResourceChecksum {
  factory ResourceChecksum.fromHex(String hex) {
    final normalized = hex.trim().toLowerCase();
    if (normalized.length != 64 || !RegExp(r'^[0-9a-f]{64}$').hasMatch(normalized)) {
      throw FormatException('Invalid 64-hex SHA-256 checksum: "$hex"');
    }
    final bytes = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      bytes[i] = int.parse(normalized.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return ResourceChecksum._(normalized, bytes);
  }

  factory ResourceChecksum.fromBytes(List<int> wireBytes) {
    if (wireBytes.length != 32) {
      throw ArgumentError.value(wireBytes.length, 'wireBytes.length', 'Must be 32 bytes');
    }
    final bytes = Uint8List.fromList(wireBytes);
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return ResourceChecksum._(buffer.toString(), bytes);
  }

  const ResourceChecksum._(this.hex, this._bytes);

  final String hex;
  final Uint8List _bytes;

  Uint8List get wireBytes => Uint8List.fromList(_bytes);

  static ResourceChecksum compute(List<int> data) =>
      ResourceChecksum.fromBytes(sha256.convert(data).bytes);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ResourceChecksum && other.hex == hex);

  @override
  int get hashCode => hex.hashCode;

  @override
  String toString() => hex;
}

/// Ordered 1 MiB SHA-256 block commitments matching Swift `IMCore.ResourceBlockManifest` byte-for-byte.
final class ResourceBlockManifest {
  factory ResourceBlockManifest({
    required int byteCount,
    required ResourceChecksum checksum,
    required List<ResourceChecksum> blockChecksums,
  }) {
    final expectedBlocks = ResourceBlockManifestConstants.expectedBlockCount(
      byteCount,
    );
    if (blockChecksums.length != expectedBlocks ||
        (blockChecksums.length == 1 && blockChecksums.first != checksum)) {
      throw ArgumentError('Invalid blockChecksums for byteCount=$byteCount');
    }

    final payload = BytesBuilder(copy: false);
    payload.add(utf8.encode(ResourceBlockManifestConstants.manifestDigestPrefix));
    final header = ByteData(16)
      ..setInt64(0, byteCount, Endian.big)
      ..setInt64(8, ResourceBlockManifestConstants.blockByteCount, Endian.big);
    payload.add(header.buffer.asUint8List());
    payload.add(checksum.wireBytes);
    for (final block in blockChecksums) {
      payload.add(block.wireBytes);
    }
    final digest = ResourceChecksum.compute(payload.takeBytes());

    return ResourceBlockManifest._(
      byteCount: byteCount,
      checksum: checksum,
      blockChecksums: List<ResourceChecksum>.unmodifiable(blockChecksums),
      digest: digest,
    );
  }

  const ResourceBlockManifest._({
    required this.byteCount,
    required this.checksum,
    required this.blockChecksums,
    required this.digest,
  });

  final int byteCount;
  final ResourceChecksum checksum;
  final List<ResourceChecksum> blockChecksums;
  final ResourceChecksum digest;

  int get blockSize => ResourceBlockManifestConstants.blockByteCount;

  bool containsWholeBlocks(ByteRange range) {
    return range.upperBound < byteCount &&
        range.lowerBound % blockSize == 0 &&
        (range.upperBound + 1 == byteCount ||
            (range.upperBound + 1) % blockSize == 0);
  }

  /// Verifies a whole-block byte slice against committed block SHA-256 digests.
  bool verifyWholeBlockSlice(ByteRange range, Uint8List data) {
    if (!containsWholeBlocks(range) || data.length != range.length) {
      return false;
    }
    var offset = 0;
    var blockIndex = range.lowerBound ~/ blockSize;
    while (offset < data.length) {
      final remaining = data.length - offset;
      final chunkLen = remaining < blockSize ? remaining : blockSize;
      final computed = ResourceChecksum.compute(
        Uint8List.sublistView(data, offset, offset + chunkLen),
      );
      if (computed != blockChecksums[blockIndex]) {
        return false;
      }
      offset += chunkLen;
      blockIndex++;
    }
    return true;
  }

  Map<String, Object?> toJson() {
    final hashes = BytesBuilder(copy: false);
    for (final block in blockChecksums) {
      hashes.add(block.wireBytes);
    }
    return <String, Object?>{
      'version': 1,
      'byteCount': byteCount,
      'checksum': checksum.hex,
      'hashes': base64Encode(hashes.takeBytes()),
      'digest': digest.hex,
    };
  }

  factory ResourceBlockManifest.fromJson(Map<String, Object?> json) {
    final version = json['version'];
    final byteCount = json['byteCount'];
    final checksumHex = json['checksum'];
    final hashesBase64 = json['hashes'];
    final digestHex = json['digest'];
    if (version != 1 ||
        byteCount is! int ||
        checksumHex is! String ||
        hashesBase64 is! String ||
        digestHex is! String) {
      throw const FormatException('Malformed ResourceBlockManifest JSON');
    }
    final rawHashes = base64Decode(hashesBase64);
    final expectedBlocks = ResourceBlockManifestConstants.expectedBlockCount(
      byteCount,
    );
    if (rawHashes.length != expectedBlocks * 32) {
      throw const FormatException('Block hash length mismatch');
    }
    final blocks = <ResourceChecksum>[
      for (var i = 0; i < rawHashes.length; i += 32)
        ResourceChecksum.fromBytes(rawHashes.sublist(i, i + 32)),
    ];
    final manifest = ResourceBlockManifest(
      byteCount: byteCount,
      checksum: ResourceChecksum.fromHex(checksumHex),
      blockChecksums: blocks,
    );
    if (manifest.digest != ResourceChecksum.fromHex(digestHex)) {
      throw const FormatException('ResourceBlockManifest digest mismatch');
    }
    return manifest;
  }
}

/// Incremental streaming hasher matching `IMCore.ResourceBlockHasher`.
final class ResourceBlockHasher {
  final BytesBuilder _fullBuffer = BytesBuilder(copy: false);
  final BytesBuilder _blockBuffer = BytesBuilder(copy: false);
  final List<ResourceChecksum> _blocks = <ResourceChecksum>[];
  int _byteCount = 0;

  void update(Uint8List chunk) {
    if (chunk.length >
        ResourceBlockManifestConstants.maximumByteCount - _byteCount) {
      throw RangeError('Stream exceeds maximum resource size (512 MiB)');
    }
    _fullBuffer.add(chunk);
    var start = 0;
    const width = ResourceBlockManifestConstants.blockByteCount;
    while (start < chunk.length) {
      final spaceInBlock = width - (_byteCount % width);
      final take = (chunk.length - start) < spaceInBlock
          ? (chunk.length - start)
          : spaceInBlock;
      _blockBuffer.add(Uint8List.sublistView(chunk, start, start + take));
      _byteCount += take;
      start += take;
      if (_byteCount % width == 0) {
        _blocks.add(ResourceChecksum.compute(_blockBuffer.takeBytes()));
      }
    }
  }

  ResourceBlockManifest finalize({ResourceChecksum? verifiedChecksum}) {
    final blocks = List<ResourceChecksum>.of(_blocks);
    if (_byteCount % ResourceBlockManifestConstants.blockByteCount != 0) {
      blocks.add(ResourceChecksum.compute(_blockBuffer.takeBytes()));
    }
    final checksum =
        verifiedChecksum ?? ResourceChecksum.compute(_fullBuffer.takeBytes());
    return ResourceBlockManifest(
      byteCount: _byteCount,
      checksum: checksum,
      blockChecksums: blocks,
    );
  }
}
