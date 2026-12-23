import 'dart:convert';
import 'dart:typed_data';

import 'package:im_compression/im_compression.dart';
import 'package:test/test.dart';

void main() {
  test('round-trips RFC 1950 zlib frame payload', () {
    final original = Uint8List.fromList(
      utf8.encode('IMRealtime frame payload ' * 32),
    );
    final compressed = ZlibFrameCompression.compress(
      original,
      maximumInputBytes: 4096,
    );
    expect(compressed.length, lessThan(original.length));

    final restored = ZlibFrameCompression.decompress(
      compressed,
      maximumOutputBytes: 4096,
    );
    expect(restored, original);
  });

  test('enforces input limit, output limit, and 64x expansion bomb protection', () {
    final zeros = Uint8List(65536); // Highly compressible payload (> 200x)
    expect(
      () => ZlibFrameCompression.compress(zeros, maximumInputBytes: 1024),
      throwsA(
        isA<FrameCompressionException>().having(
          (e) => e.kind,
          'kind',
          FrameCompressionErrorKind.inputTooLarge,
        ),
      ),
    );

    final compressedBomb = ZlibFrameCompression.compress(
      zeros,
      maximumInputBytes: zeros.length,
    );

    expect(
      () => ZlibFrameCompression.decompress(
        compressedBomb,
        maximumOutputBytes: 1024,
      ),
      throwsA(
        isA<FrameCompressionException>().having(
          (e) => e.kind,
          'kind',
          FrameCompressionErrorKind.outputLimitExceeded,
        ),
      ),
    );

    expect(
      () => ZlibFrameCompression.decompress(
        compressedBomb,
        maximumOutputBytes: zeros.length * 2,
      ),
      throwsA(
        isA<FrameCompressionException>().having(
          (e) => e.kind,
          'kind',
          FrameCompressionErrorKind.expansionRatioExceeded,
        ),
      ),
    );
  });

  test('rejects empty and corrupted compressed payloads', () {
    expect(
      () => ZlibFrameCompression.decompress(
        Uint8List(0),
        maximumOutputBytes: 1024,
      ),
      throwsA(
        isA<FrameCompressionException>().having(
          (e) => e.kind,
          'kind',
          FrameCompressionErrorKind.invalidCompressedPayload,
        ),
      ),
    );

    expect(
      () => ZlibFrameCompression.decompress(
        Uint8List.fromList([0x01, 0x02, 0x03, 0x04]),
        maximumOutputBytes: 1024,
      ),
      throwsA(
        isA<FrameCompressionException>().having(
          (e) => e.kind,
          'kind',
          FrameCompressionErrorKind.invalidCompressedPayload,
        ),
      ),
    );
  });
}
