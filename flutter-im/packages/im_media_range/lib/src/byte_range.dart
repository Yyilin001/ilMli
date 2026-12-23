import 'dart:math' as math;

/// Inclusive byte range `[lowerBound, upperBound]` matching `IMCore.ResourceByteRange`.
final class ByteRange {
  factory ByteRange(int lowerBound, int upperBound) {
    if (lowerBound < 0 || upperBound < lowerBound) {
      throw RangeError(
        'Invalid ByteRange($lowerBound..$upperBound)',
      );
    }
    return ByteRange._(lowerBound, upperBound);
  }

  const ByteRange._(this.lowerBound, this.upperBound);

  final int lowerBound;
  final int upperBound;

  int get length => upperBound - lowerBound + 1;

  String toHttpRangeHeader() => 'bytes=$lowerBound-$upperBound';

  bool overlapsOrTouches(ByteRange other, {int maxGap = 0}) {
    return lowerBound <= other.upperBound + 1 + maxGap &&
        other.lowerBound <= upperBound + 1 + maxGap;
  }

  ByteRange merge(ByteRange other) => ByteRange(
    math.min(lowerBound, other.lowerBound),
    math.max(upperBound, other.upperBound),
  );

  /// Aligns this range outward to whole [blockSize] boundaries clamped to [totalBytes].
  ByteRange alignToBlocks({required int blockSize, required int totalBytes}) {
    if (blockSize <= 0 || totalBytes <= 0 || upperBound >= totalBytes) {
      throw RangeError('Cannot align $this to blockSize=$blockSize totalBytes=$totalBytes');
    }
    final alignedStart = (lowerBound ~/ blockSize) * blockSize;
    final alignedEnd = math.min(
      totalBytes - 1,
      (((upperBound ~/ blockSize) + 1) * blockSize) - 1,
    );
    return ByteRange(alignedStart, alignedEnd);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ByteRange &&
          other.lowerBound == lowerBound &&
          other.upperBound == upperBound);

  @override
  int get hashCode => Object.hash(lowerBound, upperBound);

  @override
  String toString() => 'ByteRange($lowerBound..$upperBound)';
}

/// Coalesces overlapping or nearby ranges to minimize HTTP Range round trips.
abstract final class RangeCoalescer {
  static List<ByteRange> coalesce(
    Iterable<ByteRange> ranges, {
    int maxGapBytes = 0,
  }) {
    final sorted = ranges.toList()
      ..sort((a, b) => a.lowerBound.compareTo(b.lowerBound));
    if (sorted.isEmpty) {
      return const <ByteRange>[];
    }

    final merged = <ByteRange>[sorted.first];
    for (var i = 1; i < sorted.length; i++) {
      final current = sorted[i];
      final last = merged.last;
      if (last.overlapsOrTouches(current, maxGap: maxGapBytes)) {
        merged[merged.length - 1] = last.merge(current);
      } else {
        merged.add(current);
      }
    }
    return merged;
  }

  /// Returns missing sub-ranges of [requested] not covered by [cached].
  static List<ByteRange> missingRanges(
    ByteRange requested,
    Iterable<ByteRange> cached,
  ) {
    final normalized = coalesce(cached);
    final missing = <ByteRange>[];
    var cursor = requested.lowerBound;

    for (final present in normalized) {
      if (present.upperBound < cursor) {
        continue;
      }
      if (present.lowerBound > requested.upperBound) {
        break;
      }
      if (present.lowerBound > cursor) {
        missing.add(ByteRange(cursor, math.min(requested.upperBound, present.lowerBound - 1)));
      }
      cursor = math.max(cursor, present.upperBound + 1);
      if (cursor > requested.upperBound) {
        break;
      }
    }

    if (cursor <= requested.upperBound) {
      missing.add(ByteRange(cursor, requested.upperBound));
    }
    return missing;
  }
}
