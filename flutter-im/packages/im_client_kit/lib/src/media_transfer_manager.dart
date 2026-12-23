import 'dart:io';
import 'dart:typed_data';

import 'package:im_core/im_core.dart';
import 'package:im_media_range/im_media_range.dart';

enum MediaCacheTier {
  thumbnail,
  large,
  original,
}

enum CacheCleanupWindow {
  olderThan7Days(Duration(days: 7), '7 天前'),
  olderThan30Days(Duration(days: 30), '1 个月前'),
  olderThan365Days(Duration(days: 365), '1 年前'),
  all(null, '全部缓存');

  const CacheCleanupWindow(this.age, this.label);

  final Duration? age;
  final String label;
}

/// Three-tier account-scoped media disk cache with:
/// - Local reuse rule: if `large` or `original` already exists locally for an image,
///   thumbnail requests reuse it without hitting the network.
/// - `ResourceBlockManifest` SHA-256 verification before committing bytes.
/// - Age-based cleanup (7d / 30d / 1y / all) and configurable max cache size LRU eviction.
final class ImMediaCacheManager {
  ImMediaCacheManager({
    required this.rootDirectory,
    required this.accountScopeId,
    int maxCacheBytes = 512 * 1024 * 1024,
  }) : _maxCacheBytes = maxCacheBytes;

  final Directory rootDirectory;
  final String accountScopeId;
  int _maxCacheBytes;

  int get maxCacheBytes => _maxCacheBytes;

  Future<void> setMaxCacheBytes(int bytes) async {
    if (bytes < 32 * 1024 * 1024) {
      throw RangeError.value(bytes, 'bytes', 'Minimum cache budget is 32 MiB');
    }
    _maxCacheBytes = bytes;
    await enforceCacheBudget();
  }

  Directory get _scopeDir =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}$accountScopeId');

  File fileFor(MediaId mediaId, MediaCacheTier tier, {String extension = 'bin'}) {
    final safeExt = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final ext = safeExt.isEmpty ? 'bin' : safeExt.toLowerCase();
    return File(
      '${_scopeDir.path}${Platform.pathSeparator}${tier.name}${Platform.pathSeparator}${mediaId.rawValue}.$ext',
    );
  }

  /// Resolves the best locally cached file for display without performing network I/O.
  ///
  /// For images requesting [MediaCacheTier.thumbnail], checks `thumbnail` -> `large` ->
  /// bounded `original` (<= 32 MiB) so higher-res local files avoid redundant thumbnail downloads.
  Future<File?> resolveLocalDisplayFile(
    MediaId mediaId, {
    required MediaCacheTier requestedTier,
    bool isImage = true,
    int maxReusableOriginalBytes = 32 * 1024 * 1024,
  }) async {
    final direct = await _findExistingInTier(mediaId, requestedTier);
    if (direct != null) {
      return direct;
    }
    if (requestedTier == MediaCacheTier.thumbnail) {
      final large = await _findExistingInTier(mediaId, MediaCacheTier.large);
      if (large != null) {
        return large;
      }
      if (isImage) {
        final orig = await _findExistingInTier(mediaId, MediaCacheTier.original);
        if (orig != null && await orig.length() <= maxReusableOriginalBytes) {
          return orig;
        }
      }
    }
    return null;
  }

  /// Verifies [bytes] against optional [manifest] before atomically committing to disk.
  Future<File> writeVerifiedBytes({
    required MediaId mediaId,
    required MediaCacheTier tier,
    required Uint8List bytes,
    String extension = 'bin',
    ResourceBlockManifest? manifest,
  }) async {
    if (manifest != null) {
      final fullRange = ByteRange(0, bytes.length - 1);
      if (bytes.length != manifest.byteCount ||
          !manifest.verifyWholeBlockSlice(fullRange, bytes)) {
        throw const FormatException(
          'Media bytes failed ResourceBlockManifest SHA-256 verification',
        );
      }
    }
    final target = fileFor(mediaId, tier, extension: extension);
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
    await enforceCacheBudget();
    return target;
  }

  Future<int> computeCacheByteCount() async {
    if (!await _scopeDir.exists()) {
      return 0;
    }
    var total = 0;
    await for (final entity in _scopeDir.list(recursive: true)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// Clears cached media matching [window] (7 days / 30 days / 1 year / all) and returns freed bytes.
  Future<int> clearCache(CacheCleanupWindow window, {DateTime? now}) async {
    if (!await _scopeDir.exists()) {
      return 0;
    }
    final cutoff = window.age == null
        ? null
        : (now ?? DateTime.now()).subtract(window.age!);
    var freed = 0;
    await for (final entity in _scopeDir.list(recursive: true)) {
      if (entity is! File) {
        continue;
      }
      final stat = await entity.stat();
      if (cutoff == null || stat.modified.isBefore(cutoff)) {
        freed += stat.size;
        await entity.delete();
      }
    }
    return freed;
  }

  /// Evicts oldest files first when total cached bytes exceed [maxCacheBytes].
  Future<int> enforceCacheBudget() async {
    if (!await _scopeDir.exists()) {
      return 0;
    }
    final files = <(File, FileStat)>[];
    var total = 0;
    await for (final entity in _scopeDir.list(recursive: true)) {
      if (entity is File) {
        final stat = await entity.stat();
        files.add((entity, stat));
        total += stat.size;
      }
    }
    if (total <= _maxCacheBytes) {
      return 0;
    }
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var freed = 0;
    for (final (file, stat) in files) {
      if (total - freed <= _maxCacheBytes) {
        break;
      }
      await file.delete();
      freed += stat.size;
    }
    return freed;
  }

  Future<File?> _findExistingInTier(MediaId mediaId, MediaCacheTier tier) async {
    final dir = Directory('${_scopeDir.path}${Platform.pathSeparator}${tier.name}');
    if (!await dir.exists()) {
      return null;
    }
    final prefix = '${mediaId.rawValue}.';
    await for (final entity in dir.list()) {
      if (entity is File) {
        final name = entity.uri.pathSegments.last;
        if (name.startsWith(prefix) && !name.endsWith('.tmp')) {
          return entity;
        }
      }
    }
    return null;
  }
}
