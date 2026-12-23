import 'dart:math' as math;
import 'dart:typed_data';

final class ThumbHashImage {
  const ThumbHashImage({
    required this.width,
    required this.height,
    required this.rgba,
  });

  final int width;
  final int height;
  final Uint8List rgba;
}

final class ThumbHashRgba {
  const ThumbHashRgba(this.r, this.g, this.b, this.a);

  final double r;
  final double g;
  final double b;
  final double a;
}

/// Pure Dart implementation of Evan Wallace's ThumbHash algorithm
/// (exact mathematical parity with `SwiftThumbHash`).
abstract final class ThumbHash {
  static const int minByteLength = 5;
  static const int maxByteLength = 64;

  static bool isValidLength(int byteCount) =>
      byteCount >= minByteLength && byteCount <= maxByteLength;

  /// Composites straight RGBA onto a solid white background so transparent PNGs
  /// match server poster JPEGs without alpha-to-white flashes.
  static Uint8List compositeOverWhite(Uint8List rgba) {
    if (rgba.length % 4 != 0) {
      throw ArgumentError.value(rgba.length, 'rgba.length', 'Must be a multiple of 4');
    }
    final out = Uint8List(rgba.length);
    for (var i = 0; i < rgba.length; i += 4) {
      final a = rgba[i + 3] / 255.0;
      final inv = 1.0 - a;
      out[i] = (rgba[i] * a + 255.0 * inv).round().clamp(0, 255);
      out[i + 1] = (rgba[i + 1] * a + 255.0 * inv).round().clamp(0, 255);
      out[i + 2] = (rgba[i + 2] * a + 255.0 * inv).round().clamp(0, 255);
      out[i + 3] = 255;
    }
    return out;
  }

  /// Encodes an RGBA image (`width <= 100`, `height <= 100`) to a ~21–35 byte ThumbHash.
  static Uint8List rgbaToThumbHash(int w, int h, Uint8List rgba) {
    if (w <= 0 || h <= 0 || w > 100 || h > 100) {
      throw RangeError('ThumbHash input dimensions must be within 1..100 (got ${w}x$h)');
    }
    if (rgba.length != w * h * 4) {
      throw ArgumentError('RGBA buffer length ${rgba.length} != ${w * h * 4}');
    }

    var avgR = 0.0;
    var avgG = 0.0;
    var avgB = 0.0;
    var avgA = 0.0;

    for (var i = 0, j = 0; i < w * h; i++, j += 4) {
      final alpha = rgba[j + 3] / 255.0;
      avgR += alpha / 255.0 * rgba[j];
      avgG += alpha / 255.0 * rgba[j + 1];
      avgB += alpha / 255.0 * rgba[j + 2];
      avgA += alpha;
    }

    if (avgA > 0) {
      avgR /= avgA;
      avgG /= avgA;
      avgB /= avgA;
    }

    final hasAlpha = avgA < w * h;
    final lLimit = hasAlpha ? 5 : 7;
    final lx = math.max(1, ((lLimit * w) / math.max(w, h)).round());
    final ly = math.max(1, ((lLimit * h) / math.max(w, h)).round());

    final l = Float64List(w * h);
    final p = Float64List(w * h);
    final q = Float64List(w * h);
    final a = Float64List(w * h);

    for (var i = 0, j = 0; i < w * h; i++, j += 4) {
      final alpha = rgba[j + 3] / 255.0;
      final r = avgR * (1.0 - alpha) + alpha / 255.0 * rgba[j];
      final g = avgG * (1.0 - alpha) + alpha / 255.0 * rgba[j + 1];
      final b = avgB * (1.0 - alpha) + alpha / 255.0 * rgba[j + 2];
      l[i] = (r + g + b) / 3.0;
      p[i] = (r + g) / 2.0 - b;
      q[i] = r - g;
      a[i] = alpha;
    }

    (double, List<double>, double) encodeChannel(
      Float64List channel,
      int nx,
      int ny,
    ) {
      var dc = 0.0;
      final ac = <double>[];
      var scale = 0.0;
      final fx = Float64List(w);

      for (var cy = 0; cy < ny; cy++) {
        var cx = 0;
        while (cx * ny < nx * (ny - cy)) {
          var f = 0.0;
          for (var x = 0; x < w; x++) {
            fx[x] = math.cos(math.pi / w * cx * (x + 0.5));
          }
          for (var y = 0; y < h; y++) {
            final fy = math.cos(math.pi / h * cy * (y + 0.5));
            for (var x = 0; x < w; x++) {
              f += channel[x + y * w] * fx[x] * fy;
            }
          }
          f /= w * h;
          if (cx > 0 || cy > 0) {
            ac.add(f);
            scale = math.max(scale, f.abs());
          } else {
            dc = f;
          }
          cx++;
        }
      }
      if (scale > 0) {
        for (var i = 0; i < ac.length; i++) {
          ac[i] = 0.5 + 0.5 / scale * ac[i];
        }
      }
      return (dc, ac, scale);
    }

    final (lDc, lAc, lScale) = encodeChannel(l, math.max(3, lx), math.max(3, ly));
    final (pDc, pAc, pScale) = encodeChannel(p, 3, 3);
    final (qDc, qAc, qScale) = encodeChannel(q, 3, 3);
    final (aDc, aAc, aScale) = hasAlpha
        ? encodeChannel(a, 5, 5)
        : (1.0, const <double>[], 1.0);

    final isLandscape = w > h;
    final header24 =
        (63.0 * lDc).round() |
        ((31.5 + 31.5 * pDc).round() << 6) |
        ((31.5 + 31.5 * qDc).round() << 12) |
        ((31.0 * lScale).round() << 18) |
        (hasAlpha ? (1 << 23) : 0);
    final header16 =
        (isLandscape ? ly : lx) |
        ((63.0 * pScale).round() << 3) |
        ((63.0 * qScale).round() << 9) |
        (isLandscape ? (1 << 15) : 0);

    final acStart = hasAlpha ? 6 : 5;
    final acCount = lAc.length + pAc.length + qAc.length + (hasAlpha ? aAc.length : 0);
    final hash = Uint8List(acStart + ((acCount + 1) >> 1));

    hash[0] = header24 & 0xFF;
    hash[1] = (header24 >> 8) & 0xFF;
    hash[2] = (header24 >> 16) & 0xFF;
    hash[3] = header16 & 0xFF;
    hash[4] = (header16 >> 8) & 0xFF;
    if (hasAlpha) {
      hash[5] = (15.0 * aDc).round() | ((15.0 * aScale).round() << 4);
    }

    var acIndex = 0;
    void writeAc(List<double> values) {
      for (final f in values) {
        final nibble = (15.0 * f).round().clamp(0, 15);
        hash[acStart + (acIndex >> 1)] |= nibble << ((acIndex & 1) << 2);
        acIndex++;
      }
    }

    writeAc(lAc);
    writeAc(pAc);
    writeAc(qAc);
    if (hasAlpha) {
      writeAc(aAc);
    }

    return hash;
  }

