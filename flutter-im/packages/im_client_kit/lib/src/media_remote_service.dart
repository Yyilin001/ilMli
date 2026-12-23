import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'http_client.dart';
import 'media_transfer_manager.dart';

/// Cancellation/pause token for long-running multipart uploads and Range downloads.
final class MediaTransferCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Descriptor metadata parsed from `MediaPresentation` / `RoomResourceDescriptor`
/// and persisted in SQLite `messages.media_json`.
final class StoredMediaAttachment {
  const StoredMediaAttachment({
    required this.mediaId,
    required this.kind,
    required this.contentType,
    required this.byteCount,
    this.displayName = '',
    this.pixelWidth,
    this.pixelHeight,
    this.durationMs,
    this.thumbHashBase64,
  });

  final MediaId mediaId;
  final MessageKind kind;
  final String contentType;
  final int byteCount;
  final String displayName;
  final int? pixelWidth;
  final int? pixelHeight;
  final int? durationMs;
  final String? thumbHashBase64;

  Uint8List? get thumbHashBytes {
    final b64 = thumbHashBase64;
    if (b64 == null || b64.isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'mediaId': mediaId.rawValue,
    'kind': kind.name,
    'contentType': contentType,
    'byteCount': byteCount,
    'displayName': displayName,
    if (pixelWidth != null) 'pixelWidth': pixelWidth,
    if (pixelHeight != null) 'pixelHeight': pixelHeight,
    if (durationMs != null) 'durationMs': durationMs,
    if (thumbHashBase64 != null) 'thumbHashBase64': thumbHashBase64,
  };

  factory StoredMediaAttachment.fromJson(Map<String, Object?> json) {
    final kindName = json['kind'] as String? ?? MessageKind.file.name;
    final kind = MessageKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => MessageKind.file,
    );
    return StoredMediaAttachment(
      mediaId: MediaId(json['mediaId'] as String),
      kind: kind,
      contentType: json['contentType'] as String? ?? 'application/octet-stream',
      byteCount: (json['byteCount'] as num?)?.toInt() ?? 0,
      displayName: json['displayName'] as String? ?? '',
      pixelWidth: (json['pixelWidth'] as num?)?.toInt(),
      pixelHeight: (json['pixelHeight'] as num?)?.toInt(),
      durationMs: (json['durationMs'] as num?)?.toInt(),
      thumbHashBase64: json['thumbHashBase64'] as String?,
    );
  }

  static String encodeList(List<StoredMediaAttachment> items) =>
      jsonEncode([for (final i in items) i.toJson()]);

  static List<StoredMediaAttachment> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const <StoredMediaAttachment>[];
    try {
      final list = jsonDecode(raw) as List<Object?>;
      return [
        for (final item in list)
          if (item is Map<String, Object?>)
            StoredMediaAttachment.fromJson(item),
      ];
    } catch (_) {
      return const <StoredMediaAttachment>[];
    }
  }
}

/// Real `IMServer` resource upload & download client matching Swift
/// `VaporResourceRoutes.swift` and `HTTPMediaDownloadTargetResolver`.
final class ImMediaRemoteService {
  ImMediaRemoteService({
    required this.environment,
    required this.credentialStore,
    required this.authRepository,
    required this.cacheManager,
    ImHttpClient? httpClient,
  }) : _http = httpClient ?? ImHttpClient(environment: environment);

  final ImServerEnvironment environment;
  final ImSecureCredentialStore credentialStore;
  final HttpImAuthRepository authRepository;
  final ImMediaCacheManager cacheManager;
  final ImHttpClient _http;

  Future<ImStoredCredentials> _validCredentials() async {
    var creds = await credentialStore.loadCredentials();
    if (creds == null) {
      throw StateError('未登录');
    }
    if (creds.isAccessTokenExpired()) {
      creds = await authRepository.refreshCredentials(environment);
    }
    return creds;
  }

