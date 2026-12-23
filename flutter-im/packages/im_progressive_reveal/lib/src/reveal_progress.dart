import 'dart:math' as math;

/// Two-stage byte-progress math matching `IMAppTests/ThumbHashRevealTests.swift`.
abstract final class TwoStageRevealProgressMath {
  static const double initialProgress = 0.08;
  static const double stage1MaxProgress = 0.28;
  static const double stage1AsymptoticCap = 0.27;
  static const double fastFinishDurationSeconds = 0.42;
  static const double slowFinishDurationSeconds = 0.68;

  /// Maps real download bytes into `[initialProgress, stage1MaxProgress]` monotonically.
  static double stage1ByteProgress({
    required int receivedBytes,
    required int expectedBytes,
    required double previous,
  }) {
    final double fraction;
    if (expectedBytes > 0) {
      fraction = (receivedBytes / expectedBytes).clamp(0.0, 1.0);
    } else if (receivedBytes <= 0) {
      fraction = 0.0;
    } else {
      fraction = (1.0 - math.exp(-receivedBytes / 400000.0)).clamp(0.0, 1.0);
    }
    final mapped = initialProgress + (stage1MaxProgress - initialProgress) * fraction;
    return math.max(previous, mapped).clamp(initialProgress, stage1MaxProgress);
  }

  /// Smooth asymptotic progress when byte totals are unavailable (capped at 0.27 < 0.28).
  static double stage1AsymptoticProgress({
    required double elapsedSeconds,
    required double previous,
  }) {
    final safeElapsed = math.max(0.0, elapsedSeconds);
    final fraction = 1.0 - math.exp(-safeElapsed * 0.85);
    final mapped = initialProgress + (stage1AsymptoticCap - initialProgress) * fraction;
    return math.max(previous, mapped).clamp(initialProgress, stage1AsymptoticCap);
  }

  /// Returns stage-2 finish animation duration (`0.42s` fast hit vs `0.68s` network load).
  static double stage2FinishDurationSeconds(Duration elapsed) {
    return elapsed <= const Duration(milliseconds: 150)
        ? fastFinishDurationSeconds
        : slowFinishDurationSeconds;
  }
}

/// Monotonic sender/receiver reveal tracker preventing double activation across widget rebuilds.
final class MonotonicRevealTracker {
  final Map<String, double> _progressByKey = <String, double>{};
  final Set<String> _completedKeys = <String>{};

  bool isCompleted(String mediaKey) => _completedKeys.contains(mediaKey);

  double progress(String mediaKey) {
    if (_completedKeys.contains(mediaKey)) {
      return 1.0;
    }
    return _progressByKey[mediaKey] ?? 0.0;
  }

  double recordProgress(String mediaKey, double value) {
    if (_completedKeys.contains(mediaKey)) {
      return 1.0;
    }
    final clamped = value.clamp(0.0, 1.0);
    final previous = _progressByKey[mediaKey] ?? 0.0;
    final next = math.max(previous, clamped);
    _progressByKey[mediaKey] = next;
    if (next >= 0.999) {
      _completedKeys.add(mediaKey);
      _progressByKey[mediaKey] = 1.0;
      return 1.0;
    }
    return next;
  }

  void markCompleted(String mediaKey) {
    _completedKeys.add(mediaKey);
    _progressByKey[mediaKey] = 1.0;
  }

  void clear() {
    _progressByKey.clear();
    _completedKeys.clear();
  }
}