  /// Decodes a ThumbHash back into an RGBA pixel buffer (typically ~32×32).
  static ThumbHashImage? thumbHashToRgba(Uint8List hash) {
    if (!isValidLength(hash.length)) {
      return null;
    }

    final header24 = hash[0] | (hash[1] << 8) | (hash[2] << 16);
    final header16 = hash[3] | (hash[4] << 8);
    final lDc = (header24 & 63) / 63.0;
    final pDc = ((header24 >> 6) & 63) / 31.5 - 1.0;
    final qDc = ((header24 >> 12) & 63) / 31.5 - 1.0;
    final lScale = ((header24 >> 18) & 31) / 31.0;
    final hasAlpha = (header24 >> 23) != 0;
    final pScale = ((header16 >> 3) & 63) / 63.0;
    final qScale = ((header16 >> 9) & 63) / 63.0;
    final isLandscape = (header16 >> 15) != 0;
    final lx = math.max(3, isLandscape ? (hasAlpha ? 5 : 7) : header16 & 7);
    final ly = math.max(3, isLandscape ? header16 & 7 : (hasAlpha ? 5 : 7));

    if (hasAlpha && hash.length < 6) {
      return null;
    }
    final aDc = hasAlpha ? (hash[5] & 15) / 15.0 : 1.0;
    final aScale = hasAlpha ? ((hash[5] >> 4) & 15) / 15.0 : 1.0;

    final acStart = hasAlpha ? 6 : 5;
    var acIndex = 0;

    List<double>? decodeChannel(int nx, int ny, double scale) {
      final ac = <double>[];
      for (var cy = 0; cy < ny; cy++) {
        var cx = cy > 0 ? 0 : 1;
        while (cx * ny < nx * (ny - cy)) {
          final byteIndex = acStart + (acIndex >> 1);
          if (byteIndex >= hash.length) {
            return null;
          }
          final nibble = (hash[byteIndex] >> ((acIndex & 1) << 2)) & 15;
          ac.add((nibble / 7.5 - 1.0) * scale);
          acIndex++;
          cx++;
        }
      }
      return ac;
    }

    final lAc = decodeChannel(lx, ly, lScale);
    final pAc = decodeChannel(3, 3, pScale * 1.25);
    final qAc = decodeChannel(3, 3, qScale * 1.25);
    final aAc = hasAlpha ? decodeChannel(5, 5, aScale) : const <double>[];
    if (lAc == null || pAc == null || qAc == null || aAc == null) {
      return null;
    }

    final ratio = thumbHashToApproximateAspectRatio(hash);
    if (ratio == null || !ratio.isFinite || ratio <= 0) {
      return null;
    }
    final w = (ratio > 1 ? 32.0 : 32.0 * ratio).round().clamp(1, 32);
    final h = (ratio > 1 ? 32.0 / ratio : 32.0).round().clamp(1, 32);
    final rgba = Uint8List(w * h * 4);

    final fx = Float64List(7);
    final fy = Float64List(7);

    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i += 4) {
        var l = lDc;
        var p = pDc;
        var q = qDc;
        var a = aDc;

        for (var cx = 0, n = math.max(lx, hasAlpha ? 5 : 3); cx < n; cx++) {
          fx[cx] = math.cos(math.pi / w * (x + 0.5) * cx);
        }
        for (var cy = 0, n = math.max(ly, hasAlpha ? 5 : 3); cy < n; cy++) {
          fy[cy] = math.cos(math.pi / h * (y + 0.5) * cy);
        }

        for (var cy = 0, j = 0; cy < ly; cy++) {
          final fy2 = fy[cy] * 2.0;
          for (var cx = cy > 0 ? 0 : 1; cx * ly < lx * (ly - cy); cx++, j++) {
            l += lAc[j] * fx[cx] * fy2;
          }
        }

        for (var cy = 0, j = 0; cy < 3; cy++) {
          final fy2 = fy[cy] * 2.0;
          for (var cx = cy > 0 ? 0 : 1; cx < 3 - cy; cx++, j++) {
            final f = fx[cx] * fy2;
            p += pAc[j] * f;
            q += qAc[j] * f;
          }
        }

        if (hasAlpha) {
          for (var cy = 0, j = 0; cy < 5; cy++) {
            final fy2 = fy[cy] * 2.0;
            for (var cx = cy > 0 ? 0 : 1; cx < 5 - cy; cx++, j++) {
              a += aAc[j] * fx[cx] * fy2;
            }
          }
        }

        final b = l - 2.0 / 3.0 * p;
        final r = (3.0 * l - b + q) / 2.0;
        final g = r - q;
        rgba[i] = (r.clamp(0.0, 1.0) * 255.0).round();
        rgba[i + 1] = (g.clamp(0.0, 1.0) * 255.0).round();
        rgba[i + 2] = (b.clamp(0.0, 1.0) * 255.0).round();
        rgba[i + 3] = (a.clamp(0.0, 1.0) * 255.0).round();
      }
    }

    return ThumbHashImage(width: w, height: h, rgba: rgba);
  }

  static double? thumbHashToApproximateAspectRatio(Uint8List hash) {
    if (!isValidLength(hash.length)) {
      return null;
    }
    final header = hash[3];
    final hasAlpha = (hash[2] & 0x80) != 0;
    final isLandscape = (hash[4] & 0x80) != 0;
    final lx = isLandscape ? (hasAlpha ? 5 : 7) : header & 7;
    final ly = isLandscape ? header & 7 : (hasAlpha ? 5 : 7);
    if (lx == 0 || ly == 0) {
      return null;
    }
    return lx / ly;
  }

  static ThumbHashRgba? thumbHashToAverageRgba(Uint8List hash) {
    if (!isValidLength(hash.length)) {
      return null;
    }
    final header = hash[0] | (hash[1] << 8) | (hash[2] << 16);
    final l = (header & 63) / 63.0;
    final p = ((header >> 6) & 63) / 31.5 - 1.0;
    final q = ((header >> 12) & 63) / 31.5 - 1.0;
    final hasAlpha = (header >> 23) != 0;
    if (hasAlpha && hash.length < 6) {
      return null;
    }
    final a = hasAlpha ? (hash[5] & 15) / 15.0 : 1.0;
    final b = l - 2.0 / 3.0 * p;
    final r = (3.0 * l - b + q) / 2.0;
    final g = r - q;
    return ThumbHashRgba(
      r.clamp(0.0, 1.0),
      g.clamp(0.0, 1.0),
      b.clamp(0.0, 1.0),
      a.clamp(0.0, 1.0),
    );
  }
}