  /// Uploads a message attachment (image/video/file) via:
  /// `POST /api/resource-uploads` -> `POST /api/resource-uploads/targets` ->
  /// `PUT <target.url>` -> `POST /api/resource-uploads/finalize`.
  Future<MediaId> uploadAttachment({
    required RoomId roomId,
    required Uint8List bytes,
    required String contentType,
    required String displayName,
    int? pixelWidth,
    int? pixelHeight,
    int? durationMs,
    Uint8List? thumbHash,
    Uint8List? previewThumbnailJpeg,
    Uint8List? previewPosterJpeg,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) => _uploadResource(
    usageJson: <String, Object?>{
      'messageAttachment': <String, Object?>{
        '_0': <String, Object?>{'rawValue': roomId.rawValue.toUpperCase()},
      },
    },
    bytes: bytes,
    contentType: contentType,
    displayName: displayName,
    pixelWidth: pixelWidth,
    pixelHeight: pixelHeight,
    durationMs: durationMs,
    thumbHash: thumbHash,
    previewThumbnailJpeg: previewThumbnailJpeg,
    previewPosterJpeg: previewPosterJpeg,
    onProgress: onProgress,
  );

  /// Uploads a personal profile avatar (`ResourceUsage.userAvatar`), aligned with
  /// iOS `HTTPResourceUploadClient` + `ResourceClientPreviews` (exact 256×256
  /// original/poster JPEG + 128×128 thumbnail JPEG + `previewManifest` + `/previews`).
  Future<MediaId> uploadUserAvatar({
    required Uint8List bytes,
    Uint8List? thumbnail128Bytes,
    String contentType = 'image/jpeg',
    String displayName = 'avatar.jpg',
    int pixelWidth = 256,
    int pixelHeight = 256,
  }) => _uploadResource(
    usageJson: <String, Object?>{'userAvatar': <String, Object?>{}},
    bytes: bytes,
    contentType: contentType,
    displayName: displayName,
    pixelWidth: pixelWidth,
    pixelHeight: pixelHeight,
    previewThumbnailJpeg: thumbnail128Bytes,
    previewPosterJpeg: thumbnail128Bytes != null ? bytes : null,
    requireReadyBeforeReturn: true,
  );

  /// Uploads a group avatar (`ResourceUsage.groupAvatar(roomId)`), aligned with
  /// iOS `HTTPResourceUploadClient` + `ResourceClientPreviews`.
  Future<MediaId> uploadGroupAvatar({
    required RoomId roomId,
    required Uint8List bytes,
    Uint8List? thumbnail128Bytes,
    String contentType = 'image/jpeg',
    String displayName = 'group_avatar.jpg',
    int pixelWidth = 256,
    int pixelHeight = 256,
  }) => _uploadResource(
    usageJson: <String, Object?>{
      'groupAvatar': <String, Object?>{
        '_0': <String, Object?>{'rawValue': roomId.rawValue.toUpperCase()},
      },
    },
    bytes: bytes,
    contentType: contentType,
    displayName: displayName,
    pixelWidth: pixelWidth,
    pixelHeight: pixelHeight,
    previewThumbnailJpeg: thumbnail128Bytes,
    previewPosterJpeg: thumbnail128Bytes != null ? bytes : null,
    requireReadyBeforeReturn: true,
  );

  Future<MediaId> _uploadResource({
    required Map<String, Object?> usageJson,
    required Uint8List bytes,
    required String contentType,
    required String displayName,
    int? pixelWidth,
    int? pixelHeight,
    int? durationMs,
    Uint8List? thumbHash,
    Uint8List? previewThumbnailJpeg,
    Uint8List? previewPosterJpeg,
    bool requireReadyBeforeReturn = false,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final creds = await _validCredentials();
    final mediaId = MediaId(UuidBytesCodec.generateV4().toUpperCase());
    final operationId = UuidBytesCodec.generateV4().toUpperCase();
    final sha256Hex = sha256.convert(bytes).toString().toLowerCase();

    Map<String, Object?>? previewManifest;
    if (previewThumbnailJpeg != null && previewPosterJpeg != null) {
      previewManifest = <String, Object?>{
        'thumbnail': <String, Object?>{
          'byteCount': previewThumbnailJpeg.length,
          'checksum': <String, Object?>{
            'algorithm': 'sha256',
            'value': sha256.convert(previewThumbnailJpeg).toString().toLowerCase(),
          },
        },
        'poster': <String, Object?>{
          'byteCount': previewPosterJpeg.length,
          'checksum': <String, Object?>{
            'algorithm': 'sha256',
            'value': sha256.convert(previewPosterJpeg).toString().toLowerCase(),
          },
        },
      };
    }

    final preferMultipart =
        previewThumbnailJpeg == null && bytes.length > 5 * 1024 * 1024;
    final createBody = <String, Object?>{
      'operationID': <String, Object?>{'rawValue': operationId},
      'mediaID': <String, Object?>{'rawValue': mediaId.rawValue},
      'usage': usageJson,
      'contentType': contentType,
      'byteCount': bytes.length,
      'checksum': <String, Object?>{'algorithm': 'sha256', 'value': sha256Hex},
      'clientModes': preferMultipart
          ? const <String>['http_part_put', 'http_put']
          : const <String>['http_put'],
      'displayName': displayName,
      if (pixelWidth != null && pixelHeight != null && pixelWidth > 0 && pixelHeight > 0)
        'clientImageDimensions': <String, Object?>{
          'width': pixelWidth,
          'height': pixelHeight,
        },
      if (durationMs != null && durationMs > 0)
        'clientDurationMilliseconds': durationMs,
      if (thumbHash != null && thumbHash.length >= 5 && thumbHash.length <= 64)
        'clientThumbHash': base64Encode(thumbHash),
      if (previewManifest != null) 'previewManifest': previewManifest,
    };

    final createResp = await _http.sendJson(
      method: 'POST',
      path: '/api/resource-uploads',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: createBody,
    );
    if (createResp.statusCode != 200) {
      throw StateError('创建上传会话失败 (HTTP ${createResp.statusCode})');
    }
    final sessionJson = createResp.decodeJsonObject();
    final locator = sessionJson['locator'];
    final generation = (sessionJson['generation'] as num?)?.toInt() ?? 1;
    final initialResourceState = sessionJson['resourceState'] as String? ?? '';

    if (initialResourceState != 'ready') {
      // Avatars require both `thumbnail` (128x128) and `poster` (256x256) preview
      // slots uploaded BEFORE `/finalize` so `ResourceVariantProcessor` activates them.
      if (previewThumbnailJpeg != null && previewPosterJpeg != null) {
        await _uploadPreviewSlot(
          creds: creds,
          locator: locator,
          generation: generation,
          slot: 'thumbnail',
          bytes: previewThumbnailJpeg,
        );
        await _uploadPreviewSlot(
          creds: creds,
          locator: locator,
          generation: generation,
          slot: 'poster',
          bytes: previewPosterJpeg,
        );
      }

      final partSize = (sessionJson['partSize'] as num?)?.toInt() ?? 0;
      final sessionMode = sessionJson['mode'] as String? ?? 'http_put';
      final useMultipart =
          (sessionMode == 'http_part_put' || (partSize > 0 && bytes.length > partSize)) &&
          partSize > 0;

      final completedParts = <Map<String, Object?>>[];
      if (useMultipart) {
        final partCount = (bytes.length + partSize - 1) ~/ partSize;
        final partNumbers = [for (var i = 1; i <= partCount; i++) i];
        final targetsResp = await _http.sendJson(
          method: 'POST',
          path: '/api/resource-uploads/targets',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'locator': locator,
            'generation': generation,
            'partNumbers': partNumbers,
            'background': false,
          },
        );
        if (targetsResp.statusCode != 200) {
          throw StateError('获取分片上传目标失败 (HTTP ${targetsResp.statusCode})');
        }
        final plansRaw = jsonDecode(utf8.decode(targetsResp.bodyBytes));
        final plans = switch (plansRaw) {
          final List<dynamic> list => list,
          final Map<String, dynamic> map when map['plans'] is List =>
            map['plans'] as List<dynamic>,
          _ => const <Object?>[],
        };
        var uploadedTotal = 0;
        for (final entry in plans) {
          if (entry is! Map<String, Object?>) continue;
          final partNo = (entry['partNumber'] as num?)?.toInt();
          final url = entry['url'] as String?;
          if (partNo == null || url == null || partNo < 1 || partNo > partCount) {
            continue;
          }
          final start = (partNo - 1) * partSize;
          final end =
              (start + partSize) < bytes.length ? (start + partSize) : bytes.length;
          final slice = Uint8List.sublistView(bytes, start, end);
          final etag = await _putBytesReturningEtag(
            url: _resolveTransferUri(url),
            headers: _extractHeaders(entry['headers']),
            bytes: slice,
            onProgress: (sent, _) {
              onProgress?.call(uploadedTotal + sent, bytes.length);
            },
          );
          uploadedTotal += slice.length;
          onProgress?.call(uploadedTotal, bytes.length);
          completedParts.add(<String, Object?>{
            'partNumber': partNo,
            if (etag != null && etag.isNotEmpty) 'etag': etag,
            'byteCount': slice.length,
            'checksum': <String, Object?>{
              'algorithm': 'sha256',
              'value': sha256.convert(slice).toString().toLowerCase(),
            },
          });
        }
      } else {
        final targetsResp = await _http.sendJson(
          method: 'POST',
          path: '/api/resource-uploads/targets',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: <String, Object?>{
            'locator': locator,
            'generation': generation,
            'partNumbers': const <int>[],
            'background': false,
          },
        );
        if (targetsResp.statusCode != 200) {
          throw StateError('获取上传目标失败 (HTTP ${targetsResp.statusCode})');
        }
        final targetsDecoded = jsonDecode(utf8.decode(targetsResp.bodyBytes));
        final plan = _extractFirstPlan(targetsDecoded);
        if (plan == null || plan['url'] is! String) {
          throw StateError('服务端未返回可用上传目标');
        }

        await _putBytes(
          url: _resolveTransferUri(plan['url']! as String),
          headers: _extractHeaders(plan['headers']),
          bytes: bytes,
          onProgress: onProgress,
        );
      }

      final finalizeResp = await _http.sendJson(
        method: 'POST',
        path: '/api/resource-uploads/finalize',
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
        jsonBody: <String, Object?>{
          'locator': locator,
          'generation': generation,
          'parts': completedParts,
        },
      );
      if (finalizeResp.statusCode != 200) {
        throw StateError('确认上传完成失败 (HTTP ${finalizeResp.statusCode})');
      }

      var finalJson = finalizeResp.decodeJsonObject();
      var resourceState = finalJson['resourceState'] as String? ?? '';
      for (var attempt = 0; attempt < 12 && resourceState != 'ready'; attempt++) {
        if (resourceState == 'rejected' || resourceState == 'failed') {
          throw StateError('服务端拒绝了该资源（state=$resourceState）');
        }
        await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
        final statusResp = await _http.sendJson(
          method: 'POST',
          path: '/api/resource-uploads/status',
          accessToken: creds.accessToken,
          deviceId: creds.deviceId.rawValue.toUpperCase(),
          jsonBody: locator,
        );
        if (statusResp.statusCode == 200) {
          finalJson = statusResp.decodeJsonObject();
          resourceState = finalJson['resourceState'] as String? ?? '';
        }
      }
      if (requireReadyBeforeReturn && resourceState != 'ready') {
        throw StateError('头像处理超时或未就绪（state=$resourceState）');
      }
    }

    // Cache locally right away so sender never has to re-download its own upload.
    await cacheManager.writeVerifiedBytes(
      mediaId: mediaId,
      tier: MediaCacheTier.original,
      bytes: bytes,
      extension: _extensionForContentType(contentType),
    );
    return mediaId;
  }

  /// Uploads a single preview rendition slot (`thumbnail` or `poster`) via
  /// `POST /api/resource-uploads/previews`, mirroring iOS `HTTPResourceUploadClient.uploadPreview`.
  Future<void> _uploadPreviewSlot({
    required ImStoredCredentials creds,
    required Object? locator,
    required int generation,
    required String slot,
    required Uint8List bytes,
  }) async {
    final initResp = await _http.sendJson(
      method: 'POST',
      path: '/api/resource-uploads/previews',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: <String, Object?>{
        'locator': locator,
        'generation': generation,
        'slot': slot,
        'confirm': false,
      },
    );
    if (initResp.statusCode != 200) {
      throw StateError('获取头像预览上传目标失败 (HTTP ${initResp.statusCode})');
    }
    final targetJson = initResp.decodeJsonObject();
    if (targetJson.containsKey('stored')) {
      return;
    }

    final Map<String, Object?> confirmBody;
    if (targetJson.containsKey('supply')) {
      confirmBody = <String, Object?>{
        'locator': locator,
        'generation': generation,
        'slot': slot,
        'bytes': base64Encode(bytes),
        'confirm': false,
      };
    } else if (targetJson['direct'] is Map<String, Object?>) {
      final directMap = targetJson['direct']! as Map<String, Object?>;
      final plan = directMap['_0'] as Map<String, Object?>? ?? directMap;
      if (plan['url'] is! String) {
        throw StateError('头像预览上传目标缺少 URL');
      }
      await _putBytes(
        url: _resolveTransferUri(plan['url']! as String),
        headers: _extractHeaders(plan['headers']),
        bytes: bytes,
      );
      confirmBody = <String, Object?>{
        'locator': locator,
        'generation': generation,
        'slot': slot,
        'confirm': true,
      };
    } else {
      throw StateError('未知的头像预览上传响应：$targetJson');
    }

    final confirmResp = await _http.sendJson(
      method: 'POST',
      path: '/api/resource-uploads/previews',
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
      jsonBody: confirmBody,
    );
    if (confirmResp.statusCode != 200) {
      throw StateError('确认头像预览上传失败 (HTTP ${confirmResp.statusCode})');
    }
    final confirmJson = confirmResp.decodeJsonObject();
    if (!confirmJson.containsKey('stored')) {
      throw StateError('头像预览未确认落盘：$confirmJson');
    }
  }

  /// Synchronously looks up an already-cached avatar file on disk for instant
  /// cold-start rendering without network I/O.
  File? lookupCachedAvatarFile(String cacheKey) {
    final file = File(
      '${cacheManager.rootDirectory.path}${Platform.pathSeparator}${cacheManager.accountScopeId}${Platform.pathSeparator}avatars${Platform.pathSeparator}$cacheKey.jpg',
    );
    return file.existsSync() && file.lengthSync() > 0 ? file : null;
  }

  /// Writes already-encoded avatar bytes directly into the local avatar disk cache.
  Future<File> writeAvatarBytesToCache({
    required String cacheKey,
    required Uint8List bytes,
  }) async {
    final avatarDir = Directory(
      '${cacheManager.rootDirectory.path}${Platform.pathSeparator}${cacheManager.accountScopeId}${Platform.pathSeparator}avatars',
    );
    await avatarDir.create(recursive: true);
    final file = File('${avatarDir.path}${Platform.pathSeparator}$cacheKey.jpg');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Downloads a room message media file (with local tier reuse & streaming byte progress).
  Future<File> downloadMediaToCache({
    required MediaId mediaId,
    required RoomId roomId,
    required MessageId messageId,
    MediaCacheTier tier = MediaCacheTier.thumbnail,
    String contentType = 'image/jpeg',
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final cached = await cacheManager.resolveLocalDisplayFile(
      mediaId,
      requestedTier: tier,
    );
    if (cached != null) {
      final len = await cached.length();
      onProgress?.call(len, len);
      return cached;
    }

    final creds = await _validCredentials();
    final query = <String, String>{
      'room_id': roomId.rawValue.toUpperCase(),
      'message_id': messageId.rawValue.toUpperCase(),
      if (tier == MediaCacheTier.thumbnail) 'image_size': '320',
      if (tier == MediaCacheTier.large) 'image_size': '1280',
    };

    var resp = await _http.sendJson(
      method: 'GET',
      path: '/api/resource-downloads/${mediaId.rawValue.toUpperCase()}',
      queryParameters: query,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    // If derived preview isn't ready yet (404/409/422), gracefully fall back to original.
    var effectiveTier = tier;
    if (resp.statusCode != 200 && tier != MediaCacheTier.original) {
      effectiveTier = MediaCacheTier.original;
      resp = await _http.sendJson(
        method: 'GET',
        path: '/api/resource-downloads/${mediaId.rawValue.toUpperCase()}',
        queryParameters: <String, String>{
          'room_id': roomId.rawValue.toUpperCase(),
          'message_id': messageId.rawValue.toUpperCase(),
        },
        accessToken: creds.accessToken,
        deviceId: creds.deviceId.rawValue.toUpperCase(),
      );
    }
    if (resp.statusCode != 200) {
      throw StateError('获取媒体下载地址失败 (HTTP ${resp.statusCode})');
    }

    final envelope = resp.decodeJsonObject();
    final plan = envelope['plan'] as Map<String, Object?>?;
    if (plan == null || plan['url'] is! String) {
      throw StateError('媒体下载授权响应无效');
    }
    final expectedBytes = (plan['expectedByteCount'] as num?)?.toInt() ?? 0;
    final bytes = await _getBytes(
      url: _resolveTransferUri(plan['url']! as String),
      headers: _extractHeaders(plan['headers']),
      expectedBytes: expectedBytes,
      onProgress: onProgress,
    );

    return cacheManager.writeVerifiedBytes(
      mediaId: mediaId,
      tier: effectiveTier,
      bytes: bytes,
      extension: _extensionForContentType(contentType),
    );
  }

  /// Resumable HTTP Range download into a `.part` staging file, supporting pause/resume
  /// without re-downloading already received bytes (aligned with iOS `RangeDownloadTransport`).
  Future<File> downloadMediaResumable({
    required MediaId mediaId,
    required RoomId roomId,
    required MessageId messageId,
    MediaCacheTier tier = MediaCacheTier.original,
    String contentType = 'application/octet-stream',
    MediaTransferCancelToken? cancelToken,
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final cached = await cacheManager.resolveLocalDisplayFile(
      mediaId,
      requestedTier: tier,
    );
    if (cached != null) {
      final len = await cached.length();
      onProgress?.call(len, len);
      return cached;
    }

    final creds = await _validCredentials();
    final resp = await _http.sendJson(
      method: 'GET',
      path: '/api/resource-downloads/${mediaId.rawValue.toUpperCase()}',
      queryParameters: <String, String>{
        'room_id': roomId.rawValue.toUpperCase(),
        'message_id': messageId.rawValue.toUpperCase(),
        if (tier == MediaCacheTier.thumbnail) 'image_size': '320',
        if (tier == MediaCacheTier.large) 'image_size': '1280',
      },
      accessToken: creds.accessToken,
      deviceId: creds.deviceId.rawValue.toUpperCase(),
    );
    if (resp.statusCode != 200) {
      throw StateError('获取媒体下载地址失败 (HTTP ${resp.statusCode})');
    }
    final envelope = resp.decodeJsonObject();
    final plan = envelope['plan'] as Map<String, Object?>?;
    if (plan == null || plan['url'] is! String) {
      throw StateError('媒体下载授权响应无效');
    }
    final expectedBytes = (plan['expectedByteCount'] as num?)?.toInt() ?? 0;
    final uri = _resolveTransferUri(plan['url']! as String);
    final headers = _extractHeaders(plan['headers']);

    final partDir = Directory(
      '${cacheManager.rootDirectory.path}${Platform.pathSeparator}${cacheManager.accountScopeId}${Platform.pathSeparator}parts',
    );
    await partDir.create(recursive: true);
    final partFile = File(
      '${partDir.path}${Platform.pathSeparator}${mediaId.rawValue.toUpperCase()}_${tier.name}.part',
    );
    final existingOffset = await partFile.exists() ? await partFile.length() : 0;

    final client = HttpClient()
      ..badCertificateCallback = (_, host, _) => _allowsSelfSignedHost(host);
    try {
      final req = await client.getUrl(uri);
      headers.forEach(req.headers.set);
      if (existingOffset > 0 && (expectedBytes == 0 || existingOffset < expectedBytes)) {
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingOffset-');
      }
      final response = await req.close();
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw StateError('断点下载失败 (HTTP ${response.statusCode})');
      }
      final isPartial = response.statusCode == 206 && existingOffset > 0;
      final baseOffset = isPartial ? existingOffset : 0;
      final total = expectedBytes > 0
          ? expectedBytes
          : (response.contentLength > 0 ? baseOffset + response.contentLength : 0);

      final sink = partFile.openWrite(
        mode: isPartial ? FileMode.append : FileMode.writeOnly,
      );
      var received = baseOffset;
      try {
        await for (final chunk in response) {
          if (cancelToken?.isCancelled == true) {
            await sink.flush();
            await sink.close();
            throw StateError('下载已暂停');
          }
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      final completedBytes = await partFile.readAsBytes();
      final committed = await cacheManager.writeVerifiedBytes(
        mediaId: mediaId,
        tier: tier,
        bytes: completedBytes,
        extension: _extensionForContentType(contentType),
      );
      if (await partFile.exists()) {
        await partFile.delete();
      }
      return committed;
    } finally {
      client.close(force: true);
    }
  }

  bool _allowsSelfSignedHost(String host) {
    if (!environment.allowSelfSignedTls || host.isEmpty) {
      return false;
    }
    return host == environment.gatewayHost ||
        host == environment.accountBaseUri.host;
  }

  Future<String?> _putBytesReturningEtag({
    required Uri url,
    required Map<String, String> headers,
    required Uint8List bytes,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final client = HttpClient()
      ..badCertificateCallback = (_, host, _) => _allowsSelfSignedHost(host);
    try {
      final req = await client.putUrl(url);
      headers.forEach(req.headers.set);
      req.contentLength = bytes.length;
      const chunkSize = 64 * 1024;
      var sent = 0;
      for (var offset = 0; offset < bytes.length; offset += chunkSize) {
        final end =
            (offset + chunkSize) < bytes.length ? (offset + chunkSize) : bytes.length;
        req.add(Uint8List.sublistView(bytes, offset, end));
        sent = end;
        onProgress?.call(sent, bytes.length);
      }
      final resp = await req.close();
      await resp.drain<void>();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('分片上传失败 (HTTP ${resp.statusCode})');
      }
      return resp.headers.value(HttpHeaders.etagHeader);
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads an authorized avatar URL into local disk cache.
  Future<File?> downloadAvatarToCache({
    required String cacheKey,
    required String url,
    Map<String, String> headers = const <String, String>{},
  }) async {
    final avatarDir = Directory(
      '${cacheManager.rootDirectory.path}${Platform.pathSeparator}${cacheManager.accountScopeId}${Platform.pathSeparator}avatars',
    );
    final file = File('${avatarDir.path}${Platform.pathSeparator}$cacheKey.jpg');
    if (await file.exists() && await file.length() > 0) {
      return file;
    }
    try {
      final bytes = await _getBytes(
        url: _resolveTransferUri(url),
        headers: headers,
        expectedBytes: 0,
      );
      if (bytes.isEmpty) return null;
      await avatarDir.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      return await tmp.rename(file.path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _putBytes({
    required Uri url,
    required Map<String, String> headers,
    required Uint8List bytes,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final client = HttpClient()
      ..badCertificateCallback = (_, host, _) => _allowsSelfSignedHost(host);
    try {
      final req = await client.putUrl(url);
      headers.forEach((k, v) => req.headers.set(k, v));
      req.contentLength = bytes.length;
      const chunkSize = 64 * 1024;
      var sent = 0;
      while (sent < bytes.length) {
        final end = sent + chunkSize < bytes.length ? sent + chunkSize : bytes.length;
        req.add(bytes.sublist(sent, end));
        sent = end;
        onProgress?.call(sent, bytes.length);
      }
      final resp = await req.close();
      await resp.drain<void>();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('上传媒体字节失败 (HTTP ${resp.statusCode})');
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> _getBytes({
    required Uri url,
    required Map<String, String> headers,
    required int expectedBytes,
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final client = HttpClient()
      ..badCertificateCallback = (_, host, _) => _allowsSelfSignedHost(host);
    try {
      final req = await client.getUrl(url);
      headers.forEach((k, v) => req.headers.set(k, v));
      final resp = await req.close();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        await resp.drain<void>();
        throw StateError('下载媒体字节失败 (HTTP ${resp.statusCode})');
      }
      final total = resp.contentLength > 0 ? resp.contentLength : expectedBytes;
      final builder = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in resp) {
        builder.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  Uri _resolveTransferUri(String rawUrl) {
    final parsed = Uri.parse(rawUrl);
    if (parsed.hasScheme) return parsed;
    return environment.resolveHttpPath(rawUrl);
  }

  static Map<String, Object?>? _extractFirstPlan(Object? decoded) {
    if (decoded is List<Object?> && decoded.isNotEmpty) {
      final first = decoded.first;
      if (first is Map<String, Object?>) {
        if (first['plan'] is Map<String, Object?>) {
          return first['plan']! as Map<String, Object?>;
        }
        return first;
      }
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    final single = decoded['plan'];
    if (single is Map<String, Object?>) return single;
    final plans = decoded['plans'];
    if (plans is List<Object?> &&
        plans.isNotEmpty &&
        plans.first is Map<String, Object?>) {
      return plans.first! as Map<String, Object?>;
    }
    final targets = decoded['targets'];
    if (targets is List<Object?> &&
        targets.isNotEmpty &&
        targets.first is Map<String, Object?>) {
      final first = targets.first! as Map<String, Object?>;
      if (first['plan'] is Map<String, Object?>) {
        return first['plan']! as Map<String, Object?>;
      }
      return first;
    }
    return null;
  }

  static Map<String, String> _extractHeaders(Object? raw) {
    final out = <String, String>{};
    if (raw is List<Object?>) {
      for (final item in raw) {
        if (item is Map<String, Object?>) {
          final name = item['name'] as String?;
          final value = item['value'] as String?;
          if (name != null && value != null) {
            out[name] = value;
          }
        }
      }
    } else if (raw is Map<String, Object?>) {
      raw.forEach((k, v) {
        if (v is String) out[k] = v;
      });
    }
    return out;
  }

  static String _extensionForContentType(String contentType) {
    final lower = contentType.toLowerCase();
    if (lower.contains('png')) return 'png';
    if (lower.contains('webp')) return 'webp';
    if (lower.contains('gif')) return 'gif';
    if (lower.contains('mp4')) return 'mp4';
    if (lower.contains('quicktime') || lower.contains('mov')) return 'mov';
    if (lower.contains('audio') || lower.contains('m4a')) return 'm4a';
    return 'jpg';
  }
}
