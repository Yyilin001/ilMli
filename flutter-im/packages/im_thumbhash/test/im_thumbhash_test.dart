import 'dart:typed_data';

import 'package:im_thumbhash/im_thumbhash.dart';
import 'package:test/test.dart';

void main() {
  test('encodes and decodes opaque landscape RGBA image with aspect ratio parity', () {
    const w = 40;
    const h = 30;
    final rgba = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        rgba[i] = x < w ~/ 2 ? 38 : 242;
        rgba[i + 1] = y < h ~/ 2 ? 115 : 166;
        rgba[i + 2] = 216;
        rgba[i + 3] = 255;
      }
    }

    final hash = ThumbHash.rgbaToThumbHash(w, h, rgba);
    expect(ThumbHash.isValidLength(hash.length), isTrue);

    final ratio = ThumbHash.thumbHashToApproximateAspectRatio(hash);
    expect(ratio, isNotNull);
    expect((ratio! - (w / h)).abs(), lessThan(0.25));

    final decoded = ThumbHash.thumbHashToRgba(hash);
    expect(decoded, isNotNull);
    expect(decoded!.width, greaterThan(decoded.height));
    expect(decoded.rgba.length, decoded.width * decoded.height * 4);

    final avg = ThumbHash.thumbHashToAverageRgba(hash);
    expect(avg, isNotNull);
    expect(avg!.a, closeTo(1.0, 0.01));
  });

  test('supports alpha channel and white-background compositing', () {
    const w = 24;
    const h = 24;
    final rgba = Uint8List(w * h * 4);
    for (var y = 6; y < 18; y++) {
      for (var x = 6; x < 18; x++) {
        final i = (y * w + x) * 4;
        rgba[i] = 220;
        rgba[i + 1] = 60;
        rgba[i + 2] = 80;
        rgba[i + 3] = 200;
      }
    }

    final alphaHash = ThumbHash.rgbaToThumbHash(w, h, rgba);
    final decodedAlpha = ThumbHash.thumbHashToRgba(alphaHash);
    expect(decodedAlpha, isNotNull);
    expect(ThumbHash.thumbHashToAverageRgba(alphaHash)!.a, lessThan(0.95));

    final opaqueRgba = ThumbHash.compositeOverWhite(rgba);
    final opaqueHash = ThumbHash.rgbaToThumbHash(w, h, opaqueRgba);
    expect(ThumbHash.thumbHashToAverageRgba(opaqueHash)!.a, closeTo(1.0, 0.01));
  });

  test('rejects invalid hash buffers safely without throwing', () {
    expect(ThumbHash.thumbHashToRgba(Uint8List(0)), isNull);
    expect(ThumbHash.thumbHashToRgba(Uint8List.fromList([1, 2, 3, 4])), isNull);
    expect(ThumbHash.thumbHashToRgba(Uint8List(65)), isNull);
  });
}
