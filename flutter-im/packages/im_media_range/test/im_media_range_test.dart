import 'dart:typed_data';

import 'package:im_core/im_core.dart';
import 'package:im_media_range/im_media_range.dart';
import 'package:test/test.dart';

void main() {
  group('ByteRange & RangeCoalescer', () {
    test('coalesces overlapping and adjacent ranges and computes missing gaps', () {
      final coalesced = RangeCoalescer.coalesce([
        ByteRange(200, 300),
        ByteRange(0, 99),
        ByteRange(100, 150),
      ]);
      expect(coalesced, [ByteRange(0, 150), ByteRange(200, 300)]);

      final missing = RangeCoalescer.missingRanges(
        ByteRange(0, 399),
        coalesced,
      );
      expect(missing, [ByteRange(151, 199), ByteRange(301, 399)]);
    });

    test('aligns ranges to 1 MiB block boundaries', () {
      const total = 2 * ResourceBlockManifestConstants.blockByteCount + 500;
      final aligned = ByteRange(10, 5000).alignToBlocks(
        blockSize: ResourceBlockManifestConstants.blockByteCount,
        totalBytes: total,
      );
      expect(aligned, ByteRange(0, ResourceBlockManifestConstants.blockByteCount - 1));
    });
  });

  group('ResourceBlockManifest & ResourceBlockHasher', () {
    test('streams multi-block data, round-trips JSON, and verifies slices', () {
      const total = ResourceBlockManifestConstants.blockByteCount + 128;
      final data = Uint8List(total);
      for (var i = 0; i < total; i++) {
        data[i] = i & 0xFF;
      }

      final hasher = ResourceBlockHasher();
      // Feed in irregular chunk sizes to ensure independence from transport chunking.
      hasher.update(Uint8List.sublistView(data, 0, 500000));
      hasher.update(Uint8List.sublistView(data, 500000));
      final manifest = hasher.finalize();

      expect(manifest.blockChecksums, hasLength(2));
      expect(manifest.verifyWholeBlockSlice(ByteRange(0, total - 1), data), isTrue);

      final block0Range = ByteRange(
        0,
        ResourceBlockManifestConstants.blockByteCount - 1,
      );
      expect(
        manifest.verifyWholeBlockSlice(
          block0Range,
          Uint8List.sublistView(data, 0, ResourceBlockManifestConstants.blockByteCount),
        ),
        isTrue,
      );

      final corrupted = Uint8List.fromList(
        Uint8List.sublistView(data, 0, ResourceBlockManifestConstants.blockByteCount),
      );
      corrupted[42] ^= 0xFF;
      expect(manifest.verifyWholeBlockSlice(block0Range, corrupted), isFalse);

      final restored = ResourceBlockManifest.fromJson(manifest.toJson());
      expect(restored.digest, manifest.digest);
      expect(restored.blockChecksums, manifest.blockChecksums);
    });
  });
}
