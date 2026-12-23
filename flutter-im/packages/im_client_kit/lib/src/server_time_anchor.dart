import 'dart:io';

/// Monotonic server clock anchor aligned with iOS `ServerTimeAnchor`.
///
/// Calibrates from HTTP `Date` response headers and realtime handshake
/// timestamps using a monotonic `Stopwatch`, preventing user device clock skew
/// from breaking submission deadlines, TTL expirations, or message ordering.
final class ImServerTimeAnchor {
  ImServerTimeAnchor();

  /// Shared default process-wide server time anchor updated by `ImHttpClient`.
  static final ImServerTimeAnchor shared = ImServerTimeAnchor();

  final Stopwatch _monotonic = Stopwatch()..start();
  int? _anchoredServerMs;
  int _anchoredMonotonicMs = 0;

  bool get isCalibrated => _anchoredServerMs != null;

  /// Current estimated server UTC timestamp in milliseconds.
  int get nowMs {
    final anchor = _anchoredServerMs;
    if (anchor == null) {
      return DateTime.now().millisecondsSinceEpoch;
    }
    return anchor + (_monotonic.elapsedMilliseconds - _anchoredMonotonicMs);
  }

  DateTime get now => DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true);

  /// Estimated offset `serverTimeMs - localDeviceTimeMs`.
  int get clockOffsetMs => nowMs - DateTime.now().millisecondsSinceEpoch;

  /// Records a trusted server timestamp (in Unix milliseconds).
  void observeServerTimeMs(int serverTimeMs) {
    if (serverTimeMs <= 0) return;
    _anchoredServerMs = serverTimeMs;
    _anchoredMonotonicMs = _monotonic.elapsedMilliseconds;
  }

  /// Parses an RFC-7231 HTTP `Date` header (e.g. `Tue, 15 Dec 2026 12:30:00 GMT`).
  void observeHttpDateHeader(String? httpDateHeader) {
    if (httpDateHeader == null || httpDateHeader.trim().isEmpty) return;
    try {
      final parsed = HttpDate.parse(httpDateHeader.trim());
      observeServerTimeMs(parsed.millisecondsSinceEpoch);
    } catch (_) {
      // Ignore malformed Date headers.
    }
  }

  void reset() {
    _anchoredServerMs = null;
    _anchoredMonotonicMs = 0;
  }
}
